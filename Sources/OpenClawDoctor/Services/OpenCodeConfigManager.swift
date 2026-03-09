import Foundation

/// Manages opencode installation and configuration
actor OpenCodeConfigManager {

    static let shared = OpenCodeConfigManager()

    private let homePath: String
    private let opencodeBinPaths: [String]
    private let opencodeConfigPath: String

    private init() {
        self.homePath = NSHomeDirectory()
        self.opencodeBinPaths = [
            "\(NSHomeDirectory())/.opencode/bin/opencode",
            "/opt/homebrew/bin/opencode",
            "/usr/local/bin/opencode"
        ]
        self.opencodeConfigPath = "\(NSHomeDirectory())/.opencode/config.json"
    }

    // MARK: - Installation Status

    struct InstallStatus {
        var isInstalled: Bool = false
        var version: String?
        var path: String?
        var configExists: Bool = false
    }

    func checkInstall() -> InstallStatus {
        var status = InstallStatus()

        if let path = opencodeBinPaths.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) {
            status.isInstalled = true
            status.path = path
            status.version = getVersion(path: path)
        }

        status.configExists = FileManager.default.fileExists(atPath: opencodeConfigPath)
        return status
    }

    private func getVersion(path: String) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = ["--version"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            process.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            return String(data: data, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .components(separatedBy: "\n").first
        } catch { return nil }
    }

    // MARK: - Model Configuration

    struct ModelConfig {
        var provider: String = ""       // e.g. "openai", "anthropic", "dashscope"
        var model: String = ""          // e.g. "gpt-4o", "claude-sonnet-4-20250514"
        var apiKey: String = ""
        var baseURL: String = ""
    }

    /// Known providers with default models and base URLs
    static let knownProviders: [(id: String, name: String, defaultModel: String, defaultBaseURL: String)] = [
        ("openai", "OpenAI", "gpt-4o", "https://api.openai.com/v1"),
        ("anthropic", "Anthropic", "claude-sonnet-4-20250514", "https://api.anthropic.com"),
        ("dashscope", "阿里云 DashScope", "qwen-max", "https://dashscope.aliyuncs.com/compatible-mode/v1"),
        ("minimax", "MiniMax", "MiniMax-M2.5-highspeed", "https://api.minimax.chat/v1"),
        ("deepseek", "DeepSeek", "deepseek-chat", "https://api.deepseek.com"),
        ("openrouter", "OpenRouter", "openai/gpt-4o", "https://openrouter.ai/api/v1"),
        ("custom", "自定义", "", ""),
    ]

    /// Read current opencode config
    func readConfig() -> ModelConfig {
        var config = ModelConfig()

        guard let data = FileManager.default.contents(atPath: opencodeConfigPath),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return config
        }

        // Read provider info
        if let provider = json["provider"] as? [String: Any] {
            if let id = provider["id"] as? String { config.provider = id }
            if let models = provider["models"] as? [String: Any],
               let chat = models["chat"] as? String {
                config.model = chat
            }
        }

        // Read from providers map format
        if let providers = json["providers"] as? [String: Any] {
            for (key, value) in providers {
                if let prov = value as? [String: Any] {
                    config.provider = key
                    if let apiKey = prov["apiKey"] as? String { config.apiKey = apiKey }
                    if let baseURL = prov["baseUrl"] as? String { config.baseURL = baseURL }
                    break
                }
            }
        }

        return config
    }

    /// Write opencode config.json
    func writeConfig(_ config: ModelConfig) -> Bool {
        // Build config structure
        let configDict: [String: Any] = [
            "provider": [
                "id": config.provider,
                "models": [
                    "chat": config.model,
                    "edit": config.model,
                ]
            ] as [String: Any],
            "providers": [
                config.provider: [
                    "apiKey": config.apiKey,
                    "baseUrl": config.baseURL,
                ] as [String: Any]
            ]
        ]

        // Ensure directory exists
        let configDir = (opencodeConfigPath as NSString).deletingLastPathComponent
        try? FileManager.default.createDirectory(atPath: configDir, withIntermediateDirectories: true)

        guard let jsonData = try? JSONSerialization.data(withJSONObject: configDict, options: [.prettyPrinted, .sortedKeys]) else {
            DoctorLogger.shared.log("Failed to serialize opencode config", level: .error)
            return false
        }

        do {
            try jsonData.write(to: URL(fileURLWithPath: opencodeConfigPath))
            DoctorLogger.shared.log("opencode config written to \(opencodeConfigPath)")
            return true
        } catch {
            DoctorLogger.shared.log("Failed to write opencode config: \(error)", level: .error)
            return false
        }
    }

    /// Install opencode via script
    func getInstallCommand() -> String {
        return "curl -fsSL https://opencode.ai/install | bash"
    }
}
