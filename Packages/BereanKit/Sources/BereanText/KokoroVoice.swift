import Foundation

/// The installed catalog remains compatible with the original voice IDs. A
/// local reading preset has no cloud ID and never doubles as an asset path.
public struct KokoroVoice: Hashable, Sendable {
    // Match src/lib/tts/kokoro/kokoroVoiceData.ts, including the two exclusions.
    public static let catalogIDs = [
        "af_heart", "af_bella", "af_nicole", "af_aoede", "af_kore", "af_sarah",
        "af_nova", "af_sky", "af_alloy", "af_jessica", "af_river",
        "am_fenrir", "am_michael", "am_puck", "am_echo", "am_eric", "am_liam", "am_onyx",
        "bf_emma", "bf_isabella", "bm_fable", "bm_george", "bf_alice", "bf_lily",
        "bm_daniel", "bm_lewis"
    ]

    /// A low register with more movement at clause breaks. Uses two installed
    /// US styles at the same token count in a single synthesis pass.
    public static let baritone = KokoroVoice(primary: "am_onyx", secondary: "am_michael")

    public let primary: String
    private let secondary: String?
    public var catalogID: String? { secondary == nil ? primary : nil }
    public var american: Bool { primary.hasPrefix("a") }
    public var requiredAssets: [String] { [primary, secondary].compactMap { $0 } }

    /// A fixed delivery for this preset. User speed belongs to the
    /// pitch-preserving player, independent of the synthesis and cache key.
    public var synthesisSpeed: Float { self == .baritone ? 0.855 : 1 }

    public init?(catalogID: String) {
        guard Self.catalogIDs.contains(catalogID) else { return nil }
        self.init(primary: catalogID, secondary: nil)
    }

    private init(primary: String, secondary: String?) {
        self.primary = primary
        self.secondary = secondary
    }

    public enum Failure: Error, Equatable {
        case invalidTokenCount, invalidStyle(String)
    }

    /// The caller supplies verified style data. Read one row per voice,
    /// including BOS/EOS in the token count as in kokoro-js.
    public func style(tokenCount: Int, read: (String) throws -> Data) throws -> [Float] {
        guard (2...512).contains(tokenCount) else { throw Failure.invalidTokenCount }
        let width = 256, rows = 510
        let offset = min(tokenCount - 2, rows - 1) * width
        func vector(_ name: String) throws -> [Float] {
            let bytes = try read(name)
            guard bytes.count == rows * width * 4 else { throw Failure.invalidStyle(name) }
            let values = bytes.withUnsafeBytes { buffer in
                (0..<width).map { index in
                    let bits = buffer.loadUnaligned(fromByteOffset: (offset + index) * 4, as: UInt32.self)
                    return Float(bitPattern: UInt32(littleEndian: bits))
                }
            }
            guard values.allSatisfy(\.isFinite) else { throw Failure.invalidStyle(name) }
            return values
        }
        let base = try vector(primary)
        guard let secondary else { return base }
        let other = try vector(secondary)
        // Independent weights for the two 128-element style blocks. A single
        // uniform mix raised the register before the phrasing became expressive.
        return base.indices.map { i in
            let fraction = i < 128 ? 0.12 : 0.52
            let original = Double(base[i])
            return Float(original + (Double(other[i]) - original) * fraction)
        }
    }
}
