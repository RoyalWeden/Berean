/// Last successful reads for a single reader visit. A missing service and a failed
/// read are both unavailable. A successful empty collection really clears the marks.
public struct ChapterAnnotationSnapshot<Key: Hashable, Value> {
    private var values: [Key: Value] = [:]
    public private(set) var unavailable: Set<Key> = []

    public init() {}
    public subscript(key: Key) -> Value? { values[key] }

    public mutating func refresh(_ keys: Set<Key>, read: (Key) throws -> Value?) {
        values = values.filter { keys.contains($0.key) }
        unavailable.removeAll()
        for key in keys {
            if let value = try? read(key) {
                values[key] = value
            } else {
                unavailable.insert(key)
            }
        }
    }
}
