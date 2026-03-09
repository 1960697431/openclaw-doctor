import Foundation

/// Severity level for health events
enum EventSeverity: String, Codable, CaseIterable {
    case info     = "info"
    case warning  = "warning"
    case critical = "critical"

    var emoji: String {
        switch self {
        case .info: return "ℹ️"
        case .warning: return "⚠️"
        case .critical: return "🔴"
        }
    }
}

/// Category of health event
enum EventCategory: String, Codable {
    case gateway   = "gateway"
    case config    = "config"
    case opencode  = "opencode"
    case report    = "report"
    case system    = "system"
}

/// A single health event record
struct HealthEvent: Identifiable, Codable {
    let id: UUID
    let timestamp: Date
    let severity: EventSeverity
    let category: EventCategory
    let title: String
    let detail: String

    init(severity: EventSeverity, category: EventCategory, title: String, detail: String = "") {
        self.id = UUID()
        self.timestamp = Date()
        self.severity = severity
        self.category = category
        self.title = title
        self.detail = detail
    }
}

/// Holds a rolling log of recent events
@MainActor
final class EventLog: ObservableObject {
    @Published var events: [HealthEvent] = []
    private let maxEvents = 100

    func add(_ event: HealthEvent) {
        events.insert(event, at: 0)
        if events.count > maxEvents {
            events = Array(events.prefix(maxEvents))
        }
    }

    var recentEvents: [HealthEvent] {
        Array(events.prefix(10))
    }
}
