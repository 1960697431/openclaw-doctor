import SwiftUI
import AppKit

@main
struct OpenClawDoctorApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var monitor = HealthMonitor()

    var body: some Scene {
        // ── Main window (visible on launch)
        Window("OpenClaw Doctor", id: "main") {
            MainWindowView(monitor: monitor)
                .onAppear {
                    // When main window appears, show Dock icon
                    NSApp.setActivationPolicy(.regular)
                    NSApp.activate(ignoringOtherApps: true)
                }
        }
        .defaultSize(width: 800, height: 560)
        .windowStyle(.hiddenTitleBar)

        // ── Menu bar extra with compact popover
        MenuBarExtra {
            StatusPopover(monitor: monitor)
        } label: {
            MenuBarIconView(state: monitor.healthStatus.overallState)
        }
        .menuBarExtraStyle(.window)
    }
}

/// Custom menu bar icon with ECG heartbeat line + state color dot
struct MenuBarIconView: View {
    let state: ServiceState

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "waveform.path.ecg")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(iconColor)

            Circle()
                .fill(dotColor)
                .frame(width: 6, height: 6)
        }
    }

    private var iconColor: Color {
        switch state {
        case .healthy:    return .primary
        case .degraded:   return .yellow
        case .recovering: return .orange
        case .down:       return .red
        case .unknown:    return .secondary
        }
    }

    private var dotColor: Color {
        switch state {
        case .healthy:    return .green
        case .degraded:   return .yellow
        case .recovering: return .orange
        case .down:       return .red
        case .unknown:    return .gray
        }
    }
}

/// App delegate to handle lifecycle
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Start as accessory (no Dock icon) so MenuBarExtra works reliably
        // Main window will switch to .regular when it appears
        NSApp.setActivationPolicy(.regular)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            NSApp.setActivationPolicy(.regular)
            for window in sender.windows {
                if window.title == "OpenClaw Doctor" {
                    window.makeKeyAndOrderFront(nil)
                    break
                }
            }
        }
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        // Don't quit when window closes — keep running in menu bar
        NSApp.setActivationPolicy(.accessory)
        return false
    }
}
