import Foundation

/// Overall health status of the OpenClaw system
enum ServiceState: String, Codable, CaseIterable {
    case healthy    = "healthy"
    case degraded   = "degraded"
    case down       = "down"
    case recovering = "recovering"
    case unknown    = "unknown"
}

/// Represents gateway-specific status
struct GatewayStatus: Codable {
    var state: ServiceState = .unknown
    var pid: Int32? = nil
    var uptimeSeconds: TimeInterval? = nil
    var lastChecked: Date = Date()
    var consecutiveFailures: Int = 0
    var restartCount: Int = 0
    var lastRestartDate: Date? = nil
}

/// Represents config file status
struct ConfigStatus: Codable {
    var state: ServiceState = .unknown
    var isValidJSON: Bool = true
    var hasRequiredFields: Bool = true
    var lastChecked: Date = Date()
    var lastModified: Date? = nil
    var backupCount: Int = 0
}

/// Aggregated health status
@MainActor
final class HealthStatus: ObservableObject {
    @Published var gateway = GatewayStatus()
    @Published var config = ConfigStatus()
    @Published var environment = EnvironmentStatus()
    @Published var overallState: ServiceState = .unknown
    @Published var lastReportDate: Date? = nil
    @Published var doctorUptime: TimeInterval = 0

    private let startDate = Date()

    func updateOverall() {
        doctorUptime = Date().timeIntervalSince(startDate)
        if gateway.state == .healthy && config.state == .healthy && environment.overallState == .healthy {
            overallState = .healthy
        } else if gateway.state == .down || config.state == .down || environment.overallState == .down {
            overallState = .down
        } else if gateway.state == .recovering || config.state == .recovering {
            overallState = .recovering
        } else {
            overallState = .degraded
        }
    }
}
