import SwiftUI

/// OpenCode configuration and setup view
struct OpenCodeSetupView: View {
    @ObservedObject var monitor: HealthMonitor

    @State private var installStatus: OpenCodeConfigManager.InstallStatus?
    @State private var selectedProvider: String = ""
    @State private var modelName: String = ""
    @State private var apiKey: String = ""
    @State private var baseURL: String = ""
    @State private var isLoading = true
    @State private var isSaving = false
    @State private var saveSuccess = false
    @State private var isInstalling = false
    @State private var showAPIKey = false

    private let providers = OpenCodeConfigManager.knownProviders

    var body: some View {
        ZStack {
            DS.surface.ignoresSafeArea()

            VStack(spacing: 0) {
                // ── Header
                HStack(spacing: 10) {
                    Image(systemName: "terminal")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(DS.textMuted)
                    Text("opencode 配置")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(DS.textPrimary)
                    Spacer()

                    // Refresh button
                    Button {
                        Task { await loadStatus() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(DS.textMuted)
                            .frame(width: 28, height: 28)
                            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(DS.surfaceHigh))
                            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(DS.border, lineWidth: 0.5))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 14)
                .background(
                    DS.surfaceHigh
                        .overlay(alignment: .bottom) {
                            Rectangle().fill(DS.border).frame(height: 0.5)
                        }
                )

                if isLoading {
                    Spacer()
                    ProgressView()
                        .scaleEffect(0.8)
                        .progressViewStyle(CircularProgressViewStyle(tint: DS.textMuted))
                    Text("检测中...")
                        .font(.system(size: 12))
                        .foregroundStyle(DS.textMuted)
                        .padding(.top, 8)
                    Spacer()
                } else {
                    ScrollView {
                        VStack(spacing: 16) {
                            // ── Installation Status
                            installStatusSection

                            // ── Model / Provider Configuration
                            if installStatus?.isInstalled == true {
                                providerSection
                                modelSection
                                apiKeySection

                                // ── Save Button
                                saveButton
                            }

                            // ── opencode 联动状态
                            connectionStatusSection
                        }
                        .padding(20)
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
        .task { await loadStatus() }
    }

    // MARK: - Install Status Section

    private var installStatusSection: some View {
        SettingsSection(title: "安装状态", icon: "shippingbox") {
            VStack(spacing: 10) {
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill((installStatus?.isInstalled == true ? DS.healthy : DS.down).opacity(0.10))
                            .frame(width: 36, height: 36)
                        Image(systemName: installStatus?.isInstalled == true ? "checkmark.circle.fill" : "xmark.circle.fill")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(installStatus?.isInstalled == true ? DS.healthy : DS.down)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text("opencode")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(DS.textPrimary)
                        if let status = installStatus, status.isInstalled {
                            Text("v\(status.version ?? "未知") · \(status.path ?? "")")
                                .font(.system(size: 10, weight: .medium, design: .monospaced))
                                .foregroundStyle(DS.textMuted)
                                .lineLimit(1)
                        } else {
                            Text("未安装 - 需要安装后才能使用 AI 诊断修复")
                                .font(.system(size: 10))
                                .foregroundStyle(DS.down)
                        }
                    }

                    Spacer()
                }

                if installStatus?.isInstalled != true {
                    // Install instructions
                    VStack(alignment: .leading, spacing: 8) {
                        Text("安装命令")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(DS.textMuted)

                        HStack(spacing: 8) {
                            Text("curl -fsSL https://opencode.ai/install | bash")
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(DS.healthy)
                                .lineLimit(1)

                            Spacer()

                            Button {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString("curl -fsSL https://opencode.ai/install | bash", forType: .string)
                            } label: {
                                Image(systemName: "doc.on.doc")
                                    .font(.system(size: 11))
                                    .foregroundStyle(DS.textMuted)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(10)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(DS.surface)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .strokeBorder(DS.border, lineWidth: 0.5)
                                )
                        )

                        Button {
                            isInstalling = true
                            Task {
                                let process = Process()
                                process.executableURL = URL(fileURLWithPath: "/bin/zsh")
                                process.arguments = ["-c", "curl -fsSL https://opencode.ai/install | bash"]
                                process.standardOutput = FileHandle.nullDevice
                                process.standardError = FileHandle.nullDevice
                                var env = ProcessInfo.processInfo.environment
                                env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:" + (env["PATH"] ?? "")
                                process.environment = env
                                try? process.run()
                                process.waitUntilExit()
                                await loadStatus()
                                isInstalling = false
                            }
                        } label: {
                            HStack(spacing: 6) {
                                if isInstalling {
                                    ProgressView()
                                        .scaleEffect(0.5)
                                        .progressViewStyle(CircularProgressViewStyle(tint: DS.surface))
                                        .frame(width: 12, height: 12)
                                } else {
                                    Image(systemName: "arrow.down.circle")
                                        .font(.system(size: 11, weight: .semibold))
                                }
                                Text(isInstalling ? "安装中..." : "一键安装")
                                    .font(.system(size: 12, weight: .semibold))
                            }
                            .foregroundStyle(DS.surface)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(DS.healthy)
                            )
                        }
                        .buttonStyle(.plain)
                        .disabled(isInstalling)
                    }
                }
            }
        }
    }

    // MARK: - Provider Section

    private var providerSection: some View {
        SettingsSection(title: "模型提供商", icon: "building.2") {
            VStack(spacing: 8) {
                // Provider grid (2 columns)
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                    ForEach(providers, id: \.id) { provider in
                        Button {
                            selectedProvider = provider.id
                            if modelName.isEmpty || providers.contains(where: { $0.defaultModel == modelName }) {
                                modelName = provider.defaultModel
                            }
                            if baseURL.isEmpty || providers.contains(where: { $0.defaultBaseURL == baseURL }) {
                                baseURL = provider.defaultBaseURL
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: selectedProvider == provider.id ? "checkmark.circle.fill" : "circle")
                                    .font(.system(size: 11))
                                    .foregroundStyle(selectedProvider == provider.id ? DS.healthy : DS.textMuted)
                                Text(provider.name)
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(selectedProvider == provider.id ? DS.textPrimary : DS.textMuted)
                                Spacer()
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(selectedProvider == provider.id ? DS.healthy.opacity(0.08) : DS.surface)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                                            .strokeBorder(selectedProvider == provider.id ? DS.healthy.opacity(0.3) : DS.border, lineWidth: 0.5)
                                    )
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    // MARK: - Model Section

    private var modelSection: some View {
        SettingsSection(title: "模型名称", icon: "brain.head.profile") {
            VStack(spacing: 8) {
                ConfigTextField(
                    placeholder: "例如: gpt-4o, claude-sonnet-4-20250514",
                    text: $modelName,
                    icon: "cpu"
                )

                // Base URL
                ConfigTextField(
                    placeholder: "API Base URL (可选)",
                    text: $baseURL,
                    icon: "link"
                )
            }
        }
    }

    // MARK: - API Key Section

    private var apiKeySection: some View {
        SettingsSection(title: "API Key", icon: "key") {
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "key.fill")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(DS.textMuted)
                        .frame(width: 16)

                    if showAPIKey {
                        TextField("sk-...", text: $apiKey)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(DS.textPrimary)
                    } else {
                        SecureField("sk-...", text: $apiKey)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(DS.textPrimary)
                    }

                    Button {
                        showAPIKey.toggle()
                    } label: {
                        Image(systemName: showAPIKey ? "eye.slash" : "eye")
                            .font(.system(size: 11))
                            .foregroundStyle(DS.textMuted)
                    }
                    .buttonStyle(.plain)
                }
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(DS.surface)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(apiKey.isEmpty ? DS.down.opacity(0.3) : DS.healthy.opacity(0.3), lineWidth: 0.5)
                        )
                )

                if apiKey.isEmpty {
                    HStack(spacing: 4) {
                        Image(systemName: "exclamationmark.triangle")
                            .font(.system(size: 9))
                            .foregroundStyle(DS.degraded)
                        Text("API Key 是必填项，否则 opencode 无法调用 AI 模型")
                            .font(.system(size: 10))
                            .foregroundStyle(DS.degraded)
                    }
                }
            }
        }
    }

    // MARK: - Save Button

    private var saveButton: some View {
        Button {
            isSaving = true
            Task {
                let config = OpenCodeConfigManager.ModelConfig(
                    provider: selectedProvider,
                    model: modelName,
                    apiKey: apiKey,
                    baseURL: baseURL
                )
                let success = await OpenCodeConfigManager.shared.writeConfig(config)
                saveSuccess = success
                isSaving = false

                if success {
                    // Refresh environment check
                    await monitor.checkNow()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                        saveSuccess = false
                    }
                }
            }
        } label: {
            HStack(spacing: 8) {
                if isSaving {
                    ProgressView()
                        .scaleEffect(0.5)
                        .progressViewStyle(CircularProgressViewStyle(tint: DS.surface))
                        .frame(width: 12, height: 12)
                } else {
                    Image(systemName: saveSuccess ? "checkmark" : "square.and.arrow.down")
                        .font(.system(size: 12, weight: .semibold))
                }
                Text(isSaving ? "保存中..." : (saveSuccess ? "已保存" : "保存配置"))
                    .font(.system(size: 13, weight: .semibold))
            }
            .foregroundStyle(DS.surface)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(canSave ? DS.healthy : DS.textMuted.opacity(0.3))
            )
        }
        .buttonStyle(.plain)
        .disabled(!canSave || isSaving)
    }

    // MARK: - Connection Status

    private var connectionStatusSection: some View {
        SettingsSection(title: "opencode 联动", icon: "link.circle") {
            VStack(spacing: 10) {
                connectionRow(
                    icon: "stethoscope",
                    label: "AI 诊断修复",
                    detail: "Gateway 故障时自动调用 opencode 诊断",
                    isActive: installStatus?.isInstalled == true
                )
                PremiumDivider()
                connectionRow(
                    icon: "doc.text.magnifyingglass",
                    label: "智能配置修复",
                    detail: "openclaw.json 损坏时 AI 自动修复",
                    isActive: installStatus?.isInstalled == true
                )
                PremiumDivider()
                connectionRow(
                    icon: "brain",
                    label: "模型调用",
                    detail: modelCallDetail,
                    isActive: installStatus?.isInstalled == true && !apiKey.isEmpty
                )
            }
        }
    }

    private func connectionRow(icon: String, label: String, detail: String, isActive: Bool) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(isActive ? DS.healthy : DS.textMuted)
                .frame(width: 18)

            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(DS.textPrimary)
                Text(detail)
                    .font(.system(size: 10))
                    .foregroundStyle(DS.textMuted)
            }

            Spacer()

            Circle()
                .fill(isActive ? DS.healthy : DS.textMuted.opacity(0.4))
                .frame(width: 7, height: 7)
        }
    }

    // MARK: - Helpers

    private var canSave: Bool {
        !selectedProvider.isEmpty && !modelName.isEmpty && !apiKey.isEmpty
    }

    private var modelCallDetail: String {
        if !apiKey.isEmpty && !modelName.isEmpty {
            return "使用 \(modelName) (超时 300s)"
        }
        return "需要配置 API Key 和模型"
    }

    private func loadStatus() async {
        isLoading = true
        let status = await OpenCodeConfigManager.shared.checkInstall()
        let config = await OpenCodeConfigManager.shared.readConfig()

        await MainActor.run {
            installStatus = status
            if !config.provider.isEmpty { selectedProvider = config.provider }
            if !config.model.isEmpty { modelName = config.model }
            if !config.apiKey.isEmpty { apiKey = config.apiKey }
            if !config.baseURL.isEmpty { baseURL = config.baseURL }
            isLoading = false
        }
    }
}

// MARK: - Config Text Field

struct ConfigTextField: View {
    let placeholder: String
    @Binding var text: String
    let icon: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(DS.textMuted)
                .frame(width: 16)

            TextField(placeholder, text: $text)
                .textFieldStyle(.plain)
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(DS.textPrimary)
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(DS.surface)
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(DS.border, lineWidth: 0.5)
                )
        )
    }
}
