import Foundation

/// Generates periodic health reports
struct ReportGenerator {

    @MainActor
    static func generate(healthStatus: HealthStatus, eventLog: EventLog) async -> String {
        let logger = DoctorLogger.shared
        logger.log("Generating health report")

        let gatewayLine = formatGatewayStatus(healthStatus.gateway)
        let configLine = formatConfigStatus(healthStatus.config)
        let uptime = formatDuration(healthStatus.doctorUptime)
        let restartCount = healthStatus.gateway.restartCount
        let recentEvents = eventLog.recentEvents

        let errorCount = await countRecentErrors()

        let report = """
        📋 OpenClaw 健康报告

        🌐 Gateway: \(gatewayLine)
        📄 配置: \(configLine)
        📊 24h 错误日志: \(errorCount) 条
        🏥 Doctor 运行时间: \(uptime)
        🔄 Gateway 重启次数: \(restartCount)
        ⏰ 报告时间: \(formatDate(Date()))
        """

        // Count recent events by severity
        if !recentEvents.isEmpty {
            let criticals = recentEvents.filter { $0.severity == .critical }.count
            let warnings = recentEvents.filter { $0.severity == .warning }.count
            let eventSummary = "\n📌 最近事件: \(criticals) 严重 / \(warnings) 警告 / \(recentEvents.count) 总计"
            return report + eventSummary
        }

        return report
    }

    // MARK: - Helpers

    private static func formatGatewayStatus(_ gw: GatewayStatus) -> String {
        switch gw.state {
        case .healthy:
            let pid = gw.pid.map { "PID \($0)" } ?? "unknown PID"
            return "✅ 运行中 (\(pid))"
        case .degraded:
            return "⚠️ 不稳定 (连续失败 \(gw.consecutiveFailures) 次)"
        case .recovering:
            return "🔄 恢复中..."
        case .down:
            return "🔴 宕机"
        case .unknown:
            return "❓ 未知"
        }
    }

    private static func formatConfigStatus(_ cfg: ConfigStatus) -> String {
        if cfg.state == .healthy {
            return "✅ 正常 (备份 \(cfg.backupCount) 份)"
        } else if cfg.state == .recovering {
            return "🔄 修复中..."
        } else if !cfg.isValidJSON {
            return "🔴 JSON 损坏"
        } else if !cfg.hasRequiredFields {
            return "⚠️ 缺少关键字段"
        } else {
            return "❓ \(cfg.state.rawValue)"
        }
    }

    private static func countRecentErrors() async -> Int {
        let errLogPath = NSHomeDirectory() + "/.openclaw/logs/gateway.err.log"
        guard let data = FileManager.default.contents(atPath: errLogPath),
              let content = String(data: data, encoding: .utf8) else {
            return 0
        }

        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: Date())!
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyy-MM-dd"
        let todayStr = dateFormatter.string(from: Date())
        let yesterdayStr = dateFormatter.string(from: yesterday)

        // Count lines containing today or yesterday's date
        let lines = content.components(separatedBy: "\n")
        let recentLines = lines.filter { line in
            line.contains(todayStr) || line.contains(yesterdayStr)
        }
        return recentLines.count
    }

    private static func formatDuration(_ seconds: TimeInterval) -> String {
        let hours = Int(seconds) / 3600
        let minutes = (Int(seconds) % 3600) / 60
        if hours > 24 {
            let days = hours / 24
            return "\(days) 天 \(hours % 24) 小时"
        } else if hours > 0 {
            return "\(hours) 小时 \(minutes) 分钟"
        } else {
            return "\(minutes) 分钟"
        }
    }

    private static func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter.string(from: date)
    }
}
