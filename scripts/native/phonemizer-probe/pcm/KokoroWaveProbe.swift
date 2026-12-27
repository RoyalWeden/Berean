import Foundation

private struct Input: Decodable {
    let ids: [Int64]
    let styleBits: [UInt32]
    let speed: Float
}

private enum Failure: Error { case usage, create, invalid(Int), render(Int) }

private func run() throws {
    guard CommandLine.arguments.count == 3 else { throw Failure.usage }
    let folder = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
    let inputs = try JSONDecoder().decode([Input].self, from: FileHandle.standardInput.readDataToEndOfFile())
    guard !inputs.isEmpty else { throw Failure.usage }
    let model = CommandLine.arguments[1]
    guard let engine = voice_session_open(model, model.hasSuffix(".ort") ? 1 : 0) else { throw Failure.create }
    defer { voice_session_close(engine) }
    for (i, item) in inputs.enumerated() {
        let style = item.styleBits.map(Float.init(bitPattern:))
        guard style.count == 256, style.allSatisfy(\.isFinite), (2...512).contains(item.ids.count),
              item.ids.allSatisfy({ (0..<178).contains($0) }) else { throw Failure.invalid(i) }
        let path = folder.appendingPathComponent("clip-\(i).f32").path
        let clock = ContinuousClock()
        let began = clock.now
        let result = voice_session_render(engine, item.ids, item.ids.count, style, item.speed, path)
        guard result != 0 else { throw Failure.render(i) }
        print("Clip \(i + 1) rendered in \(began.duration(to: clock.now))")
    }
}
try run()
