import Foundation

public enum SimLogLevel: String, Codable, Sendable {
    case debug = "DEBUG"
    case info = "INFO"
    case warning = "WARN"
    case error = "ERROR"
}

public final class SimLogger: @unchecked Sendable {
    public static let shared = SimLogger()
    private let lock = NSLock()
    private var entries: [String] = []
    private let maxEntries = 500

    private init() {}

    public func log(_ level: SimLogLevel, _ category: String, _ message: String) {
        let line = "[\(level.rawValue)][\(category)] \(message)"
        lock.lock()
        entries.append(line)
        if entries.count > maxEntries {
            entries.removeFirst(entries.count - maxEntries)
        }
        lock.unlock()
        #if DEBUG
        print(line)
        #endif
    }

    public func recentLogs() -> [String] {
        lock.lock()
        defer { lock.unlock() }
        return entries
    }
}

public enum SimError: Error, LocalizedError, Equatable {
    case invalidVehiclePackage(String)
    case missingAsset(String)
    case saveCorrupted(String)
    case ioFailure(String)

    public var errorDescription: String? {
        switch self {
        case .invalidVehiclePackage(let msg): return "Invalid vehicle package: \(msg)"
        case .missingAsset(let msg): return "Missing vehicle asset: \(msg)"
        case .saveCorrupted(let msg): return "Save file corrupted: \(msg)"
        case .ioFailure(let msg): return "I/O failure: \(msg)"
        }
    }
}
