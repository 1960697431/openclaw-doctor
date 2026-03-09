import Foundation
import UserNotifications

/// Handles macOS system notifications and multi-channel message delivery
final class Notifier {

    static let shared = Notifier()

    /// Rate-limiting: min interval between same-category messages
    private let cooldown: TimeInterval = 300  // 5 minutes
    private var lastSendTime: [String: Date] = [:]
    /// Rate-limiting: max channel messages per hour
    private let maxPerHour = 6
    private var recentSendTimes: [Date] = []

    private init() {}

    /// Request notification permission (call once at app launch)
    func requestPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, error in
            if let error = error {
                DoctorLogger.shared.log("Notification permission error: \(error.localizedDescription)", level: .warning)
            }
        }
    }

    /// Send a macOS system notification
    func sendSystemNotification(title: String, body: String, severity: EventSeverity = .info) {
        let content = UNMutableNotificationContent()
        content.title = "OpenClaw Doctor"
        content.subtitle = title
        content.body = body

        switch severity {
        case .critical: content.sound = .defaultCritical
        case .warning:  content.sound = .default
        case .info:     content.sound = nil
        }

        let request = UNNotificationRequest(
            identifier: UUID().uuidString,
            content: content,
            trigger: nil
        )

        UNUserNotificationCenter.current().add(request) { error in
            if let error = error {
                DoctorLogger.shared.log("Notification error: \(error.localizedDescription)", level: .warning)
            }
        }
    }

    /// Smart notify: system notification + channel delivery (with rate limiting).
    ///
    /// - `forceChannel`: send even for `.info` severity (e.g. restart notifications)
    func notify(title: String, body: String, severity: EventSeverity,
                category: String = "general", forceChannel: Bool = false) {

        // Always send system notification
        sendSystemNotification(title: title, body: body, severity: severity)

        // Channel delivery only for warning/critical, or when forced
        let shouldSend = severity == .warning || severity == .critical || forceChannel
        guard shouldSend else { return }

        // Rate limit: per-category cooldown
        if let last = lastSendTime[category],
           Date().timeIntervalSince(last) < cooldown {
            DoctorLogger.shared.log("Channel throttled for '\(category)' (cooldown)")
            return
        }

        // Rate limit: hourly cap
        let oneHourAgo = Date().addingTimeInterval(-3600)
        recentSendTimes.removeAll { $0 < oneHourAgo }
        if recentSendTimes.count >= maxPerHour {
            DoctorLogger.shared.log("Channel throttled: hourly cap (\(maxPerHour)) reached")
            return
        }

        let prefix: String
        switch severity {
        case .critical: prefix = "\u{1F6A8}"  // 🚨
        case .warning:  prefix = "\u{26A0}\u{FE0F}"  // ⚠️
        case .info:     prefix = "\u{2139}\u{FE0F}"   // ℹ️
        }

        let fullMessage = "\(prefix) OpenClaw Doctor: \(title)\n\(body)"

        // Read user's preferred alert channels
        let alertChannels = ChannelPreferences.alertChannelIds

        // Fire-and-forget async send
        Task {
            let _ = await ChannelManager.shared.sendToChannels(
                message: fullMessage,
                channelIds: alertChannels
            )
        }

        lastSendTime[category] = Date()
        recentSendTimes.append(Date())
    }

    /// Send a report through the user's preferred report channels
    func sendReport(_ report: String) {
        let reportChannels = ChannelPreferences.reportChannelIds
        guard !reportChannels.isEmpty else {
            DoctorLogger.shared.log("No report channels configured")
            return
        }
        Task {
            let _ = await ChannelManager.shared.sendToChannels(
                message: report,
                channelIds: reportChannels
            )
        }
    }
}

// MARK: - Channel Preferences (UserDefaults-backed)

/// Stores user's channel preferences in UserDefaults
enum ChannelPreferences {

    private static let defaults = UserDefaults.standard

    /// Channel IDs enabled for alert notifications (warning/critical)
    static var alertChannelIds: [String] {
        get {
            if let stored = defaults.stringArray(forKey: "doctor.alertChannels") {
                return stored
            }
            // Default: first available channel that canSend
            return ["bluebubbles"]
        }
        set { defaults.set(newValue, forKey: "doctor.alertChannels") }
    }

    /// Channel IDs enabled for daily health reports
    static var reportChannelIds: [String] {
        get {
            if let stored = defaults.stringArray(forKey: "doctor.reportChannels") {
                return stored
            }
            return ["bluebubbles"]
        }
        set { defaults.set(newValue, forKey: "doctor.reportChannels") }
    }

    /// Check if a channel is enabled for alerts
    static func isAlertEnabled(_ channelId: String) -> Bool {
        alertChannelIds.contains(channelId)
    }

    /// Check if a channel is enabled for reports
    static func isReportEnabled(_ channelId: String) -> Bool {
        reportChannelIds.contains(channelId)
    }

    /// Toggle a channel for alerts
    static func toggleAlert(_ channelId: String, enabled: Bool) {
        var ids = alertChannelIds
        if enabled {
            if !ids.contains(channelId) { ids.append(channelId) }
        } else {
            ids.removeAll { $0 == channelId }
        }
        alertChannelIds = ids
    }

    /// Toggle a channel for reports
    static func toggleReport(_ channelId: String, enabled: Bool) {
        var ids = reportChannelIds
        if enabled {
            if !ids.contains(channelId) { ids.append(channelId) }
        } else {
            ids.removeAll { $0 == channelId }
        }
        reportChannelIds = ids
    }
}
