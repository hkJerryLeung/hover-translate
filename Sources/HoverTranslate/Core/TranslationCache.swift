/// Bound both the number of words and the combined UTF-8 payloads. Lookup
/// stays constant-time. Only a miss at capacity scans up to 300 timestamps.
struct TranslationCache {
    private struct Entry {
        let translated: String
        let bytes: Int
        var use: UInt64
    }

    private var entries: [String: Entry] = [:]
    private var clock: UInt64 = 0
    private var bytes = 0
    private let byteLimit = 1024 * 1024
    private let countLimit = 300

    mutating func lookup(_ source: String) -> String? {
        guard var entry = entries[source] else { return nil }
        clock += 1
        entry.use = clock
        entries[source] = entry
        return entry.translated
    }

    mutating func store(_ translated: String, for source: String) {
        let cost = source.utf8.count + translated.utf8.count
        if let old = entries.removeValue(forKey: source) { bytes -= old.bytes }
        guard cost <= byteLimit else { return }
        while entries.count >= countLimit || bytes + cost > byteLimit {
            guard let oldest = entries.min(by: { $0.value.use < $1.value.use }) else { return }
            entries.removeValue(forKey: oldest.key)
            bytes -= oldest.value.bytes
        }
        clock += 1
        entries[source] = Entry(translated: translated, bytes: cost, use: clock)
        bytes += cost
    }
}
