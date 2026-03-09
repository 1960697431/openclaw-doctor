import Foundation

/// Manages the LaunchAgent plist for login-item auto-start
final class LaunchAgentManager {

    static let shared = LaunchAgentManager()

    private let label = "com.openclaw.doctor"
    private let plistPath: String

    private init() {
        let home = NSHomeDirectory()
        self.plistPath = "\(home)/Library/LaunchAgents/\(label).plist"
    }

    /// Whether the LaunchAgent plist exists (i.e. auto-start is enabled)
    var isEnabled: Bool {
        FileManager.default.fileExists(atPath: plistPath)
    }

    /// Path to the currently running app bundle (or built binary)
    private var appPath: String? {
        // Try to find the .app bundle path
        let bundlePath = Bundle.main.bundlePath
        if bundlePath.hasSuffix(".app") {
            return bundlePath
        }
        // If running from Xcode or swift build, find the binary
        if let execPath = Bundle.main.executablePath {
            return execPath
        }
        return nil
    }

    /// Install the LaunchAgent plist for login auto-start
    func enable() -> Bool {
        guard let path = appPath else {
            DoctorLogger.shared.log("Cannot determine app path for LaunchAgent", level: .warning)
            return false
        }

        // Determine the program path
        let programPath: String
        if path.hasSuffix(".app") {
            // Use `open -a` to launch the .app bundle
            programPath = path
        } else {
            programPath = path
        }

        let isAppBundle = path.hasSuffix(".app")

        var plistDict: [String: Any] = [
            "Label": label,
            "RunAtLoad": true,
            "KeepAlive": false,
            "ProcessType": "Interactive",
        ]

        if isAppBundle {
            plistDict["ProgramArguments"] = ["/usr/bin/open", "-a", programPath]
        } else {
            plistDict["ProgramArguments"] = [programPath]
        }

        // Ensure LaunchAgents directory exists
        let launchAgentsDir = (plistPath as NSString).deletingLastPathComponent
        try? FileManager.default.createDirectory(atPath: launchAgentsDir, withIntermediateDirectories: true)

        // Write plist
        let plistData = try? PropertyListSerialization.data(
            fromPropertyList: plistDict,
            format: .xml,
            options: 0
        )

        guard let data = plistData else {
            DoctorLogger.shared.log("Failed to serialize LaunchAgent plist", level: .error)
            return false
        }

        do {
            try data.write(to: URL(fileURLWithPath: plistPath))
            DoctorLogger.shared.log("LaunchAgent installed at \(plistPath)")
            return true
        } catch {
            DoctorLogger.shared.log("Failed to write LaunchAgent: \(error)", level: .error)
            return false
        }
    }

    /// Remove the LaunchAgent plist
    func disable() -> Bool {
        guard FileManager.default.fileExists(atPath: plistPath) else {
            return true // Already disabled
        }

        do {
            try FileManager.default.removeItem(atPath: plistPath)
            DoctorLogger.shared.log("LaunchAgent removed")
            return true
        } catch {
            DoctorLogger.shared.log("Failed to remove LaunchAgent: \(error)", level: .error)
            return false
        }
    }
}
