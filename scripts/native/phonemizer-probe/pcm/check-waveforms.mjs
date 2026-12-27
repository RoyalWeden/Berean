// Explicit local QA only. Do not link the research phonemizer, bundle assets
// or download a voice as a side effect of building/testing either application.
import assert from 'node:assert/strict'
import { createHash } from 'node:crypto'
import { createReadStream, mkdirSync, readFileSync, statSync, writeFileSync } from 'node:fs'
import { join } from 'node:path'
import * as ort from 'onnxruntime-node'

const rate = 24000
const version = '1.21.0'
const modelHash = '8fbea51ea711f2af382e88c833d9e288c6dc82ce5e98421ea61c058ce21a34cb'
const headerHash = '7783e9664bdb0b1b36145b5c8587dd1bc9a399aa000edf2e3dd03003cafc6882'
const simulatorHash = '4a1e86cba16cd198ab7a2c3c23671d2304d027009f9300bdff29c6ae192943fd'
const narrationStyles = {
  am_onyx: 'da5d135b424164916d75a68ffb4c2abce3d7d5ccc82dd1ee6cf447ce286145e6',
  am_michael: '1d1f21dd8da39c30705cd4c75d039d265e9bc4a2a93ed09bc9e1b1225eb95ba1',
  bm_lewis: 'b8f671cef828c30e66fdf0b0756a76bba58f6bb3398cbbf27058642acbcedb97',
}
const styles = {
  af_heart: 'd583ccff3cdca2f7fae535cb998ac07e9fcb90f09737b9a41fa2734ec44a8f0b',
  bf_emma: '669fe0647f9dd04fcab92f1439a40eeb4c8b4ab1f82e4996fe3d918ce4a63b73',
}

async function verify(file, bytes, checksum) {
  assert.equal(statSync(file).size, bytes, file + ' size')
  const hash = createHash('sha256')
  for await (const chunk of createReadStream(file)) hash.update(chunk)
  assert.equal(hash.digest('hex'), checksum, file + ' checksum')
}

// Perform the comparison BEFORE attenuating peaks or reducing to 16-bit.
// Use one gain for the entire take, never boost a quiet reading.
function writeWav(path, samples, peak) {
  const gain = Math.min(1, Math.pow(10, -1 / 20) / peak)
  const data = Buffer.alloc(44 + samples.length * 2)
  data.write('RIFF')
  data.writeUInt32LE(data.length - 8, 4)
  data.write('WAVEfmt ', 8)
  data.writeUInt32LE(16, 16)
  data.writeUInt16LE(1, 20)
  data.writeUInt16LE(1, 22)
  data.writeUInt32LE(rate, 24)
  data.writeUInt32LE(2 * rate, 28)
  data.writeUInt16LE(2, 32)
  data.writeUInt16LE(16, 34)
  data.write('data', 36)
  data.writeUInt32LE(data.length - 44, 40)
  for (let i = 0; i < samples.length; i++) data.writeInt16LE(Math.round(samples[i] * 32767 * gain), 44 + 2 * i)
  writeFileSync(path, data, { flag: 'wx' })
}

async function compare(session, clip, path) {
  // Exact tensors captured from the installed KokoroTTS.generate invocation.
  const { ids, styleBits, speed } = clip.original
  const result = await session.run({
    input_ids: new ort.Tensor('int64', BigInt64Array.from(ids, BigInt), [1, ids.length]),
    style: new ort.Tensor('float32', new Float32Array(Uint32Array.from(styleBits).buffer), [1, 256]),
    speed: new ort.Tensor('float32', [speed], [1]),
  })
  const original = result.waveform.data
  const bytes = readFileSync(path)
  assert.ok(original instanceof Float32Array && original.length > 0, clip.name)
  assert.equal(bytes.length, original.byteLength, clip.name + ' frame count')
  const native = new Float32Array(bytes.buffer, bytes.byteOffset, bytes.length / 4)
  let peak = 0, energy = 0, difference = 0
  for (let i = 0; i < native.length; i++) {
    peak = Math.max(peak, Math.abs(native[i]))
    energy += native[i] * native[i]
    difference = Math.max(difference, Math.abs(native[i] - original[i]))
  }
  assert.ok(Number.isFinite(energy) && energy > 0, clip.name + ' invalid or silent waveform')
  assert.equal(difference, 0, clip.name + ' peak absolute error')
  console.log(clip.name + ': ' + native.length + ' samples match, ' + (native.length / rate).toFixed(3)
    + ' s, peak ' + peak.toFixed(3) + ', RMS ' + Math.sqrt(energy / native.length).toFixed(3))
  return { name: clip.name, native, peak }
}

export async function checkWaveforms({ clips, directory, scratch, run, tokenizerDirectory, listenDirectory, simulator, sdk, mapped }) {
  assert.ok(process.platform === 'darwin' && process.arch === 'arm64', 'Use an Apple silicon Mac')
  assert.equal(ort.env.versions.node, version, 'Use the locked npm runtime')
  const modules = join(directory, '../../../node_modules')
  const lib = join(modules, 'onnxruntime-node/bin/napi-v3/darwin/arm64')
  const model = join(tokenizerDirectory, 'onnx/model.onnx')
  await verify(model, 325532232, modelHash)
  const required = clips.some(c => c.name.startsWith('baritone-')) ? narrationStyles : styles
  for (const [voice, checksum] of Object.entries(required)) {
    await verify(join(modules, 'kokoro-js/voices', voice + '.bin'), 510 * 256 * 4, checksum)
  }
  const platform = simulator ? ['--sdk', 'iphonesimulator'] : []
  const target = simulator ? ['-target', 'arm64-apple-ios18.0-simulator'] : []
  let linkage, header
  if (simulator) {
    const archive = join(tokenizerDirectory, 'ort-ios.zip')
    await verify(archive, 44743208, simulatorHash)
    const framework = 'onnxruntime.xcframework/ios-arm64_x86_64-simulator/onnxruntime.framework'
    run('/usr/bin/unzip', ['-qj', archive, framework + '/onnxruntime',
      framework + '/Headers/onnxruntime_c_api.h', '-d', scratch])
    header = readFileSync(join(scratch, 'onnxruntime_c_api.h'))
    linkage = [join(scratch, 'onnxruntime'), '-framework', 'CoreML', '-framework', 'Accelerate', '-lc++']
  } else {
    header = readFileSync(join(tokenizerDirectory, 'onnxruntime_c_api.h'))
    writeFileSync(join(scratch, 'onnxruntime_c_api.h'), header, { flag: 'wx' })
    linkage = [join(lib, 'libonnxruntime.' + version + '.dylib'), '-Xlinker', '-rpath', '-Xlinker', lib]
  }
  assert.equal(createHash('sha256').update(header).digest('hex'), headerHash, 'Runtime C API header')
  const src = join(directory, 'pcm')
  const runtime = join(lib, 'libonnxruntime.' + version + '.dylib')
  let inputPath = model
  if (mapped) {
    // Only this trusted scratch output is accepted. No optimized artifacts
    // from a previous runtime, session, or externally supplied path.
    const converter = join(scratch, 'ConvertVoiceModel')
    inputPath = join(scratch, 'model.ort')
    run('xcrun', ['clang', '-std=c11', '-O2', '-Wall', '-Wextra', '-Werror', '-DBEREAN_CONVERT',
      '-I', scratch, join(src, 'ORTBridge.c'), runtime, '-Xlinker', '-rpath', '-Xlinker', lib, '-o', converter])
    console.log('Mac conversion process, before the playback measurement')
    process.stdout.write(run(converter, [model, inputPath]))
  }
  console.log((simulator ? 'Simulator' : 'Mac') + (mapped ? ' mapped' : ' original') + ' playback process')
  const object = join(scratch, 'ORTBridge.o')
  const executable = join(scratch, 'KokoroWaveProbe')
  run('xcrun', [...platform, 'clang', ...target, ...(sdk ? ['-isysroot', sdk] : []),
    '-std=c11', '-O2', '-Wall', '-Wextra', '-Werror', '-I', scratch, '-c', join(src, 'ORTBridge.c'), '-o', object])
  run('xcrun', [...platform, 'swiftc', ...target, ...(sdk ? ['-sdk', sdk] : []),
    '-O', '-module-cache-path', join(scratch, 'modules'), '-import-objc-header', join(src, 'ORTBridge.h'),
    join(src, 'KokoroWaveProbe.swift'), object, ...linkage, '-o', executable])

  // Sequential so the two engines never hold the 325 MB weights concurrently.
  const data = JSON.stringify(clips.map(c => c.native))
  process.stdout.write(simulator
    ? run('xcrun', ['simctl', 'spawn', simulator, executable, inputPath, scratch], data)
    : run(executable, [inputPath, scratch], data))
  const session = await ort.InferenceSession.create(model, {
    executionProviders: ['cpu'], intraOpNumThreads: 2, interOpNumThreads: 1,
    enableCpuMemArena: false, graphOptimizationLevel: 'all',
  })
  const verified = []
  try {
    for (const [i, clip] of clips.entries()) verified.push(await compare(session, clip, join(scratch, 'clip-' + i + '.f32')))
  } finally {
    await session.release()
  }
  if (listenDirectory) {
    mkdirSync(listenDirectory, { mode: 0o700 })
    for (const { name, native, peak } of verified) writeWav(join(listenDirectory, name + '.wav'), native, peak)
  }
}
