import Foundation

public enum LogLevel: String, Sendable {
    case debug = "DEBUG"
    case info = "INFO"
    case warn = "WARN"
    case error = "ERROR"
}

/// Thread-safe file + console + in-memory ring-buffer logger for easy bug diagnosis.
public final class GameLogger: @unchecked Sendable {
    public static let shared = GameLogger()

    private let lock = NSLock()
    private var memoryLines: [String] = []
    private let maxMemoryLines = 300
    private let maxFileBytes: UInt64 = 5 * 1024 * 1024
    private let formatter: DateFormatter
    public let logFileURL: URL

    private init() {
        let df = DateFormatter()
        df.dateFormat = "HH:mm:ss.SSS"
        self.formatter = df

        let logsDir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Logs/MurdererDetective", isDirectory: true)
        try? FileManager.default.createDirectory(at: logsDir, withIntermediateDirectories: true)
        self.logFileURL = logsDir.appendingPathComponent("game.log")

        rotateIfNeeded()
        writeHeader()
    }

    private func writeHeader() {
        let line = "\n===== 《凶手查案》启动 \(Date()) | 日志文件: \(logFileURL.path) =====\n"
        appendToFile(line)
    }

    private func rotateIfNeeded() {
        let fm = FileManager.default
        guard let attrs = try? fm.attributesOfItem(atPath: logFileURL.path),
              let size = attrs[.size] as? UInt64,
              size > maxFileBytes else { return }
        let backup = logFileURL.deletingLastPathComponent().appendingPathComponent("game.prev.log")
        try? fm.removeItem(at: backup)
        try? fm.moveItem(at: logFileURL, to: backup)
    }

    public func log(_ level: LogLevel, category: String, _ message: String) {
        let ts = formatter.string(from: Date())
        let formatted = "[\(ts)] [\(level.rawValue)] [\(category)] \(message)"
        lock.lock()
        memoryLines.append(formatted)
        if memoryLines.count > maxMemoryLines {
            memoryLines.removeFirst(memoryLines.count - maxMemoryLines)
        }
        lock.unlock()

        print(formatted)
        fflush(stdout)
        appendToFile(formatted + "\n")
    }

    public func debug(_ category: String, _ message: String) { log(.debug, category: category, message) }
    public func info(_ category: String, _ message: String) { log(.info, category: category, message) }
    public func warn(_ category: String, _ message: String) { log(.warn, category: category, message) }
    public func error(_ category: String, _ message: String) { log(.error, category: category, message) }

    public func recentLines(limit: Int = 120) -> [String] {
        lock.lock()
        defer { lock.unlock() }
        if memoryLines.count <= limit { return memoryLines }
        return Array(memoryLines.suffix(limit))
    }

    public func clearMemory() {
        lock.lock()
        memoryLines.removeAll()
        lock.unlock()
    }

    private func appendToFile(_ text: String) {
        guard let data = text.data(using: .utf8) else { return }
        lock.lock()
        defer { lock.unlock() }
        let fm = FileManager.default
        if !fm.fileExists(atPath: logFileURL.path) {
            fm.createFile(atPath: logFileURL.path, contents: data)
            return
        }
        if let handle = try? FileHandle(forWritingTo: logFileURL) {
            defer { try? handle.close() }
            do {
                try handle.seekToEnd()
                try handle.write(contentsOf: data)
            } catch {}
        }
    }
}
