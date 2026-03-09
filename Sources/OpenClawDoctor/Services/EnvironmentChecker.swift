import Foundation

/// Information about a CLI dependency
struct DependencyInfo: Codable {
    var name: String
    var isInstalled: Bool = false
    var version: String?
    var path: String?
    var state: ServiceState = .unknown
}

/// Information about the configured AI model and API
struct ModelInfo: Codable {
    var primaryModel: String?
    var provider: String?
    var fallbackCount: Int = 0
    var apiKeyPresent: Bool = false
    var baseURL: String?
    var providerCount: Int = 0
    var providerNames: [String] = []
    var state: ServiceState = .unknown
}

/// Information about opencode's own configuration
struct OpenCodeConfig: Codable {
    var isInstalled: Bool = false
    var hasConfig: Bool = false
    var configuredModel: String?
    var configuredProvider: String?
    var apiKeyPresent: Bool = false
    var state: ServiceState = .unknown
}

/// Aggregated environment check results
struct EnvironmentStatus: Codable {
    var opencode = DependencyInfo(name: "opencode")
    var openclaw = DependencyInfo(name: "openclaw")
    var node = DependencyInfo(name: "Node.js")
    var model = ModelInfo()
    var opencodeConfig = OpenCodeConfig()
    var lastChecked: Date = Date()

    var overallState: ServiceState {
        if !opencode.isInstalled || !openclaw.isInstalled {
            return .down
        }
        if model.state == .down || !node.isInstalled {
            return .degraded
        }
        if opencode.state == .healthy && openclaw.state == .healthy && model.state == .healthy {
            return .healthy
        }
        return .degraded
    }
}

/// Checks CLI tools, model config, and API connectivity
actor EnvironmentChecker {

    static let shared = EnvironmentChecker()

    private let openclawConfigPath: String
    private let opencodeConfigPath: String
    private let homePath: String

    private init() {
        self.homePath = NSHomeDirectory()
        self.openclawConfigPath = homePath + "/.openclaw/openclaw.json"
        self.opencodeConfigPath = homePath + "/.opencode/config.json"
    }

    /// Run all environment checks
    func check() async -> (EnvironmentStatus, HealthEvent?) {
        let logger = DoctorLogger.shared
        logger.log("Environment check starting")

        var status = EnvironmentStatus()
        status.lastChecked = Date()

        // Check CLI tools in parallel
        async let oc = checkCLI(name: "opencode", possiblePaths: [
            "\(homePath)/.opencode/bin/opencode",
            "/opt/homebrew/bin/opencode",
            "/usr/local/bin/opencode"
        ])
        async let cl = checkCLI(name: "openclaw", possiblePaths: [
            "/opt/homebrew/bin/openclaw",
            "/usr/local/bin/openclaw"
        ])
        async let nd = checkCLI(name: "node", possiblePaths: [
            "/opt/homebrew/bin/node",
            "/usr/local/bin/node",
            "/usr/bin/node"
        ])

        status.opencode = await oc
        status.openclaw = await cl
        status.node = await nd

        // Check model/API config from openclaw.json
        status.model = checkModelConfig()

        // Check opencode's own config
        status.opencodeConfig = checkOpenCodeConfig(status.opencode)

        // Generate event if something is wrong
        var event: HealthEvent? = nil
        let overall = status.overallState
        if overall == .down {
            event = HealthEvent(
                severity: .critical,
                category: .system,
                title: "关键依赖缺失",
                detail: missingDepsDetail(status)
            )
        } else if overall == .degraded {
            event = HealthEvent(
                severity: .warning,
                category: .system,
                title: "环境配置不完整",
                detail: missingDepsDetail(status)
            )
        } else if status.opencodeConfig.state != .healthy {
            event = HealthEvent(
                severity: .info,
                category: .opencode,
                title: "opencode 配置待完善",
                detail: opencodeConfigDetail(status.opencodeConfig)
            )
        }

        logger.log("Environment check done: \(overall.rawValue)")
        return (status, event)
    }

    // MARK: - CLI Check

    private func checkCLI(name: String, possiblePaths: [String]) -> DependencyInfo {
        var info = DependencyInfo(name: name)

        // Find binary
        let foundPath = possiblePaths.first { FileManager.default.isExecutableFile(atPath: $0) }

        if let path = foundPath {
            info.isInstalled = true
            info.path = path
            info.version = getVersion(path: path)
            info.state = .healthy
        } else {
            // Try `which` as fallback
            if let whichPath = runSimpleCommand("/usr/bin/which", args: [name])?.trimmingCharacters(in: .whitespacesAndNewlines),
               !whichPath.isEmpty,
               FileManager.default.isExecutableFile(atPath: whichPath) {
                info.isInstalled = true
                info.path = whichPath
                info.version = getVersion(path: whichPath)
                info.state = .healthy
            } else {
                info.state = .down
            }
        }

        return info
    }

    private func getVersion(path: String) -> String? {
        return runSimpleCommand(path, args: ["--version"])?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .components(separatedBy: "\n").first
    }

    // MARK: - Model/API Config Check (reads openclaw.json)

    private func checkModelConfig() -> ModelInfo {
        var model = ModelInfo()

        guard let data = FileManager.default.contents(atPath: openclawConfigPath),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            model.state = .down
            return model
        }

        // Extract providers
        if let models = json["models"] as? [String: Any],
           let providers = models["providers"] as? [String: Any] {
            model.providerCount = providers.count
            model.providerNames = Array(providers.keys).sorted()
        }

        // Extract primary model
        if let agents = json["agents"] as? [String: Any],
           let defaults = agents["defaults"] as? [String: Any],
           let modelConfig = defaults["model"] as? [String: Any] {
            model.primaryModel = modelConfig["primary"] as? String
            if let fallbacks = modelConfig["fallbacks"] as? [String] {
                model.fallbackCount = fallbacks.count
            }

            // Extract provider name from primary model (e.g. "minimax/MiniMax-M2.5" → "minimax")
            if let primary = model.primaryModel, primary.contains("/") {
                model.provider = String(primary.split(separator: "/").first ?? "")
            }
        }

        // Check API key for the PRIMARY model's provider specifically
        if let providerName = model.provider,
           let models = json["models"] as? [String: Any],
           let providers = models["providers"] as? [String: Any],
           let providerConfig = providers[providerName] as? [String: Any] {
            let apiKey = providerConfig["apiKey"] as? String ?? ""
            // Resolve env var references like ${MINIMAX_API_KEY}
            if apiKey.hasPrefix("${") && apiKey.hasSuffix("}") {
                let envVarName = String(apiKey.dropFirst(2).dropLast(1))
                // Check if env var is defined in openclaw.json env.vars
                if let env = json["env"] as? [String: Any],
                   let vars = env["vars"] as? [String: Any],
                   let envValue = vars[envVarName] as? String, !envValue.isEmpty {
                    model.apiKeyPresent = true
                } else {
                    // Also check process environment
                    model.apiKeyPresent = ProcessInfo.processInfo.environment[envVarName] != nil
                }
            } else {
                model.apiKeyPresent = !apiKey.isEmpty
            }
            model.baseURL = providerConfig["baseUrl"] as? String
        } else {
            // Fallback: check if ANY provider has a valid API key
            if let models = json["models"] as? [String: Any],
               let providers = models["providers"] as? [String: Any] {
                for (_, value) in providers {
                    if let prov = value as? [String: Any],
                       let apiKey = prov["apiKey"] as? String, !apiKey.isEmpty {
                        if apiKey.hasPrefix("${") {
                            // env var — check openclaw.json env.vars
                            let envVarName = String(apiKey.dropFirst(2).dropLast(1))
                            if let env = json["env"] as? [String: Any],
                               let vars = env["vars"] as? [String: Any],
                               let envValue = vars[envVarName] as? String, !envValue.isEmpty {
                                model.apiKeyPresent = true
                                break
                            }
                        } else {
                            model.apiKeyPresent = true
                            break
                        }
                    }
                }
            }
        }

        // Determine state
        if model.primaryModel != nil && model.providerCount > 0 && model.apiKeyPresent {
            model.state = .healthy
        } else if model.providerCount > 0 {
            model.state = .degraded
        } else {
            model.state = .down
        }

        return model
    }

    // MARK: - opencode Config Check

    private func checkOpenCodeConfig(_ opencodeDepInfo: DependencyInfo) -> OpenCodeConfig {
        var config = OpenCodeConfig()
        config.isInstalled = opencodeDepInfo.isInstalled

        guard let data = FileManager.default.contents(atPath: opencodeConfigPath),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            config.state = config.isInstalled ? .degraded : .down
            return config
        }

        config.hasConfig = true

        // Read provider info
        if let provider = json["provider"] as? [String: Any] {
            config.configuredProvider = provider["id"] as? String
            if let models = provider["models"] as? [String: Any] {
                config.configuredModel = models["chat"] as? String
            }
        }

        // Read API key from providers map
        if let providers = json["providers"] as? [String: Any] {
            for (_, value) in providers {
                if let prov = value as? [String: Any],
                   let apiKey = prov["apiKey"] as? String, !apiKey.isEmpty {
                    config.apiKeyPresent = true
                    break
                }
            }
        }

        // Determine state
        if config.configuredModel != nil && config.apiKeyPresent {
            config.state = .healthy
        } else {
            config.state = .degraded
        }

        return config
    }

    // MARK: - Helpers

    private func missingDepsDetail(_ status: EnvironmentStatus) -> String {
        var issues: [String] = []
        if !status.opencode.isInstalled { issues.append("opencode 未安装") }
        if !status.openclaw.isInstalled { issues.append("openclaw 未安装") }
        if !status.node.isInstalled { issues.append("Node.js 未安装") }
        if status.model.state != .healthy { issues.append("openclaw 模型/API 配置不完整") }
        return issues.joined(separator: "、")
    }

    private func opencodeConfigDetail(_ config: OpenCodeConfig) -> String {
        var issues: [String] = []
        if !config.isInstalled { issues.append("未安装") }
        if !config.hasConfig { issues.append("未配置") }
        if config.configuredModel == nil { issues.append("未设置模型") }
        if !config.apiKeyPresent { issues.append("缺少 API Key") }
        return issues.isEmpty ? "配置完整" : issues.joined(separator: "、")
    }

    private func runSimpleCommand(_ path: String, args: [String]) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = args
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        // Set PATH
        var env = ProcessInfo.processInfo.environment
        let home = NSHomeDirectory()
        let extraPaths = [
            "\(home)/.opencode/bin",
            "\(home)/.bun/bin",
            "/opt/homebrew/bin",
            "/usr/local/bin",
            "/usr/bin",
            "/bin"
        ]
        env["PATH"] = extraPaths.joined(separator: ":") + ":" + (env["PATH"] ?? "")
        process.environment = env

        do {
            try process.run()
            process.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            return String(data: data, encoding: .utf8)
        } catch {
            return nil
        }
    }
}
