import SwiftUI

/// First-launch onboarding guide
struct OnboardingView: View {
    @Binding var isComplete: Bool
    @State private var currentPage = 0

    private let pages: [(icon: String, title: String, subtitle: String, bullets: [(String, String)])] = [
        (
            "stethoscope",
            "欢迎使用 OpenClaw Doctor",
            "全自动守护你的 OpenClaw 系统",
            [
                ("shield.checkerboard", "全天候监控 Gateway 健康状态"),
                ("wrench.and.screwdriver", "自动修复配置损坏与服务宕机"),
                ("bell.badge", "通过 iMessage 和系统通知即时提醒"),
            ]
        ),
        (
            "waveform.path.ecg",
            "智能监控",
            "快速检测，故障时自动加速",
            [
                ("network", "每 15 秒检查 Gateway，异常时加密到 5 秒"),
                ("doc.badge.gearshape", "每 5 分钟校验 openclaw.json 完整性"),
                ("chart.bar.doc.horizontal", "每 24 小时生成健康报告"),
            ]
        ),
        (
            "gearshape.2",
            "自动修复",
            "检测到问题后自动三级修复",
            [
                ("arrow.clockwise", "第一级：launchctl 自动重启 Gateway"),
                ("bolt.trianglebadge.exclamationmark", "第二级：清理僵死进程 + 直接重启"),
                ("brain", "第三级：调用 opencode AI 智能诊断修复"),
            ]
        ),
    ]

    var body: some View {
        ZStack {
            DS.surface.ignoresSafeArea()

            VStack(spacing: 0) {
                Spacer()

                // Page content (manual switch, no TabView)
                pageView(pages[currentPage])
                    .transition(.asymmetric(
                        insertion: .move(edge: .trailing).combined(with: .opacity),
                        removal: .move(edge: .leading).combined(with: .opacity)
                    ))
                    .id(currentPage)

                Spacer()

                // Page indicator + buttons
                VStack(spacing: 20) {
                    // Dots
                    HStack(spacing: 8) {
                        ForEach(0..<pages.count, id: \.self) { i in
                            Circle()
                                .fill(i == currentPage ? DS.healthy : DS.textMuted.opacity(0.4))
                                .frame(width: i == currentPage ? 8 : 6, height: i == currentPage ? 8 : 6)
                                .animation(.spring(response: 0.3), value: currentPage)
                        }
                    }

                    // Buttons
                    HStack(spacing: 12) {
                        if currentPage > 0 {
                            Button {
                                withAnimation(.easeInOut(duration: 0.3)) { currentPage -= 1 }
                            } label: {
                                Text("上一步")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(DS.textMuted)
                                    .padding(.horizontal, 20)
                                    .padding(.vertical, 10)
                                    .background(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .fill(DS.surfaceHigh)
                                            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(DS.border, lineWidth: 0.5))
                                    )
                            }
                            .buttonStyle(.plain)
                        }

                        Button {
                            if currentPage < pages.count - 1 {
                                withAnimation(.easeInOut(duration: 0.3)) { currentPage += 1 }
                            } else {
                                withAnimation(.spring(response: 0.4)) {
                                    isComplete = true
                                }
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Text(currentPage < pages.count - 1 ? "下一步" : "开始使用")
                                    .font(.system(size: 13, weight: .semibold))
                                if currentPage == pages.count - 1 {
                                    Image(systemName: "arrow.right")
                                        .font(.system(size: 11, weight: .semibold))
                                }
                            }
                            .foregroundStyle(DS.surface)
                            .padding(.horizontal, 24)
                            .padding(.vertical, 10)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(DS.healthy)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.bottom, 32)
            }
        }
    }

    private func pageView(_ page: (icon: String, title: String, subtitle: String, bullets: [(String, String)])) -> some View {
        VStack(spacing: 16) {
            Spacer()

            // Hero icon
            ZStack {
                Circle()
                    .fill(DS.healthy.opacity(0.1))
                    .frame(width: 72, height: 72)
                Image(systemName: page.icon)
                    .font(.system(size: 30, weight: .medium))
                    .foregroundStyle(DS.healthy)
            }

            // Title
            Text(page.title)
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(DS.textPrimary)
                .multilineTextAlignment(.center)

            Text(page.subtitle)
                .font(.system(size: 13))
                .foregroundStyle(DS.textMuted)

            // Bullet points
            VStack(alignment: .leading, spacing: 12) {
                ForEach(0..<page.bullets.count, id: \.self) { i in
                    HStack(spacing: 12) {
                        Image(systemName: page.bullets[i].0)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(DS.healthy.opacity(0.8))
                            .frame(width: 24)
                        Text(page.bullets[i].1)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(DS.textPrimary.opacity(0.85))
                    }
                }
            }
            .padding(.horizontal, 40)
            .padding(.top, 8)

            Spacer()
        }
    }
}
