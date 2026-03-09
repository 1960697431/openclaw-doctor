import SwiftUI

/// Main application window with sidebar navigation
struct MainWindowView: View {
    @ObservedObject var monitor: HealthMonitor
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = false
    @State private var selectedTab: SidebarTab = .dashboard

    enum SidebarTab: String, CaseIterable, Identifiable {
        case dashboard = "仪表盘"
        case opencode = "opencode"
        case events = "事件日志"
        case settings = "偏好设置"

        var id: String { rawValue }

        var icon: String {
            switch self {
            case .dashboard: return "gauge.with.dots.needle.bottom.50percent"
            case .opencode:  return "terminal"
            case .events:    return "list.bullet.rectangle"
            case .settings:  return "gearshape"
            }
        }
    }

    var body: some View {
        Group {
            if !hasCompletedOnboarding {
                OnboardingView(isComplete: $hasCompletedOnboarding)
            } else {
                NavigationSplitView {
                    sidebarContent
                } detail: {
                    detailContent
                }
                .frame(minWidth: 680, minHeight: 480)
            }
        }
        .preferredColorScheme(.dark)
    }

    // MARK: - Sidebar

    private var sidebarContent: some View {
        ZStack {
            DS.surface.ignoresSafeArea()

            VStack(spacing: 0) {
                // App branding
                HStack(spacing: 10) {
                    ZStack {
                        Circle()
                            .fill(overallColor.opacity(0.15))
                            .frame(width: 32, height: 32)
                        Image(systemName: "stethoscope")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(overallColor)
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text("OpenClaw Doctor")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(DS.textPrimary)
                        Text("v1.0.0")
                            .font(.system(size: 10, weight: .regular, design: .monospaced))
                            .foregroundStyle(DS.textMuted)
                    }
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .background(
                    DS.surfaceHigh
                        .overlay(alignment: .bottom) {
                            Rectangle().fill(DS.border).frame(height: 0.5)
                        }
                )

                // Status summary
                statusBanner
                    .padding(.horizontal, 12)
                    .padding(.top, 14)

                // Nav items
                VStack(spacing: 2) {
                    ForEach(SidebarTab.allCases) { tab in
                        SidebarItem(
                            icon: tab.icon,
                            label: tab.rawValue,
                            isSelected: selectedTab == tab,
                            badge: tab == .events ? eventBadge : nil
                        ) {
                            withAnimation(.easeOut(duration: 0.15)) {
                                selectedTab = tab
                            }
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.top, 14)

                Spacer()

                // Bottom: uptime + quit
                VStack(spacing: 8) {
                    HStack(spacing: 6) {
                        Image(systemName: "clock")
                            .font(.system(size: 10))
                            .foregroundStyle(DS.textMuted)
                        Text(uptimeText)
                            .font(.system(size: 10, weight: .regular, design: .monospaced))
                            .foregroundStyle(DS.textMuted)
                    }

                    Button {
                        NSApplication.shared.terminate(nil)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "power")
                                .font(.system(size: 10, weight: .medium))
                            Text("退出 Doctor")
                                .font(.system(size: 11, weight: .medium))
                        }
                        .foregroundStyle(DS.down.opacity(0.7))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(DS.down.opacity(0.06))
                                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(DS.down.opacity(0.12), lineWidth: 0.5))
                        )
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 10)
                }
                .padding(.bottom, 14)
            }
        }
        .navigationSplitViewColumnWidth(min: 200, ideal: 210, max: 240)
    }

    // MARK: - Detail

    @ViewBuilder
    private var detailContent: some View {
        switch selectedTab {
        case .dashboard:
            DashboardView(monitor: monitor)
        case .opencode:
            OpenCodeSetupView(monitor: monitor)
        case .events:
            EventLogView(eventLog: monitor.eventLog)
        case .settings:
            SettingsView(monitor: monitor)
        }
    }

    // MARK: - Status Banner

    private var statusBanner: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(overallColor)
                .frame(width: 8, height: 8)
            Text(overallLabel)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(overallColor)
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(overallColor.opacity(0.08))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(overallColor.opacity(0.2), lineWidth: 0.5))
        )
    }

    // MARK: - Computed

    private var overallColor: Color { DS.stateColor(monitor.healthStatus.overallState) }

    private var overallLabel: String {
        switch monitor.healthStatus.overallState {
        case .healthy:    return "系统正常"
        case .degraded:   return "不稳定"
        case .recovering: return "恢复中"
        case .down:       return "服务异常"
        case .unknown:    return "检测中…"
        }
    }

    private var uptimeText: String {
        let s = Int(monitor.healthStatus.doctorUptime)
        if s < 60 { return "运行 \(s)s" }
        if s < 3600 { return "运行 \(s/60)m \(s%60)s" }
        return "运行 \(s/3600)h \((s%3600)/60)m"
    }

    private var eventBadge: Int? {
        let count = monitor.eventLog.recentEvents.count
        return count > 0 ? count : nil
    }
}

// MARK: - Sidebar Item

struct SidebarItem: View {
    let icon: String
    let label: String
    let isSelected: Bool
    var badge: Int? = nil
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(isSelected ? DS.healthy : DS.textMuted)
                    .frame(width: 20)

                Text(label)
                    .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? DS.textPrimary : DS.textMuted)

                Spacer()

                if let badge = badge {
                    Text("\(badge)")
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .foregroundStyle(DS.surface)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(DS.healthy))
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isSelected ? DS.healthy.opacity(0.10) : (isHovered ? DS.surfaceHigh : Color.clear))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(isSelected ? DS.healthy.opacity(0.2) : Color.clear, lineWidth: 0.5)
            )
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .animation(.easeOut(duration: 0.12), value: isHovered)
    }
}

// MARK: - Dashboard View (embedded in main window)

struct DashboardView: View {
    @ObservedObject var monitor: HealthMonitor
    @State private var isCheckingNow = false
    @State private var isSendingReport = false

    var body: some View {
        ZStack {
            DS.surface.ignoresSafeArea()

            ScrollView {
                VStack(spacing: 16) {
                    // ── Header
                    HStack(spacing: 10) {
                        Image(systemName: "gauge.with.dots.needle.bottom.50percent")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(DS.textMuted)
                        Text("系统仪表盘")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(DS.textPrimary)
                        Spacer()

                        // Quick actions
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
                            label: isSendingReport ? "发送中…" : "健康报告",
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
                    }
                    .padding(.bottom, 4)

                    // ── Service Cards
                    HStack(spacing: 12) {
                        ServiceDashboardCard(
                            icon: "network",
                            label: "Gateway",
                            state: monitor.healthStatus.gateway.state,
                            details: [
                                ("PID", monitor.healthStatus.gateway.pid.map { "\($0)" } ?? "N/A"),
                                ("连续失败", "\(monitor.healthStatus.gateway.consecutiveFailures) 次"),
                                ("重启次数", "\(monitor.healthStatus.gateway.restartCount) 次"),
                            ]
                        )
                        ServiceDashboardCard(
                            icon: "doc.badge.gearshape",
                            label: "配置文件",
                            state: monitor.healthStatus.config.state,
                            details: [
                                ("JSON 有效", monitor.healthStatus.config.isValidJSON ? "是" : "否"),
                                ("关键字段", monitor.healthStatus.config.hasRequiredFields ? "完整" : "缺失"),
                                ("备份数量", "\(monitor.healthStatus.config.backupCount) 份"),
                            ]
                        )
                    }

                    // ── Environment & Dependencies
                    VStack(alignment: .leading, spacing: 8) {
                        Text("环境与依赖")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(DS.textMuted)
                            .kerning(0.8)

                        // CLI Dependencies row
                        HStack(spacing: 10) {
                            EnvDepCard(
                                icon: "terminal",
                                name: "opencode",
                                info: monitor.healthStatus.environment.opencode
                            )
                            EnvDepCard(
                                icon: "ladybug",
                                name: "openclaw",
                                info: monitor.healthStatus.environment.openclaw
                            )
                            EnvDepCard(
                                icon: "cube.box",
                                name: "Node.js",
                                info: monitor.healthStatus.environment.node
                            )
                        }

                        // Model & API card (openclaw)
                        ModelAPICard(model: monitor.healthStatus.environment.model)

                        // opencode config status card
                        OpenCodeStatusCard(config: monitor.healthStatus.environment.opencodeConfig)
                    }

                    // ── Recent events
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("最近事件")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(DS.textMuted)
                                .kerning(0.8)
                            Spacer()
                        }

                        if monitor.eventLog.recentEvents.isEmpty {
                            HStack(spacing: 6) {
                                Image(systemName: "checkmark.seal")
                                    .font(.system(size: 12))
                                    .foregroundStyle(DS.healthy)
                                Text("系统运行正常，暂无异常事件")
                                    .font(.system(size: 12))
                                    .foregroundStyle(DS.textMuted)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 20)
                            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(DS.surfaceHigh))
                        } else {
                            VStack(spacing: 1) {
                                ForEach(monitor.eventLog.recentEvents.prefix(6)) { event in
                                    PremiumEventRow(event: event)
                                }
                            }
                            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(DS.surfaceHigh))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(DS.border, lineWidth: 0.5)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                    }
                }
                .padding(20)
            }
        }
    }
}

// MARK: - Service Dashboard Card (larger, for main window)

struct ServiceDashboardCard: View {
    let icon: String
    let label: String
    let state: ServiceState
    let details: [(String, String)]

    private var color: Color { DS.stateColor(state) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(color.opacity(0.10))
                        .frame(width: 36, height: 36)
                    Image(systemName: icon)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(color)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(label)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(DS.textPrimary)
                    Text(stateLabel)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(color)
                }
                Spacer()
                Circle()
                    .fill(color)
                    .frame(width: 8, height: 8)
            }

            VStack(spacing: 6) {
                ForEach(0..<details.count, id: \.self) { i in
                    HStack {
                        Text(details[i].0)
                            .font(.system(size: 11))
                            .foregroundStyle(DS.textMuted)
                        Spacer()
                        Text(details[i].1)
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .foregroundStyle(DS.textPrimary.opacity(0.8))
                    }
                    if i < details.count - 1 {
                        Rectangle().fill(DS.border).frame(height: 0.5)
                    }
                }
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(DS.surfaceHigh)
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(color.opacity(0.15), lineWidth: 0.8)
                )
        )
    }

    private var stateLabel: String {
        switch state {
        case .healthy:    return "运行正常"
        case .degraded:   return "性能下降"
        case .recovering: return "正在恢复"
        case .down:       return "服务停止"
        case .unknown:    return "检测中"
        }
    }
}

// MARK: - Environment Dependency Card

struct EnvDepCard: View {
    let icon: String
    let name: String
    let info: DependencyInfo

    private var color: Color { DS.stateColor(info.state) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(color)
                    .frame(width: 16)
                Text(name)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(DS.textPrimary)
                Spacer()
                Circle()
                    .fill(color)
                    .frame(width: 6, height: 6)
            }

            if info.isInstalled {
                if let version = info.version {
                    Text("v\(version)")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(DS.textMuted)
                }
                if let path = info.path {
                    Text(path)
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(DS.textMuted.opacity(0.6))
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            } else {
                Text("未安装")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(DS.down)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(DS.surfaceHigh)
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(color.opacity(0.12), lineWidth: 0.5)
                )
        )
    }
}

// MARK: - Model & API Card

struct ModelAPICard: View {
    let model: ModelInfo

    private var color: Color { DS.stateColor(model.state) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(color.opacity(0.10))
                        .frame(width: 32, height: 32)
                    Image(systemName: "brain.head.profile")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(color)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("AI 模型 / API")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(DS.textPrimary)
                    Text(stateLabel)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(color)
                }
                Spacer()
                Circle()
                    .fill(color)
                    .frame(width: 8, height: 8)
            }

            // Details grid
            VStack(spacing: 6) {
                modelRow("主模型", value: model.primaryModel ?? "未配置")
                Rectangle().fill(DS.border).frame(height: 0.5)
                modelRow("提供商", value: model.providerNames.isEmpty ? "无" : model.providerNames.joined(separator: ", "))
                Rectangle().fill(DS.border).frame(height: 0.5)
                modelRow("API Key", value: model.apiKeyPresent ? "✓ 已配置" : "✗ 缺失")
                Rectangle().fill(DS.border).frame(height: 0.5)
                modelRow("备选模型", value: "\(model.fallbackCount) 个")
                Rectangle().fill(DS.border).frame(height: 0.5)
                modelRow("提供商数", value: "\(model.providerCount) 个")
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(DS.surfaceHigh)
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(color.opacity(0.15), lineWidth: 0.8)
                )
        )
    }

    private func modelRow(_ label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(DS.textMuted)
            Spacer()
            Text(value)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(DS.textPrimary.opacity(0.8))
                .lineLimit(1)
        }
    }

    private var stateLabel: String {
        switch model.state {
        case .healthy:  return "配置完整"
        case .degraded: return "配置不完整"
        case .down:     return "未配置"
        default:        return "检测中"
        }
    }
}

// MARK: - OpenCode Config Status Card

struct OpenCodeStatusCard: View {
    let config: OpenCodeConfig

    private var color: Color { DS.stateColor(config.state) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(color.opacity(0.10))
                        .frame(width: 32, height: 32)
                    Image(systemName: "terminal")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(color)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("opencode 配置")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(DS.textPrimary)
                    Text(stateLabel)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(color)
                }
                Spacer()
                Circle()
                    .fill(color)
                    .frame(width: 8, height: 8)
            }

            VStack(spacing: 6) {
                configRow("安装状态", value: config.isInstalled ? "✓ 已安装" : "✗ 未安装")
                Rectangle().fill(DS.border).frame(height: 0.5)
                configRow("配置文件", value: config.hasConfig ? "✓ 已创建" : "✗ 缺失")
                Rectangle().fill(DS.border).frame(height: 0.5)
                configRow("模型", value: config.configuredModel ?? "未设置")
                Rectangle().fill(DS.border).frame(height: 0.5)
                configRow("提供商", value: config.configuredProvider ?? "未设置")
                Rectangle().fill(DS.border).frame(height: 0.5)
                configRow("API Key", value: config.apiKeyPresent ? "✓ 已配置" : "✗ 缺失")
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(DS.surfaceHigh)
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(color.opacity(0.15), lineWidth: 0.8)
                )
        )
    }

    private func configRow(_ label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(DS.textMuted)
            Spacer()
            Text(value)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(DS.textPrimary.opacity(0.8))
                .lineLimit(1)
        }
    }

    private var stateLabel: String {
        switch config.state {
        case .healthy:  return "配置完整"
        case .degraded: return "配置不完整"
        case .down:     return "未配置"
        default:        return "检测中"
        }
    }
}
