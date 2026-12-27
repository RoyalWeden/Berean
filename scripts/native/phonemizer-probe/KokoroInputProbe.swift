import Foundation

// Each case crosses the original JS generator independently of this probe.
// Optional reading cases retain the unmodified IPA to exercise native fixes.
private struct InputFixture: Decodable {
    struct Sample: Decodable {
        let english: String?
        let phonemes: String
        let voice: String
        let speed: Float
        let reading: Bool?
    }

    let vocabulary: [String: Int64]
    let boundaryID: Int64
    let unknownID: Int64?
    let maximumTokenCount: Int
    let samples: [Sample]

    func modelInputs(folder: URL) throws -> [ModelInputs] {
        let tokenizer = try KokoroTokenizer(vocabulary: vocabulary, boundaryID: boundaryID,
                                           unknownID: unknownID, maximumTokenCount: maximumTokenCount)
        var styles: [String: Data] = [:]
        return try samples.map { sample in
            let voice: KokoroVoice
            if sample.voice == "baritone", sample.reading == true {
                voice = .baritone
            } else if let original = KokoroVoice(catalogID: sample.voice) {
                voice = original
            } else {
                throw ProbeError.invalidVoice
            }
            let reading = sample.reading == true
            let phonemes = reading
                ? KokoroPronunciation.reading(sample.phonemes, for: sample.english ?? "", american: voice.american)
                : sample.phonemes
            let encoding = tokenizer.encode(phonemes)
            if reading && (encoding.isSilent || encoding.truncated) { throw ProbeError.invalidReading }
            let style = try voice.style(tokenCount: encoding.ids.count) { name in
                if let bytes = styles[name] { return bytes }
                let file = folder.appendingPathComponent(name).appendingPathExtension("bin")
                let bytes = try Data(contentsOf: file, options: [.mappedIfSafe])
                styles[name] = bytes
                return bytes
            }
            return ModelInputs(ids: encoding.ids, styleBits: style.map(\.bitPattern),
                               speed: reading ? voice.synthesisSpeed : sample.speed)
        }
    }
}

private enum ProbeError: Error { case invalidArguments, invalidVoice, invalidReading }

private struct ModelInputs: Encodable {
    let ids: [Int64]
    let styleBits: [UInt32]
    let speed: Float
}

@main private enum Probe {
    static func main() throws {
        guard CommandLine.arguments.count == 2 else { throw ProbeError.invalidArguments }
        let folder = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let data = FileHandle.standardInput.readDataToEndOfFile()
        let fixture = try JSONDecoder().decode(InputFixture.self, from: data)
        FileHandle.standardOutput.write(try JSONEncoder().encode(fixture.modelInputs(folder: folder)))
    }
}
