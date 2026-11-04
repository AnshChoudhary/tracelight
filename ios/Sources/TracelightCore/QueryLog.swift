import Foundation

public struct LogEntry: Codable, Equatable {
    public let ts: Double
    public let domain: String
    public let blocked: Bool
    public init(ts: Double, domain: String, blocked: Bool) { self.ts = ts; self.domain = domain; self.blocked = blocked }
}

/// The on-device lookup log shared between the tunnel and the app (JSON lines in the App Group container).
/// PRIVACY: hostnames are browsing history. The log is capped by count and age, stays on the device, and can be cleared.
public final class QueryLogStore {
    private let url: URL
    private let maxEntries: Int
    private let maxAge: TimeInterval
    private let lock = NSLock()
    private var pending: [LogEntry] = []

    public init(url: URL, maxEntries: Int = 5000, maxAge: TimeInterval = 24 * 3600) {
        self.url = url; self.maxEntries = maxEntries; self.maxAge = maxAge
    }

    /// Buffered; call flush() (the tunnel does it every few seconds) to write.
    public func append(_ e: LogEntry) {
        lock.lock(); defer { lock.unlock() }
        pending.append(e)
    }

    public func flush(now: Double = Date().timeIntervalSince1970) {
        lock.lock(); defer { lock.unlock() }
        if pending.isEmpty { return }
        var all = readUnlocked()
        all.append(contentsOf: pending)
        pending.removeAll()
        let cutoff = now - maxAge
        all = all.filter { $0.ts >= cutoff }
        if all.count > maxEntries { all = Array(all.suffix(maxEntries)) }
        writeUnlocked(all)
    }

    public func readAll() -> [LogEntry] {
        lock.lock(); defer { lock.unlock() }
        return readUnlocked()
    }

    public func clear() {
        lock.lock(); defer { lock.unlock() }
        pending.removeAll()
        try? FileManager.default.removeItem(at: url)
    }

    private func readUnlocked() -> [LogEntry] {
        guard let data = try? Data(contentsOf: url), let text = String(data: data, encoding: .utf8) else { return [] }
        let decoder = JSONDecoder()
        var out: [LogEntry] = []
        for line in text.split(separator: "\n") {
            if let d = line.data(using: .utf8), let e = try? decoder.decode(LogEntry.self, from: d) { out.append(e) }
        }
        return out
    }

    private func writeUnlocked(_ entries: [LogEntry]) {
        let encoder = JSONEncoder()
        var text = ""
        for e in entries {
            if let d = try? encoder.encode(e), let s = String(data: d, encoding: .utf8) { text += s + "\n" }
        }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? text.data(using: .utf8)?.write(to: url, options: .atomic)
    }
}
