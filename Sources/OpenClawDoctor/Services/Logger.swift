import Foundation

/// Simple file logger
final class DoctorLogger {
    static let shared = DoctorLogger()

    private let logFileURL: URL
    private let dateFormatter: DateFormatter
    private let queue = DispatchQueue(label: "doctor.logger", qos: .utility)

    enum Level: String {
        case info = "INFO"
        case warning = "WARN"
        case error = "ERROR"
    }

    private let maxLogSize: UInt64 = 5 * 1024 * 1024 // 5 MB
    private let maxBackups = 3

    private init() {
        let logDir = NSHomeDirectory() + "/.openclaw/logs"
        try? FileManager.default.createDirectory(atPath: logDir, withIntermediateDirectories: true)
        self.logFileURL = URL(fileURLWithPath: logDir + "/doctor.log")
        self.dateFormatter = DateFormatter()
        self.dateFormatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
    }

    func log(_ message: String, level: Level = .info) {
        queue.async { [weak self] in
            guard let self = self else { return }
            let timestamp = self.dateFormatter.string(from: Date())
            let line = "[\(timestamp)] [\(level.rawValue)] \(message)\n"

            if let data = line.data(using: .utf8) {
                if FileManager.default.fileExists(atPath: self.logFileURL.path) {
                    // Check if rotation needed
                    self.rotateIfNeeded()

                    if let handle = try? FileHandle(forWritingTo: self.logFileURL) {
                        handle.seekToEndOfFile()
                        handle.write(data)
                        handle.closeFile()
                    }
                } else {
                    try? data.write(to: self.logFileURL)
                }
            }

            #if DEBUG
            print(line, terminator: "")
            #endif
        }
    }

    /// Rotate log file if it exceeds maxLogSize
    private func rotateIfNeeded() {
        let fm = FileManager.default
        guard let attrs = try? fm.attributesOfItem(atPath: logFileURL.path),
              let size = attrs[.size] as? UInt64,
              size >= maxLogSize else { return }

        let basePath = logFileURL.path

        // Remove oldest backup
        let oldestPath = "\(basePath).\(maxBackups)"
        try? fm.removeItem(atPath: oldestPath)

        // Shift existing backups
        for i in stride(from: maxBackups - 1, through: 1, by: -1) {
            let from = "\(basePath).\(i)"
            let to = "\(basePath).\(i + 1)"
            try? fm.moveItem(atPath: from, toPath: to)
        }

        // Move current log to .1
        try? fm.moveItem(atPath: basePath, toPath: "\(basePath).1")
    }
}
