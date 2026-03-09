import SwiftUI
import UserNotifications

/// Settings view for adjusting check intervals and notifications
struct SettingsView: View {
    @ObservedObject var monitor: HealthMonitor
    @AppStorage("gatewayInterval") private var gatewayInterval: Double = 15
    @AppStorage("configInterval") private var configInterval: Double = 300
    @AppStorage("reportInterval") private var reportInterval: Double = 86400
    @AppStorage("iMessageEnabled") private var iMessageEnabled: Bool = true
    @State private var saved = false
    @State private var autoStartEnabled: Bool = LaunchAgentManager.shared.isEnabled
    @State private var notificationStatus: UNAuthorizationStatus = .notDetermined
    @State private var detectedChannels: [DetectedChannel] = []

    var body: some View {
        ZStack {
            DS.surface.ignoresSafeArea()

            VStack(spacing: 0) {
                // ── Header
                HStack(spacing: 10) {
                    Image(systemName: "gearshape.2")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(DS.textMuted)
                    Text("偏好设置")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(DS.textPrimary)
                    Spacer()
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 14)
                .background(
                    DS.surfaceHigh
                        .overlay(alignment: .bottom) {
                            Rectangle().fill(DS.border).frame(height: 0.5)
                        }
                )

                ScrollView {
                    VStack(spacing: 16) {
                        // ── Check Intervals
                        SettingsSection(title: "检查间隔", icon: "timer") {
                            VStack(spacing: 12) {
                                PremiumIntervalPicker(
                                    label: "Gateway 检查",
                                    icon: "network",
                                    value: $gatewayInterval,
                                    options: [15: "15 秒", 30: "30 秒", 60: "1 分钟", 120: "2 分钟"]
                                )
                                PremiumDivider()
                                PremiumIntervalPicker(
                                    label: "配置检查",
                                    icon: "doc.badge.gearshape",
                                    value: $configInterval,
                                    options: [60: "1 分钟", 300: "5 分钟", 600: "10 分钟", 1800: "30 分钟"]
                                )
                                PremiumDivider()
                                PremiumIntervalPicker(
                                    label: "健康报告",
                                    icon: "chart.bar",
                                    value: $reportInterval,
                                    options: [3600: "1 小时", 21600: "6 小时", 43200: "12 小时", 86400: "24 小时"]
                                )
                            }
                        }

                        // ── System
                        SettingsSection(title: "系统", icon: "laptopcomputer") {
                            VStack(spacing: 12) {
                                // Auto start
                                HStack(spacing: 12) {
                                    Image(systemName: "power")
                                        .font(.system(size: 13, weight: .medium))
                                        .foregroundStyle(autoStartEnabled ? DS.healthy : DS.textMuted)
                                        .frame(width: 20)

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("开机自启动")
                                            .font(.system(size: 12, weight: .medium))
                                            .foregroundStyle(DS.textPrimary)
                                        Text("登录时自动启动 Doctor 并开始监控")
                                            .font(.system(size: 10))
                                            .foregroundStyle(DS.textMuted)
                                    }

                                    Spacer()

                                    PremiumToggle(isOn: Binding(
                                        get: { autoStartEnabled },
                                        set: { newValue in
                                            if newValue {
                                                autoStartEnabled = LaunchAgentManager.shared.enable()
                                            } else {
                                                autoStartEnabled = !LaunchAgentManager.shared.disable()
                                            }
                                        }
                                    ))
                                }

                                PremiumDivider()

                                // Notification permission
                                HStack(spacing: 12) {
                                    Image(systemName: notificationIcon)
                                        .font(.system(size: 13, weight: .medium))
                                        .foregroundStyle(notificationColor)
                                        .frame(width: 20)

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("系统通知")
                                            .font(.system(size: 12, weight: .medium))
                                            .foregroundStyle(DS.textPrimary)
                                        Text(notificationStatusText)
                                            .font(.system(size: 10))
                                            .foregroundStyle(DS.textMuted)
                                    }

                                    Spacer()

                                    if notificationStatus == .denied {
                                        Button {
                                            openNotificationSettings()
                                        } label: {
                                            Text("打开设置")
                                                .font(.system(size: 11, weight: .medium))
                                                .foregroundStyle(DS.healthy)
                                                .padding(.horizontal, 10)
                                                .padding(.vertical, 5)
                                                .background(
                                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                        .fill(DS.healthy.opacity(0.12))
                                                        .overlay(
                                                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                                .strokeBorder(DS.healthy.opacity(0.3), lineWidth: 0.5)
                                                        )
                                                )
                                        }
                                        .buttonStyle(.plain)
                                    } else if notificationStatus == .notDetermined {
                                        Button {
                                            Notifier.shared.requestPermission()
                                            checkNotificationPermission()
                                        } label: {
                                            Text("授权")
                                                .font(.system(size: 11, weight: .medium))
                                                .foregroundStyle(DS.healthy)
                                                .padding(.horizontal, 10)
                                                .padding(.vertical, 5)
                                                .background(
                                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                        .fill(DS.healthy.opacity(0.12))
                                                        .overlay(
                                                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                                .strokeBorder(DS.healthy.opacity(0.3), lineWidth: 0.5)
                                                        )
                                                )
                                        }
                                        .buttonStyle(.plain)
                                    } else {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(.system(size: 14))
                                            .foregroundStyle(DS.healthy)
                                    }
                                }
                            }
                        }

                        // ── Notifications: Channel Selection
                        SettingsSection(title: "通知通道", icon: "bell") {
                            if detectedChannels.isEmpty {
                                HStack(spacing: 8) {
                                    ProgressView()
                                        .controlSize(.small)
                                    Text("检测通道中...")
                                        .font(.system(size: 12))
                                        .foregroundStyle(DS.textMuted)
                                }
                            } else {
                                VStack(spacing: 0) {
                                    ForEach(Array(detectedChannels.enumerated()), id: \.element.id) { index, channel in
                                        if index > 0 { PremiumDivider() }
                                        ChannelRow(channel: channel)
                                    }
                                }
                            }
                        }
                    }
                    .padding(14)
                }

                // ── Apply button
                HStack {
                    Spacer()
                    Button {
                        monitor.gatewayCheckInterval = gatewayInterval
                        monitor.configCheckInterval = configInterval
                        monitor.reportInterval = reportInterval
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { saved = true }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
                            withAnimation { saved = false }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: saved ? "checkmark" : "square.and.arrow.down")
                                .font(.system(size: 11, weight: .semibold))
                            Text(saved ? "已保存" : "应用设置")
                                .font(.system(size: 12, weight: .semibold))
                        }
                        .foregroundStyle(saved ? DS.healthy : DS.textPrimary)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(saved ? DS.healthy.opacity(0.12) : DS.surfaceHigh)
                        )
                    }
                    .buttonStyle(.plain)
                    .animation(.easeInOut(duration: 0.2), value: saved)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(
                    DS.surfaceHigh
                        .overlay(alignment: .top) {
                            Rectangle().fill(DS.border).frame(height: 0.5)
                        }
                )
            }
        }
        .frame(minWidth: 360)
        .preferredColorScheme(.dark)
        .onAppear {
            checkNotificationPermission()
            loadChannels()
        }
    }

    private func loadChannels() {
        Task {
            let chs = await ChannelManager.shared.detectChannels()
            await MainActor.run { detectedChannels = chs }
        }
    }

    // MARK: - Notification Helpers

    private func checkNotificationPermission() {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            DispatchQueue.main.async {
                notificationStatus = settings.authorizationStatus
            }
        }
    }

    private func openNotificationSettings() {
        // Open System Settings > Notifications for this app
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.notifications") {
            NSWorkspace.shared.open(url)
        }
    }

    private var notificationIcon: String {
        switch notificationStatus {
        case .authorized, .provisional: return "bell.badge.fill"
        case .denied: return "bell.slash"
        default: return "bell"
        }
    }

    private var notificationColor: Color {
        switch notificationStatus {
        case .authorized, .provisional: return DS.healthy
        case .denied: return DS.down
        default: return DS.textMuted
        }
    }

    private var notificationStatusText: String {
        switch notificationStatus {
        case .authorized, .provisional: return "已授权 - 可接收系统通知"
        case .denied: return "已拒绝 - 请在系统设置中开启"
        default: return "未设置 - 点击授权开启通知"
        }
    }
}

// MARK: - Settings Section

struct SettingsSection<Content: View>: View {
    let title: String
    let icon: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(DS.textMuted)
                Text(title)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(DS.textMuted)
                    .kerning(0.5)
            }
            .padding(.horizontal, 4)

            VStack(spacing: 0) {
                content()
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(DS.surfaceHigh)
            )
        }
    }
}

// MARK: - Premium Interval Picker

struct PremiumIntervalPicker: View {
    let label: String
    let icon: String
    @Binding var value: Double
    let options: [Double: String]

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(DS.textMuted)
                .frame(width: 16)

            Text(label)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(DS.textPrimary)

            Spacer()

            Picker("", selection: $value) {
                ForEach(options.keys.sorted(), id: \.self) { key in
                    Text(options[key] ?? "").tag(key)
                }
            }
            .pickerStyle(.menu)
            .font(.system(size: 11))
            .frame(width: 100)
            .tint(DS.textMuted)
        }
    }
}

// MARK: - Premium Toggle

struct PremiumToggle: View {
    @Binding var isOn: Bool

    var body: some View {
        Button {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { isOn.toggle() }
        } label: {
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule()
                    .fill(isOn ? DS.healthy.opacity(0.25) : DS.border)
                    .frame(width: 38, height: 22)
                    .overlay(Capsule().strokeBorder(isOn ? DS.healthy.opacity(0.5) : DS.border, lineWidth: 0.5))

                Circle()
                    .fill(isOn ? DS.healthy : DS.textMuted)
                    .frame(width: 16, height: 16)
                    .padding(.horizontal, 3)
                    .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
            }
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Channel Row

struct ChannelRow: View {
    let channel: DetectedChannel
    @State private var alertOn: Bool
    @State private var reportOn: Bool

    init(channel: DetectedChannel) {
        self.channel = channel
        _alertOn = State(initialValue: ChannelPreferences.isAlertEnabled(channel.id))
        _reportOn = State(initialValue: ChannelPreferences.isReportEnabled(channel.id))
    }

    private var channelIcon: String {
        switch channel.type {
        case .bluebubbles:    return "message.fill"
        case .feishu:         return "paperplane.fill"
        case .imessageNative: return "bubble.left.fill"
        }
    }

    private var channelColor: Color {
        if !channel.canSend { return DS.textMuted }
        if alertOn || reportOn { return DS.healthy }
        return DS.textMuted
    }

    var body: some View {
        VStack(spacing: 8) {
            // Channel header
            HStack(spacing: 10) {
                Image(systemName: channelIcon)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(channelColor)
                    .frame(width: 18)

                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 6) {
                        Text(channel.label)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(DS.textPrimary)

                        if !channel.canSend {
                            Text("不可用")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(DS.down)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(
                                    Capsule().fill(DS.down.opacity(0.15))
                                )
                        }
                    }
                    if !channel.detail.isEmpty {
                        Text(channel.detail)
                            .font(.system(size: 10))
                            .foregroundStyle(DS.textMuted)
                    }
                }

                Spacer()
            }

            // Toggles row
            if channel.canSend {
                HStack(spacing: 16) {
                    Spacer().frame(width: 18) // align with icon

                    // Alert toggle
                    Button {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                            alertOn.toggle()
                            ChannelPreferences.toggleAlert(channel.id, enabled: alertOn)
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: alertOn ? "bell.fill" : "bell")
                                .font(.system(size: 10))
                            Text("告警")
                                .font(.system(size: 10, weight: .medium))
                        }
                        .foregroundStyle(alertOn ? DS.healthy : DS.textMuted)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            Capsule().fill(alertOn ? DS.healthy.opacity(0.12) : DS.surface)
                        )
                    }
                    .buttonStyle(.plain)

                    // Report toggle
                    Button {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                            reportOn.toggle()
                            ChannelPreferences.toggleReport(channel.id, enabled: reportOn)
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: reportOn ? "chart.bar.fill" : "chart.bar")
                                .font(.system(size: 10))
                            Text("报告")
                                .font(.system(size: 10, weight: .medium))
                        }
                        .foregroundStyle(reportOn ? DS.healthy : DS.textMuted)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            Capsule().fill(reportOn ? DS.healthy.opacity(0.12) : DS.surface)
                        )
                    }
                    .buttonStyle(.plain)

                    Spacer()
                }
            }
        }
        .padding(.vertical, 6)
    }
}

// MARK: - Divider helper

struct PremiumDivider: View {
    var body: some View {
        Rectangle()
            .fill(DS.border)
            .frame(height: 0.5)
    }
}

// MARK: - Compat alias

struct IntervalPicker: View {
    let label: String
    @Binding var value: Double
    let options: [Double: String]
    var body: some View {
        PremiumIntervalPicker(label: label, icon: "timer", value: $value, options: options)
    }
}
