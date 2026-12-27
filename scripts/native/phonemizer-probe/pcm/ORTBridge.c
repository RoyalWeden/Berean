// Opt-in QA executable only. Link the same local CPU runtime as the npm oracle.
#include "ORTBridge.h"
#include <onnxruntime_c_api.h>
#include <math.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <fcntl.h>
#include <unistd.h>
#include <stdio.h>
#include <stdlib.h>

#include <mach/mach.h>
static void inspect_footprint(const char *marker) {
    task_vm_info_data_t sample;
    mach_msg_type_number_t count = TASK_VM_INFO_COUNT;
    if (task_info(mach_task_self(), TASK_VM_INFO, (task_info_t)&sample, &count) == KERN_SUCCESS && count >= TASK_VM_INFO_REV3_COUNT) {
        printf("%s, resident %llu, footprint %llu, peak %lld\n", marker,
                (unsigned long long)sample.resident_size, (unsigned long long)sample.phys_footprint,
                (long long)sample.ledger_phys_footprint_peak);
    }
}

struct BereanVoiceSession {
    const OrtApi *api;
    OrtEnv *env;
    OrtMemoryInfo *memory;
    OrtSession *session;
    void *mapping;
    size_t length;
};

#define CHECK(call) do { \
    OrtStatus *status = (call); \
    if (status) { \
        fprintf(stderr, "ONNX Runtime: %s\n", api->GetErrorMessage(status)); \
        api->ReleaseStatus(status); \
        goto cleanup; \
    } \
} while (0)

void voice_session_close(BereanVoiceSession *s) {
    if (!s) return;
    if (s->session) s->api->ReleaseSession(s->session);
    if (s->memory) s->api->ReleaseMemoryInfo(s->memory);
    if (s->env) s->api->ReleaseEnv(s->env);
    if (s->mapping && s->mapping != MAP_FAILED) munmap(s->mapping, s->length);
    free(s);
    inspect_footprint("close");
}

static BereanVoiceSession *load_session(const char *path, int mapped, const char *destination) {
    const OrtApi *api = OrtGetApiBase()->GetApi(ORT_API_VERSION);
    if (!api || !path) return NULL;
    BereanVoiceSession *s = calloc(1, sizeof(*s));
    if (!s) return NULL;
    s->api = api;
    OrtSessionOptions *options = NULL;
    CHECK(api->CreateEnv(ORT_LOGGING_LEVEL_ERROR, "BereanVoiceProbe", &s->env));
    CHECK(api->CreateSessionOptions(&options));
    CHECK(api->SetIntraOpNumThreads(options, 2));
    CHECK(api->SetInterOpNumThreads(options, 1));
    CHECK(api->DisableCpuMemArena(options));
    CHECK(api->SetSessionGraphOptimizationLevel(options, ORT_ENABLE_ALL));
    CHECK(api->CreateCpuMemoryInfo(OrtArenaAllocator, OrtMemTypeDefault, &s->memory));
    if (mapped) {
        // Runtime 1.21 uses this storage until ReleaseSession. The caller
        // keeps the private, preconverted file alive for that entire period.
        CHECK(api->AddSessionConfigEntry(options, "session.load_model_format", "ORT"));
        CHECK(api->AddSessionConfigEntry(options, "session.use_ort_model_bytes_directly", "1"));
        CHECK(api->AddSessionConfigEntry(options, "session.use_ort_model_bytes_for_initializers", "1"));
        int file = open(path, O_RDONLY);
        if (file < 0) goto cleanup;
        struct stat st;
        if (fstat(file, &st) || st.st_size <= 0) { close(file); goto cleanup; }
        s->length = (size_t)st.st_size;
        s->mapping = mmap(NULL, s->length, PROT_READ, MAP_PRIVATE, file, 0);
        close(file);
        if (s->mapping == MAP_FAILED) goto cleanup;
        CHECK(api->CreateSessionFromArray(s->env, s->mapping, s->length, options, &s->session));
    } else {
        if (destination) {
            CHECK(api->SetOptimizedModelFilePath(options, destination));
            CHECK(api->AddSessionConfigEntry(options, "session.save_model_format", "ORT"));
        }
        CHECK(api->CreateSession(s->env, path, options, &s->session));
    }
    api->ReleaseSessionOptions(options);
    inspect_footprint("open");
    return s;
cleanup:
    if (options) api->ReleaseSessionOptions(options);
    voice_session_close(s);
    return NULL;
}

// Keep conversion in a separate Mac process. It is itself memory intensive,
// so a phone should never perform it when opening a chapter.
#ifdef BEREAN_CONVERT
int main(int argc, char **argv) {
    if (argc != 3) return 2;
    BereanVoiceSession *session = load_session(argv[1], 0, argv[2]);
    if (!session) return 1;
    voice_session_close(session);
    return 0;
}
#endif

BereanVoiceSession *voice_session_open(const char *path, int mapped) {
    return load_session(path, mapped, NULL);
}

// The caller owns the contiguous input buffers for the duration of this call.
int voice_session_render(BereanVoiceSession *s, const int64_t *ids, size_t count,
                         const float *style, float speed, const char *destination) {
    if (!s || !ids || !style || !destination || count < 2 || count > 512 ||
        !isfinite(speed) || speed < 0.5f || speed > 2.0f) return 0;
    const OrtApi *api = s->api;
    const char *inputs[] = {"input_ids", "style", "speed"};
    const char *output = "waveform";
    int64_t tokenShape[] = {1, (int64_t)count}, styleShape[] = {1, 256}, rateShape[] = {1};
    OrtValue *tokens = NULL, *voice = NULL, *rate = NULL, *audio = NULL;
    OrtTensorTypeAndShapeInfo *shape = NULL;
    ONNXTensorElementDataType type;
    size_t samples = 0;
    int ok = 0;
    float *pcm = NULL;
    CHECK(api->CreateTensorWithDataAsOrtValue(s->memory, (void *)ids, count * sizeof(*ids),
          tokenShape, 2, ONNX_TENSOR_ELEMENT_DATA_TYPE_INT64, &tokens));
    CHECK(api->CreateTensorWithDataAsOrtValue(s->memory, (void *)style, 256 * sizeof(*style),
          styleShape, 2, ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT, &voice));
    CHECK(api->CreateTensorWithDataAsOrtValue(s->memory, &speed, sizeof(speed),
          rateShape, 1, ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT, &rate));
    const OrtValue *values[] = {tokens, voice, rate};
    CHECK(api->Run(s->session, NULL, inputs, values, 3, &output, 1, &audio));
    CHECK(api->GetTensorTypeAndShape(audio, &shape));
    CHECK(api->GetTensorElementType(shape, &type));
    CHECK(api->GetTensorShapeElementCount(shape, &samples));
    if (type != ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT || samples == 0 || samples > 24000 * 120) goto cleanup;
    CHECK(api->GetTensorMutableData(audio, (void **)&pcm));
    for (size_t i = 0; i < samples; i++) if (!isfinite(pcm[i])) goto cleanup;
    FILE *out = fopen(destination, "wbx");
    if (!out) goto cleanup;
    ok = fwrite(pcm, sizeof(*pcm), samples, out) == samples;
    if (fclose(out)) ok = 0;
cleanup:
    if (shape) api->ReleaseTensorTypeAndShapeInfo(shape);
    if (audio) api->ReleaseValue(audio);
    if (rate) api->ReleaseValue(rate);
    if (voice) api->ReleaseValue(voice);
    if (tokens) api->ReleaseValue(tokens);
    inspect_footprint("render");
    return ok;
}
