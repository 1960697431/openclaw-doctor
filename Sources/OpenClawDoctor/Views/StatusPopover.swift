import SwiftUI

/// Main status popover shown from menu bar
struct StatusPopover: View {
    @ObservedObject var monitor: HealthMonitor
    @Environment(\.openWindow) private var openWindow
    @State private var isCheckingNow = false
    @State private var isSendingReport = false

    var body: some View {
        VStack(spacing: 0) {
            headerSection

            serviceSection
                .padding(.horizontal, 14)
                .padding(.top, 10)

            eventsSection
                .padding(.horizontal, 14)
                .padding(.top, 12)

            actionSection
                .padding(.horizontal, 14)
                .padding(.top, 10)
                .padding(.bottom, 14)
        }
        .frame(width: 340)
        .background(DS.surface)
    }

    // MARK: - Header
    private var headerSection: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(overallColor.opacity(0.12))
                    .frame(width: 32, height: 32)
                Image(systemName: overallIcon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(overallColor)
            }

            VStack(alignment: .leading, spacing: 1) {
                Text("OpenClaw Doctor")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(DS.textPrimary)
                Text(uptimeText)
                    .font(.system(size: 10, weight: .regular, design: .monospaced))
                    .foregroundStyle(DS.textMuted)
            }

            Spacer()

            Text(overallLabel)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(overallColor)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(
                    Capsule().fill(overallColor.opacity(0.10))
                )
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(DS.surfaceHigh)
    }

    // MARK: - Service Cards
    private var serviceSection: some View {
        VStack(spacing: 6) {
            PremiumServiceCard(
                icon: "network",
                label: "Gateway",
                state: monitor.healthStatus.gateway.state,
                detail: gatewayDetail
            )
            PremiumServiceCard(
                icon: "doc.badge.gearshape",
                label: "配置文件",
                state: monitor.healthStatus.config.state,
                detail: configDetail
            )
        }
    }

    // MARK: - Events
    private var eventsSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("最近事件")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(DS.textMuted)
                    .kerning(0.5)
                Spacer()
                if !monitor.eventLog.recentEvents.isEmpty {
                    Button {
                        showMainWindow(tab: "events")
                    } label: {
                        Text("查看全部")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(DS.healthy.opacity(0.8))
                    }
                    .buttonStyle(.plain)
                }
            }

            if monitor.eventLog.recentEvents.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.seal")
                        .font(.system(size: 11))
                        .foregroundStyle(DS.textMuted)
                    Text("系统运行正常，暂无事件")
                        .font(.system(size: 11))
                        .foregroundStyle(DS.textMuted)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(DS.surfaceHigh))
            } else {
                VStack(spacing: 0) {
                    ForEach(monitor.eventLog.recentEvents.prefix(3)) { event in
                        PremiumEventRow(event: event)
                    }
                }
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(DS.surfaceHigh))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
        }
    }

    // MARK: - Actions
    private var actionSection: some View {
        HStack(spacing: 6) {
            PremiumButton(
                label: isCheckingNow ? "检查中…" : "立即检查",
                icon: "stethoscope",
                isLoading: isCheckingNow
            ) {
                guard !isCheckingNow else { return }
                isCheckingNow = true
                Task {
                    await monitor.checkNow()
                    try? await Task.sleep(nanoseconds: 600_000_000)
                    isCheckingNow = false
                }
            }

            PremiumButton(
                label: isSendingReport ? "发送中…" : "发送报告",
                icon: "paperplane",
                isLoading: isSendingReport
            ) {
                guard !isSendingReport else { return }
                isSendingReport = true
                Task {
                    await monitor.sendReportNow()
                    try? await Task.sleep(nanoseconds: 600_000_000)
                    isSendingReport = false
                }
            }

            Spacer()

            // Open main window
            Button {
                showMainWindow(tab: nil)
            } label: {
                Image(systemName: "macwindow")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(DS.textMuted)
                    .frame(width: 26, height: 26)
                    .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(DS.surfaceHigh))
            }
            .buttonStyle(.plain)

            Button {
                showMainWindow(tab: "settings")
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(DS.textMuted)
                    .frame(width: 26, height: 26)
                    .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(DS.surfaceHigh))
            }
            .buttonStyle(.plain)

            Button {
                NSApplication.shared.terminate(nil)
            } label: {
                Image(systemName: "power")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(DS.down.opacity(0.6))
                    .frame(width: 26, height: 26)
                    .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(DS.down.opacity(0.06)))
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Show Main Window Helper
    private func showMainWindow(tab: String?) {
        // Post notification to switch tab if needed
        if let tab = tab {
            NotificationCenter.default.post(name: .switchToTab, object: tab)
        }
        openWindow(id: "main")
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    // MARK: - Computed
    private var overallIcon: String {
        switch monitor.healthStatus.overallState {
        case .healthy:   return "checkmark.circle.fill"
        case .degraded:  return "exclamationmark.triangle.fill"
        case .recovering: return "arrow.triangle.2.circlepath"
        case .down:      return "xmark.circle.fill"
        case .unknown:   return "questionmark.circle"
        }
    }

    private var overallColor: Color { DS.stateColor(monitor.healthStatus.overallState) }

    private var overallLabel: String {
        switch monitor.healthStatus.overallState {
        case .healthy:   return "正常运行"
        case .degraded:  return "不稳定"
        case .recovering: return "恢复中"
        case .down:      return "服务异常"
        case .unknown:   return "检测中"
        }
    }

    private var uptimeText: String {
        let s = Int(monitor.healthStatus.doctorUptime)
        if s < 60 { return "运行 \(s)s" }
        if s < 3600 { return "运行 \(s/60)m \(s%60)s" }
        return "运行 \(s/3600)h \((s%3600)/60)m"
    }

    private var gatewayDetail: String {
        let gw = monitor.healthStatus.gateway
        if let pid = gw.pid { return "PID \(pid)" }
        if gw.consecutiveFailures > 0 { return "失败 \(gw.consecutiveFailures) 次" }
        return "运行中"
    }

    private var configDetail: String {
        let cfg = monitor.healthStatus.config
        if !cfg.isValidJSON { return "JSON 损坏" }
        if !cfg.hasRequiredFields { return "字段缺失" }
        return "备份 \(cfg.backupCount) 份"
    }
}

// MARK: - Notification Name for tab switching
extension Notification.Name {
    static let switchToTab = Notification.Name("switchToTab")
}

// MARK: - Premium Service Card

struct PremiumServiceCard: View {
    let icon: String
    let label: String
    let state: ServiceState
    let detail: String

    private var color: Color { DS.stateColor(state) }

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(color.opacity(0.08))
                    .frame(width: 30, height: 30)
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(color)
            }

            VStack(alignment: .leading, spacing: 1) {
                Text(label)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(DS.textPrimary)
                Text(stateLabel)
                    .font(.system(size: 10))
                    .foregroundStyle(color.opacity(0.8))
            }

            Spacer()

            if !detail.isEmpty {
                Text(detail)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(DS.textMuted)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.white.opacity(0.04)))
            }

            Circle()
                .fill(color)
                .frame(width: 6, height: 6)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(DS.surfaceHigh)
        )
    }

    private var stateLabel: String {
        switch state {
        case .healthy:   return "运行正常"
        case .degraded:  return "性能下降"
        case .recovering: return "正在恢复"
        case .down:      return "服务停止"
        case .unknown:   return "检测中"
        }
    }
}

// MARK: - Premium Event Row

struct PremiumEventRow: View {
    let event: HealthEvent

    private var severityColor: Color {
        switch event.severity {
        case .info:     return DS.unknown
        case .warning:  return DS.degraded
        case .critical: return DS.down
        }
    }

    private var severityIcon: String {
        switch event.severity {
        case .info:     return "info.circle"
        case .warning:  return "exclamationmark.triangle"
        case .critical: return "xmark.octagon"
        }
    }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: severityIcon)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(severityColor)
                .frame(width: 16)

            VStack(alignment: .leading, spacing: 1) {
                Text(event.title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(DS.textPrimary)
                    .lineLimit(1)
                Text(timeAgo(event.timestamp))
                    .font(.system(size: 9, weight: .regular))
                    .foregroundStyle(DS.textMuted)
            }

            Spacer()

            Text(event.category.rawValue)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(DS.textMuted)
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(Capsule().fill(DS.border))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
    }

    private func timeAgo(_ date: Date) -> String {
        let s = Int(Date().timeIntervalSince(date))
        if s < 60 { return "刚刚" }
        if s < 3600 { return "\(s / 60) 分钟前" }
        if s < 86400 { return "\(s / 3600) 小时前" }
        return "\(s / 86400) 天前"
    }
}

// MARK: - Premium Button

struct PremiumButton: View {
    let label: String
    let icon: String
    var isLoading: Bool = false
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if isLoading {
                    ProgressView()
                        .scaleEffect(0.6)
                        .progressViewStyle(CircularProgressViewStyle(tint: DS.textMuted))
                        .frame(width: 12, height: 12)
                } else {
                    Image(systemName: icon)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(isHovered ? DS.textPrimary : DS.textMuted)
                }
                Text(label)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(isHovered ? DS.textPrimary : DS.textMuted)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(isHovered ? Color.white.opacity(0.08) : DS.surfaceHigh)
            )
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .animation(.easeOut(duration: 0.15), value: isHovered)
    }
}

// MARK: - Kept for compatibility (StatusRow → PremiumServiceCard above)
struct StatusRow: View {
    let icon: String
    let label: String
    let state: ServiceState
    let detail: String
    var body: some View {
        PremiumServiceCard(icon: icon, label: label, state: state, detail: detail)
    }
}

struct EventRow: View {
    let event: HealthEvent
    var body: some View { PremiumEventRow(event: event) }
}
