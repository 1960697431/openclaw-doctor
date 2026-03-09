import Foundation

/// Checks OpenClaw gateway health and performs self-repair
actor GatewayChecker {

    static let shared = GatewayChecker()

    private let healthURL = URL(string: "http://localhost:18789/health")!
    private let launchdLabel = "ai.openclaw.gateway"
    private let maxConsecutiveFailures = 2

    /// Grace period: if gateway was healthy within this window, treat brief outage as planned restart
    private let gracePeriod: TimeInterval = 45  // 45 seconds
    /// Config modification recency threshold
    private let configRecentThreshold: TimeInterval = 90  // 90 seconds

    private var consecutiveFailures = 0
    private var restartCount = 0
    private var lastRestartDate: Date?
    private var lastKnownPID: Int32?
    private var lastHealthyDate: Date?
    private var gracePeriodActive = false

    private let configPath = NSHomeDirectory() + "/.openclaw/openclaw.json"
    private let binaryPaths = ["/opt/homebrew/bin/openclaw", "/usr/local/bin/openclaw"]
    
    /// Path for persisting lastKnownPID across Doctor restarts
    private let statePath = NSHomeDirectory() + "/.openclaw/doctor-state/gateway-pid.json"

    private init() {
        // Load persisted PID synchronously at init (nonisolated context)
        if let data = FileManager.default.contents(atPath: statePath),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let pid = json["lastKnownPID"] as? Int32 {
            lastKnownPID = pid
        }
    }
    
    // MARK: - State Persistence
    
    /// Log restored PID (call from actor context after init)
    private func logRestoredPID() {
        if let pid = lastKnownPID {
            DoctorLogger.shared.log("GatewayChecker: restored lastKnownPID=\(pid) from disk")
        }
    }
    
    /// Persist lastKnownPID to disk so it survives Doctor restarts
    private func persistState() {
        guard let pid = lastKnownPID else { return }
        let dir = (statePath as NSString).deletingLastPathComponent
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let json: [String: Any] = ["lastKnownPID": pid, "savedAt": ISO8601DateFormatter().string(from: Date())]
        if let data = try? JSONSerialization.data(withJSONObject: json) {
            try? data.write(to: URL(fileURLWithPath: statePath))
        }
    }

    /// Perform a health check and return updated status
    func check() async -> (GatewayStatus, HealthEvent?) {
        let logger = DoctorLogger.shared
        logger.log("Gateway health check starting")

        var status = GatewayStatus()
        status.lastChecked = Date()
        status.restartCount = restartCount
        status.lastRestartDate = lastRestartDate

        // 1. HTTP health check
        let isHealthy = await httpHealthCheck()

        if isHealthy {
            let newPID = getGatewayPID()
            var restartEvent: HealthEvent?
        
            // Detect PID change = external restart (agent, update, manual)
            if let oldPID = lastKnownPID, let newPID = newPID, oldPID != newPID {
                logger.log("Gateway restarted externally: PID \(oldPID) -> \(newPID)")
                restartCount += 1
                lastRestartDate = Date()
            
                restartEvent = HealthEvent(
                    severity: .info,
                    category: .gateway,
                    title: "Gateway 已重启",
                    detail: "PID \(oldPID) -> \(newPID)，服务已恢复正常"
                )
                // Notify user so they know why there was a brief pause
                Notifier.shared.notify(
                    title: "Gateway 已重启",
                    body: "检测到 Gateway 重启（PID \(oldPID)->\(newPID)），服务已恢复",
                    severity: .info,
                    category: "gateway-restart",
                    forceChannel: true
                )
            }
            
            // Detect recovery from grace period (planned restart completed)
            if gracePeriodActive {
                logger.log("Gateway recovered from planned restart")
                if restartEvent == nil {
                    restartEvent = HealthEvent(
                        severity: .info,
                        category: .gateway,
                        title: "Gateway 重启完成",
                        detail: "计划性重启已完成，服务恢复正常"
                    )
                }
                Notifier.shared.notify(
                    title: "Gateway 重启完成",
                    body: "计划性重启已完成，服务恢复正常",
                    severity: .info,
                    category: "gateway-restart",
                    forceChannel: true
                )
            }
        
            lastKnownPID = newPID
            persistState()  // Save PID to disk for restart detection
            lastHealthyDate = Date()
            consecutiveFailures = 0
            gracePeriodActive = false
            status.state = .healthy
            status.consecutiveFailures = 0
            status.pid = newPID
            status.restartCount = restartCount
            status.lastRestartDate = lastRestartDate
            logger.log("Gateway healthy (PID: \(status.pid ?? 0))")
            return (status, restartEvent)
        }

        // Failed — but check if this is likely a planned restart/update
        if isLikelyPlannedRestart() {
            if !gracePeriodActive {
                gracePeriodActive = true
                logger.log("Gateway down but likely planned restart — entering grace period", level: .info)
            }
            status.state = .degraded
            status.consecutiveFailures = 0
            return (status, HealthEvent(
                severity: .info,
                category: .gateway,
                title: "Gateway 正在重启",
                detail: "检测到计划性重启/更新，等待恢复中"
            ))
        }

        gracePeriodActive = false
        consecutiveFailures += 1
        status.consecutiveFailures = consecutiveFailures
        logger.log("Gateway health check failed (\(consecutiveFailures)/\(maxConsecutiveFailures))", level: .warning)

        // Not enough consecutive failures yet
        if consecutiveFailures < maxConsecutiveFailures {
            status.state = .degraded
            return (status, HealthEvent(
                severity: .warning,
                category: .gateway,
                title: "Gateway 响应异常",
                detail: "连续失败 \(consecutiveFailures) 次"
            ))
        }

        // 2. Enter repair mode
        status.state = .recovering
        logger.log("Entering gateway repair mode", level: .error)

        // Step 1: Try launchctl kickstart
        let kickstartResult = await kickstartGateway()
        if kickstartResult {
            // Wait and recheck
            try? await Task.sleep(nanoseconds: 15_000_000_000) // 15s
            if await httpHealthCheck() {
                consecutiveFailures = 0
                restartCount += 1
                lastRestartDate = Date()
                status.state = .healthy
                status.restartCount = restartCount
                status.lastRestartDate = lastRestartDate
                logger.log("Gateway recovered via launchctl kickstart")

                let event = HealthEvent(
                    severity: .warning,
                    category: .gateway,
                    title: "Gateway 已自动重启恢复",
                    detail: "通过 launchctl kickstart 重启成功"
                )
                Notifier.shared.notify(title: event.title, body: event.detail, severity: .warning, category: "gateway")
                return (status, event)
            }
        }

        // Step 2: Kill zombie process occupying port + direct openclaw restart
        logger.log("Attempting zombie cleanup and direct restart", level: .warning)
        await killZombieOnPort()
        try? await Task.sleep(nanoseconds: 2_000_000_000) // 2s

        let directRestart = await directOpenClawRestart()
        if directRestart {
            try? await Task.sleep(nanoseconds: 12_000_000_000) // 12s for gateway startup
            if await httpHealthCheck() {
                consecutiveFailures = 0
                restartCount += 1
                lastRestartDate = Date()
                status.state = .healthy
                status.restartCount = restartCount
                status.lastRestartDate = lastRestartDate
                logger.log("Gateway recovered via direct openclaw restart")

                let event = HealthEvent(
                    severity: .warning,
                    category: .gateway,
                    title: "Gateway 已通过直接重启恢复",
                    detail: "清理残留进程后执行 openclaw gateway 重启"
                )
                Notifier.shared.notify(title: event.title, body: event.detail, severity: .warning, category: "gateway")
                return (status, event)
            }
        }

        // Step 3: Call opencode for AI diagnosis (last resort)
        logger.log("Attempting opencode diagnosis", level: .warning)
        let diagResult = await diagnoseWithOpenCode()

        let event: HealthEvent
        if let diagText = diagResult {
            // After opencode repair, wait and recheck
            try? await Task.sleep(nanoseconds: 10_000_000_000) // 10s
            if await httpHealthCheck() {
                consecutiveFailures = 0
                restartCount += 1
                lastRestartDate = Date()
                status.state = .healthy
                status.restartCount = restartCount
                event = HealthEvent(
                    severity: .warning,
                    category: .gateway,
                    title: "Gateway 通过 opencode 诊断修复成功",
                    detail: String(diagText.prefix(200))
                )
            } else {
                status.state = .down
                event = HealthEvent(
                    severity: .critical,
                    category: .gateway,
                    title: "Gateway 修复失败",
                    detail: "opencode 诊断: \(String(diagText.prefix(200)))"
                )
            }
        } else {
            status.state = .down
            event = HealthEvent(
                severity: .critical,
                category: .gateway,
                title: "Gateway 宕机且无法自动修复",
                detail: "launchctl kickstart 和 opencode 诊断均失败"
            )
        }

        Notifier.shared.notify(title: event.title, body: event.detail, severity: event.severity, category: "gateway")
        return (status, event)
    }

    // MARK: - Planned Restart Detection

    /// Determine if the current outage is likely a planned restart or update
    private func isLikelyPlannedRestart() -> Bool {
        let now = Date()

        // 1. Was gateway healthy very recently? (within grace period)
        if let lastHealthy = lastHealthyDate,
           now.timeIntervalSince(lastHealthy) < gracePeriod {
            // Check if openclaw.json was recently modified (agent changed config)
            if configRecentlyModified() {
                DoctorLogger.shared.log("Config recently modified — likely config-triggered restart")
                return true
            }
            // Check if openclaw binary was recently updated
            if binaryRecentlyUpdated() {
                DoctorLogger.shared.log("openclaw binary recently updated — likely update restart")
                return true
            }
            // Check if a new process is already starting on the port
            if getGatewayPID() != nil {
                DoctorLogger.shared.log("New process detected on port — restart in progress")
                return true
            }
        }

        return false
    }

    /// Check if openclaw.json was modified within the recent threshold
    private func configRecentlyModified() -> Bool {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: configPath),
              let modDate = attrs[.modificationDate] as? Date else {
            return false
        }
        return Date().timeIntervalSince(modDate) < configRecentThreshold
    }

    /// Check if any openclaw binary was recently updated
    private func binaryRecentlyUpdated() -> Bool {
        for path in binaryPaths {
            if let attrs = try? FileManager.default.attributesOfItem(atPath: path),
               let modDate = attrs[.modificationDate] as? Date,
               Date().timeIntervalSince(modDate) < configRecentThreshold {
                return true
            }
        }
        return false
    }

    // MARK: - Private

    private func httpHealthCheck() async -> Bool {
        do {
            let (data, response) = try await URLSession.shared.data(from: healthURL)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                return false
            }
            if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let ok = json["ok"] as? Bool {
                return ok
            }
            return false
        } catch {
            return false
        }
    }

    private func getGatewayPID() -> Int32? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/lsof")
        process.arguments = ["-ti", ":18789"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            process.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            if let str = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
               let pid = Int32(str.components(separatedBy: "\n").first ?? "") {
                return pid
            }
        } catch {}
        return nil
    }

    private func kickstartGateway() async -> Bool {
        let uid = getuid()
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        process.arguments = ["kickstart", "-k", "gui/\(uid)/\(launchdLabel)"]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus == 0
        } catch {
            DoctorLogger.shared.log("launchctl kickstart failed: \(error)", level: .error)
            return false
        }
    }

    /// Kill any zombie process occupying port 18789
    private func killZombieOnPort() async {
        let logger = DoctorLogger.shared

        // Find all PIDs on port 18789
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/lsof")
        process.arguments = ["-ti", ":18789"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
            process.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            guard let output = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !output.isEmpty else {
                logger.log("No process occupying port 18789")
                return
            }

            // Kill each PID
            let pids = output.components(separatedBy: "\n").compactMap { Int32($0.trimmingCharacters(in: .whitespaces)) }
            for pid in pids {
                logger.log("Killing zombie process PID \(pid) on port 18789", level: .warning)
                kill(pid, SIGTERM)
            }

            // Wait a moment, then force kill if still alive
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            for pid in pids {
                if kill(pid, 0) == 0 { // still alive
                    logger.log("Force killing PID \(pid)", level: .warning)
                    kill(pid, SIGKILL)
                }
            }
        } catch {
            logger.log("lsof failed: \(error)", level: .error)
        }
    }

    /// Try direct `openclaw gateway` restart (faster than opencode AI)
    private func directOpenClawRestart() async -> Bool {
        let logger = DoctorLogger.shared

        // Find openclaw binary
        let possiblePaths = [
            "/opt/homebrew/bin/openclaw",
            "/usr/local/bin/openclaw"
        ]
        guard let openclawPath = possiblePaths.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) else {
            logger.log("openclaw binary not found, skipping direct restart", level: .warning)
            return false
        }

        // Run: openclaw gateway (as background daemon)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: openclawPath)
        process.arguments = ["gateway"]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice

        // Set environment
        var env = ProcessInfo.processInfo.environment
        let home = NSHomeDirectory()
        env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:" + (env["PATH"] ?? "")
        env["HOME"] = home
        process.environment = env

        do {
            try process.run()
            // Don't wait - gateway runs as a long-lived process
            // Just give it time to start
            logger.log("Started openclaw gateway directly (PID \(process.processIdentifier))")
            return true
        } catch {
            logger.log("Direct openclaw gateway restart failed: \(error)", level: .error)
            return false
        }
    }

    private func diagnoseWithOpenCode() async -> String? {
        let prompt = """
        OpenClaw gateway 无法启动。请执行以下步骤诊断并修复：
        1. 读取 ~/.openclaw/logs/gateway.err.log 最后 50 行
        2. 检查端口 18789 是否被其他进程占用 (lsof -i :18789)
        3. 检查 node 是否可用 (/opt/homebrew/opt/node/bin/node --version)
        4. 检查 openclaw 是否安装 (ls /opt/homebrew/lib/node_modules/openclaw/dist/entry.js)
        5. 尝试修复发现的问题
        6. 用 launchctl kickstart -k gui/\(getuid())/ai.openclaw.gateway 重启
        只回复修复结果摘要。
        """

        do {
            let result = try await OpenCodeRunner.shared.runWithRetry(
                taskID: "gateway-repair",
                prompt: prompt,
                timeout: 300,
                workingDirectory: NSHomeDirectory() + "/.openclaw",
                maxRetries: 1
            )
            DoctorLogger.shared.log("opencode diagnosis: \(result.text)")
            return result.text
        } catch {
            DoctorLogger.shared.log("opencode diagnosis failed: \(error)", level: .error)
            return nil
        }
    }
}
