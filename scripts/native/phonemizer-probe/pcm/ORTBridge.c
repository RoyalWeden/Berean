// Opt-in QA executable only. Link the same local CPU runtime as the npm oracle.
#include "ORTBridge.h"
#include <onnxruntime_c_api.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>

struct BereanVoiceSession {
    const OrtApi *api;
    OrtEnv *env;
    OrtMemoryInfo *memory;
    OrtSession *session;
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
    free(s);
}

BereanVoiceSession *voice_session_open(const char *path) {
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
    CHECK(api->CreateSession(s->env, path, options, &s->session));
    api->ReleaseSessionOptions(options);
    return s;
cleanup:
    if (options) api->ReleaseSessionOptions(options);
    voice_session_close(s);
    return NULL;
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
    return ok;
}
