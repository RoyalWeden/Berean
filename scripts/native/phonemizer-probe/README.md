# Native phonemizer compatibility probe

Run from a checkout with the original npm dependencies installed:

```sh
node scripts/native/phonemizer-probe/check.mjs
# Run the same non-UI executable inside a booted Apple Silicon iPhone simulator.
node scripts/native/phonemizer-probe/check.mjs --simulator <simulator-UUID>
# Check just the Swift model inputs using the installed JavaScript phonemizer.
node scripts/native/phonemizer-probe/check.mjs --inputs-only
# Check against the original tokenizer using the three verified local JSON files.
node scripts/native/phonemizer-probe/check.mjs --inputs-only --tokenizer-dir /path/to/verified-json-files
# Research alternative: compile current upstream resources instead of preserving original data.
node scripts/native/phonemizer-probe/check.mjs --compiled-resources
```

Requires Swift 6.2/Xcode 27. The full phonemizer probe requires the pinned official
eSpeak SPM package and its submodules. The input-only check uses the installed
npm dependencies and skips SwiftPM and its eSpeak dependency. Builds and resources
live in a fresh temporary directory, removed afterward.
Default mode unpacks the exact English resource data from the installed original
`phonemizer` bundle into that directory. No resource bytes are committed here.
The native engine uses synchronous phoneme tracing, as the original wrapper does;
its callback discards internal eSpeak PCM. No audio output device is opened, no
weights or voice pack are downloaded, and no Berean library is read or changed.

The probe links native `BereanText` normalization, punctuation segmentation and IPA
cleanup, comparing both raw US/British clause arrays and complete Kokoro phonemes
to the original installed JavaScript implementations. All expanded cases remain
strict assertions; differences are collected rather than hidden by stopping at the
first mismatch. The simulator mode uses `simctl spawn`; it does not install,
launch, terminate or alter the Berean app or any physical device.

The model-input check defaults to an explicit test vocabulary with Transformers.js to
exercise Unicode-scalar token IDs, boundary padding and truncation. It compares
native inputs to the installed Kokoro class before ONNX inference. The fixture
IDs do not represent the model's production tokenizer. With `--tokenizer-dir`, the
check verifies the original ONNX model repository's three JSON files by SHA-256
and compares the actual production IDs. See the [tokenizer verification report](../../../docs/native-migration/READALOUD-TOKENIZER-2026-11-26.md)
for the pinned source revision and filenames. The option works with the full
phonemizer check and with `--inputs-only`. The check reads the
installed Kokoro npm package's Heart and Emma voice files and compares all 256
selected Float32 values bit for bit. It covers US and UK phonemes from the full
probe, plus supplied IPA, empty input, unknown scalars and token limits. The
input-only mode supplies US and UK phonemes from the installed JavaScript oracle.

Two compatibility details matter:

- Newly compiled upstream resources initially matched a smaller sample but drifted
  on `four`/`fourth`. Preserve original resources for original voice quality.
- Direct `TextToPhonemes` differs from synthesis tracing in paragraph stress.
  Tracing with discarded PCM preserves that behavior without audible eSpeak output.

The alternative resource-compilation mode is intentionally retained for research
and may fail compatibility comparisons. Its copied resources are source data, not
ready-to-load tables: compile phonemes and intonation first, initialize the base
English translator, then compile its dictionary in a separate process. Resolve
executable symlinks and use `Bundle.resourceURL` for macOS bundle resources.

## Compare the actual waveforms

Use a scratch checkout with the locked npm dependencies on Apple silicon. `--pcm`
adds four English listening cases per voice and runs native inference inside the
selected test process. The JavaScript comparison runs on the Mac **after** that
process exits. Neither process opens the speakers. `--inputs-only` skips native
phonemization, so omit it for complete pronunciation coverage.

Supply these files in an external directory. The probe checks their hashes before
inference. Keep all weights, resources, headers, styles, frameworks and audio
out of Git.

- The three [tokenizer files](../../../docs/native-migration/READALOUD-TOKENIZER-2026-11-26.md)
  and [fp32 onnx/model.onnx](https://huggingface.co/onnx-community/Kokoro-82M-v1.0-ONNX/blob/1939ad2a8e416c0acfeecc08a694d14ef25f2231/onnx/model.onnx)
  under those names. Do not substitute the q8 model.
- For Mac, [onnxruntime_c_api.h at v1.21.0](https://github.com/microsoft/onnxruntime/blob/v1.21.0/include/onnxruntime/core/session/onnxruntime_c_api.h).
  The test links the installed npm CPU library of that version.
- For Simulator, save the unmodified `runtimes/ios/native/onnxruntime.xcframework.zip`
  from [Microsoft.ML.OnnxRuntime 1.21.0](https://www.nuget.org/packages/Microsoft.ML.OnnxRuntime/1.21.0)
  as `ort-ios.zip`. The probe verifies the inner archive and extracts only the iOS
  Simulator binary and C header. The runtime matches the desktop comparison. This
  does not verify the separate Capacitor app’s Swift package at 1.24.2.

```sh
node scripts/native/phonemizer-probe/check.mjs --tokenizer-dir "$ASSETS" --pcm
node scripts/native/phonemizer-probe/check.mjs --tokenizer-dir "$ASSETS" --pcm --simulator "$QA_UUID"
```

Each test compares Swift token IDs, style bits and speed against the original
installed Kokoro JS generator. It then feeds both sets of tensors through the
same fp32 model on CPU. Empty, silent, non-finite or different audio fails.
The strict sample comparison is intentional for these pinned builds. Investigate
runtime or hardware differences before changing it.

Add `--listen-dir "$NEW_DIRECTORY"` to save the verified native output as
24 kHz mono WAV files. Use a fresh directory. Only the audition copies are
attenuated if necessary to leave 1 dB of peak headroom. No quiet reading is
amplified. An exact reference match can reproduce a bad pronunciation too.
Listen for natural stress, pronunciation, uncut endings and gaps across clauses.

## Compare memory without reducing precision

With the same clips and runtime, compare `--pcm` to `--pcm --mapped`.
The latter converts the checked model in a separate Mac process to a temporary
fp32 ORT file. Allow at least 2 GiB available RAM for that step, and at least
500 MB extra scratch disk. Do not run conversion during app startup or on a
phone. The playback process retains a read-only mapping until the session
closes. [ORT 1.21 session settings](https://github.com/microsoft/onnxruntime/blob/v1.21.0/include/onnxruntime/core/session/onnxruntime_session_options_config_keys.h)
specify the required buffer lifetime.

Compare the playback process alone, using the same model inputs. Console
counters are bytes. The peak is the Mach physical footprint. Resident size
can include reclaimable, file-backed pages. Record conversion separately.
Simulator numbers are host-process evidence and cannot predict phone thermals
or termination under pressure.

## Listen to deeper voices

Add `--narration` to the commands above to compare the local Baritone preset,
Onyx and Lewis. This keeps all original English and tensor checks. It then
adds nine cases with independent expected IPA and style vectors. With
`--pcm` the output switches to those nine cases. Inspect the Genesis and Psalm
clips side by side and audition the three Baritone name and cadence checks.
The WAV files use public passages and supplied test wording. They are unrelated
to the user's reading, replacements, notes or library.

Baritone uses the original US Onyx and Michael styles from the installed
catalog at the same token offset, interpolated separately in their two style
blocks. It is a local listening choice. Never write a synthetic voice ID
into a synced preference. Its synthesis pace is independent of user playback
speed. Check the source words and phonemes together before applying a
pronunciation correction. Leave unrecognized output alone for manual review.

Neither native app links these research dependencies. Retain the resource,
model integrity and pronunciation engine licensing gates in the
[migration playbook](../../../docs/native-migration/EXECUTION-PLAYBOOK.md).
