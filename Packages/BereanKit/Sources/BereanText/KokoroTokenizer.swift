/// Scalar tokenizer for the verified English Kokoro vocabulary. The supplied
/// ID table and normalization policy must match the installed model revision.
public struct KokoroTokenizer: Sendable {
    public struct Encoding: Sendable, Equatable {
        public let ids: [Int64]
        /// Keep truncated IDs for compatibility tests. A player must split
        /// and retry the text to avoid skipping any part of a reading.
        public let truncated: Bool
        public var isSilent: Bool { ids.count <= 2 && !truncated }
    }

    public enum Failure: Error { case invalidVocabulary }
    private let scalars: [Unicode.Scalar: Int64]
    private let boundary: Int64
    private let unknown: Int64?
    private let limit: Int

    public init(vocabulary: [String: Int64], boundaryID: Int64, unknownID: Int64? = nil,
                maximumTokenCount: Int = 512) throws {
        guard (2...512).contains(maximumTokenCount), vocabulary.values.contains(boundaryID),
              unknownID.map({ vocabulary.values.contains($0) }) ?? true else {
            throw Failure.invalidVocabulary
        }
        var table: [Unicode.Scalar: Int64] = [:]
        for (token, id) in vocabulary {
            guard token.unicodeScalars.count == 1, let scalar = token.unicodeScalars.first,
                  (0..<178).contains(id) else { throw Failure.invalidVocabulary }
            table[scalar] = id
        }
        scalars = table
        boundary = boundaryID
        unknown = unknownID
        limit = maximumTokenCount
    }

    public func encode(_ phonemes: String) -> Encoding {
        var ids = [boundary]
        for scalar in phonemes.unicodeScalars {
            guard let id = scalars[scalar] ?? unknown else { continue }
            ids.append(id)
            // Original truncation occurs after padding. At 511 input scalars
            // the 512th slot is occupied, leaving no room for EOS.
            if ids.count == limit { return Encoding(ids: ids, truncated: true) }
        }
        ids.append(boundary)
        return Encoding(ids: ids, truncated: false)
    }
}
