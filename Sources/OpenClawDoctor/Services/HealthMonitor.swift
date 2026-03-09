import Foundation

/// Main monitoring scheduler — runs periodic health checks
@MainActor
final class HealthMonitor: ObservableObject {

    let healthStatus = HealthStatus()
    let eventLog = EventLog()

    @Published var isRunning = false

    /// Check intervals
    var gatewayCheckInterval: TimeInterval = 15         // 15 seconds
    var configCheckInterval: TimeInterval = 300         // 5 minutes
    var reportInterval: TimeInterval = 86400            // 24 hours

    /// Accelerated check interval during gateway failure (5s)
    private let failureAccelInterval: TimeInterval = 5

    private var gatewayTask: Task<Void, Never>?
    private var configTask: Task<Void, Never>?
    private var reportTask: Task<Void, Never>?
    private var envTask: Task<Void, Never>?

    init() {
        // Auto-start monitoring on creation
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            self?.start()
        }
    }

    func start() {
        guard !isRunning else { return }
        isRunning = true
        DoctorLogger.shared.log("HealthMonitor started")

        // Request notification permission
        Notifier.shared.requestPermission()

        // Launch check loops
        gatewayTask = Task { await gatewayLoop() }
        configTask = Task { await configLoop() }
        reportTask = Task { await reportLoop() }
        envTask = Task { await envLoop() }

        // Log startup event
        eventLog.add(HealthEvent(
            severity: .info,
            category: .system,
            title: "Doctor 已启动",
            detail: "开始监控 OpenClaw 系统"
        ))
    }

    func stop() {
        gatewayTask?.cancel()
        configTask?.cancel()
        reportTask?.cancel()
        envTask?.cancel()
        isRunning = false
        DoctorLogger.shared.log("HealthMonitor stopped")
    }

    /// Trigger an immediate full check
    func checkNow() async {
        DoctorLogger.shared.log("Manual check triggered")
        await runGatewayCheck()
        await runConfigCheck()
        await runEnvCheck()
    }

    /// Send a health report now
    func sendReportNow() async {
        let report = await ReportGenerator.generate(
            healthStatus: healthStatus,
            eventLog: eventLog
        )
        Notifier.shared.sendReport(report)
        Notifier.shared.sendSystemNotification(
            title: "健康报告已发送",
            body: "已通过选定通道发送"
        )
        healthStatus.lastReportDate = Date()
        eventLog.add(HealthEvent(
            severity: .info,
            category: .report,
            title: "健康报告已发送"
        ))
    }

    // MARK: - Check Loops

    private func gatewayLoop() async {
        while !Task.isCancelled {
            await runGatewayCheck()
            // Use accelerated interval during failure/recovery
            let currentState = healthStatus.gateway.state
            let interval: TimeInterval
            if currentState == .down || currentState == .recovering || currentState == .degraded {
                interval = failureAccelInterval
            } else {
                interval = gatewayCheckInterval
            }
            try? await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
        }
    }

    private func configLoop() async {
        while !Task.isCancelled {
            await runConfigCheck()
            try? await Task.sleep(nanoseconds: UInt64(configCheckInterval * 1_000_000_000))
        }
    }

    private func reportLoop() async {
        // Wait 1 minute before first report check
        try? await Task.sleep(nanoseconds: 60_000_000_000)

        while !Task.isCancelled {
            // Check if 24h since last report
            let shouldReport: Bool
            if let lastReport = healthStatus.lastReportDate {
                shouldReport = Date().timeIntervalSince(lastReport) >= reportInterval
            } else {
                shouldReport = true  // No report sent yet
            }

            if shouldReport {
                await sendReportNow()
            }

            // Check every hour if it's time for next report
            try? await Task.sleep(nanoseconds: 3600_000_000_000)
        }
    }

    // MARK: - Individual Checks

    private func runGatewayCheck() async {
        let (status, event) = await GatewayChecker.shared.check()
        healthStatus.gateway = status
        if let event = event {
            eventLog.add(event)
        }
        healthStatus.updateOverall()
    }

    private func runConfigCheck() async {
        let (status, event) = await ConfigChecker.shared.check()
        healthStatus.config = status
        if let event = event {
            eventLog.add(event)
        }
        healthStatus.updateOverall()
    }

    private func runEnvCheck() async {
        let (status, event) = await EnvironmentChecker.shared.check()
        healthStatus.environment = status
        if let event = event {
            eventLog.add(event)
        }
        healthStatus.updateOverall()
    }

    private func envLoop() async {
        // Check environment on startup
        await runEnvCheck()
        // Then every 10 minutes
        while !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 600_000_000_000)
            await runEnvCheck()
        }
    }
}
