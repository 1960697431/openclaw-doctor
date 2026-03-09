import Foundation

/// Checks openclaw.json integrity and repairs via opencode or .bak rollback
actor ConfigChecker {

    static let shared = ConfigChecker()

    private let configPath: String
    private let openclawDir: String
    private let requiredKeyPaths: [[String]] = [
        ["agents", "defaults", "model"],
    ]

    private init() {
        self.openclawDir = NSHomeDirectory() + "/.openclaw"
        self.configPath = openclawDir + "/openclaw.json"
    }

    /// Perform config check and return status + optional event
    func check() async -> (ConfigStatus, HealthEvent?) {
        let logger = DoctorLogger.shared
        logger.log("Config check starting")

        var status = ConfigStatus()
        status.lastChecked = Date()

        // Count available backups
        status.backupCount = countBackups()

        // Get modification date
        if let attrs = try? FileManager.default.attributesOfItem(atPath: configPath),
           let modDate = attrs[.modificationDate] as? Date {
            status.lastModified = modDate
        }

        // 1. Try to parse JSON
        let (isValid, json) = parseConfigJSON()
        status.isValidJSON = isValid

        if !isValid {
            logger.log("openclaw.json is invalid JSON", level: .error)
            return await repairConfig(status: &status)
        }

        // 2. Validate required fields
        let hasFields = validateRequiredFields(json: json)
        status.hasRequiredFields = hasFields

        if !hasFields {
            logger.log("openclaw.json missing required fields", level: .error)
            return await repairConfig(status: &status)
        }

        // All good
        status.state = .healthy
        logger.log("Config check passed")
        return (status, nil)
    }

    // MARK: - Repair Pipeline

    private func repairConfig(status: inout ConfigStatus) async -> (ConfigStatus, HealthEvent?) {
        let logger = DoctorLogger.shared
        status.state = .recovering

        // Step 1: Try opencode intelligent repair
        logger.log("Attempting opencode config repair", level: .warning)
        let repaired = await repairWithOpenCode()

        if repaired {
            // Re-validate after repair
            let (isValid, json) = parseConfigJSON()
            if isValid && validateRequiredFields(json: json) {
                status.state = .healthy
                status.isValidJSON = true
                status.hasRequiredFields = true
                logger.log("Config repaired by opencode")

                let event = HealthEvent(
                    severity: .warning,
                    category: .config,
                    title: "配置已被 opencode 智能修复",
                    detail: "openclaw.json 语法/结构问题已自动修复"
                )
                Notifier.shared.notify(title: event.title, body: event.detail, severity: .warning, category: "config")
                return (status, event)
            }
        }

        // Step 2: Fallback to .bak rollback
        logger.log("opencode repair failed, attempting .bak rollback", level: .warning)
        if let backupUsed = rollbackFromBackup() {
            // Re-validate
            let (isValid, json) = parseConfigJSON()
            if isValid {
                status.state = .healthy
                status.isValidJSON = true
                status.hasRequiredFields = validateRequiredFields(json: json)
                logger.log("Config rolled back from \(backupUsed)")

                // Restart gateway after rollback
                await restartGateway()

                let event = HealthEvent(
                    severity: .warning,
                    category: .config,
                    title: "配置已从备份回滚",
                    detail: "使用 \(backupUsed) 恢复，gateway 已重启"
                )
                Notifier.shared.notify(title: event.title, body: event.detail, severity: .warning, category: "config")
                return (status, event)
            }
        }

        // All repair methods failed
        status.state = .down
        let event = HealthEvent(
            severity: .critical,
            category: .config,
            title: "配置损坏且无法自动修复",
            detail: "opencode 修复和 .bak 回滚均失败，需要人工介入"
        )
        Notifier.shared.notify(title: event.title, body: event.detail, severity: .critical, category: "config")
        return (status, event)
    }

    // MARK: - JSON Validation

    private func parseConfigJSON() -> (Bool, [String: Any]?) {
        guard let data = FileManager.default.contents(atPath: configPath) else {
            return (false, nil)
        }
        do {
            let obj = try JSONSerialization.jsonObject(with: data, options: [])
            if let dict = obj as? [String: Any] {
                return (true, dict)
            }
            return (false, nil)
        } catch {
            return (false, nil)
        }
    }

    private func validateRequiredFields(json: [String: Any]?) -> Bool {
        guard let json = json else { return false }

        for keyPath in requiredKeyPaths {
            var current: Any = json
            for key in keyPath {
                guard let dict = current as? [String: Any], let next = dict[key] else {
                    return false
                }
                current = next
            }
        }
        return true
    }

    // MARK: - OpenCode Repair

    private func repairWithOpenCode() async -> Bool {
        let prompt = """
        ~/.openclaw/openclaw.json 文件损坏。请执行以下步骤：
        1. 读取 ~/.openclaw/openclaw.json 当前内容
        2. 读取 ~/.openclaw/openclaw.json.bak 作为参考
        3. 找出 JSON 语法错误或缺失的关键字段（providers, agents.defaults.model）
        4. 修复 openclaw.json，保留所有现有配置
        5. 确保修复后的文件是有效 JSON
        只修改 openclaw.json，不要动其他文件。回复修复摘要。
        """

        do {
            let _ = try await OpenCodeRunner.shared.runWithRetry(
                taskID: "config-repair",
                prompt: prompt,
                timeout: 180,
                workingDirectory: openclawDir,
                maxRetries: 1
            )
            return true
        } catch {
            DoctorLogger.shared.log("opencode config repair failed: \(error)", level: .error)
            return false
        }
    }

    // MARK: - Backup Rollback

    private func countBackups() -> Int {
        var count = 0
        let fm = FileManager.default
        if fm.fileExists(atPath: configPath + ".bak") { count += 1 }
        for i in 1...10 {
            if fm.fileExists(atPath: configPath + ".bak.\(i)") { count += 1 }
            else { break }
        }
        return count
    }

    private func rollbackFromBackup() -> String? {
        let fm = FileManager.default
        let candidates = ["openclaw.json.bak"] + (1...4).map { "openclaw.json.bak.\($0)" }

        for candidate in candidates {
            let backupPath = openclawDir + "/" + candidate
            guard fm.fileExists(atPath: backupPath),
                  let data = fm.contents(atPath: backupPath),
                  let _ = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                continue
            }

            // Found a valid backup
            let brokenPath = configPath + ".bak.broken"
            do {
                // Save current broken file
                if fm.fileExists(atPath: brokenPath) {
                    try fm.removeItem(atPath: brokenPath)
                }
                try fm.moveItem(atPath: configPath, toPath: brokenPath)
                // Copy backup to main config
                try fm.copyItem(atPath: backupPath, toPath: configPath)
                DoctorLogger.shared.log("Rolled back config from \(candidate)")
                return candidate
            } catch {
                DoctorLogger.shared.log("Rollback failed: \(error)", level: .error)
                continue
            }
        }
        return nil
    }

    private func restartGateway() async {
        let uid = getuid()
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        process.arguments = ["kickstart", "-k", "gui/\(uid)/ai.openclaw.gateway"]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            DoctorLogger.shared.log("Gateway restart after config rollback failed: \(error)", level: .error)
        }
    }
}
