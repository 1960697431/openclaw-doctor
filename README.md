<p align="center">
  <img src="https://img.shields.io/badge/platform-macOS%2013%2B-blue?style=flat-square" />
  <img src="https://img.shields.io/badge/Swift-5.9-orange?style=flat-square&logo=swift" />
  <img src="https://img.shields.io/badge/UI-SwiftUI-purple?style=flat-square" />
  <img src="https://img.shields.io/badge/license-MIT-green?style=flat-square" />
</p>

<h1 align="center">🩺 OpenClaw Doctor</h1>

<p align="center">
  <b>A lightweight macOS menu bar app that monitors your <a href="https://openclaw.ai">OpenClaw</a> instance 24/7.</b><br/>
  Detects gateway crashes, config corruption, and environment issues — then auto-repairs them.
</p>

---

## Features

**Real-time Monitoring**
- Gateway health checks (process alive, HTTP responsive, port binding)
- Configuration integrity validation (JSON syntax, required fields, schema)
- Environment verification (Node.js, opencode CLI, API keys, PATH)

**Auto-Repair**
- Restarts crashed gateway processes automatically
- Invokes [opencode](https://opencode.ai) to diagnose and fix complex issues
- Session-based retry with stall detection (resumes interrupted repairs)
- Grace period to avoid false alarms during planned restarts

**Multi-Channel Notifications**
- Auto-detects all configured OpenClaw channels from `openclaw.json`
- Supports **BlueBubbles** (iMessage via HTTP API), **Feishu/Lark** (direct API), and **native iMessage** (AppleScript)
- Per-channel toggles for **alerts** (warning/critical events) and **reports** (daily health summary)
- Built-in rate limiting: 5-minute per-category cooldown + 6 messages/hour cap

**Native macOS Experience**
- Lives in your menu bar — zero desktop clutter
- Dark-themed UI with real-time status indicator (green/yellow/red pulse)
- Settings window for check intervals, notification channels, and auto-start
- Launch at login via LaunchAgent

## Screenshots

<table>
  <tr>
    <td align="center"><b>Menu Bar Popover</b></td>
    <td align="center"><b>Settings — Channel Selection</b></td>
  </tr>
  <tr>
    <td><img src="https://github.com/user-attachments/assets/placeholder-popover.png" width="300" /></td>
    <td><img src="https://github.com/user-attachments/assets/placeholder-settings.png" width="300" /></td>
  </tr>
</table>

> Replace the placeholder images with actual screenshots after installation.

## Requirements

| Requirement | Version |
|---|---|
| macOS | 13.0 (Ventura) or later |
| Swift | 5.9+ |
| OpenClaw | Installed and configured at `~/.openclaw/` |

Optional (for auto-repair):
- [opencode](https://opencode.ai) CLI installed at `~/.opencode/bin/opencode` or via Homebrew

## Installation

### From Source (Recommended)

```bash
git clone https://github.com/1960697431/openclaw-doctor.git
cd openclaw-doctor
bash build.sh
```

This will:
1. Generate the app icon
2. Compile a release binary
3. Package it into `dist/OpenClaw Doctor.app` and a DMG

Then either:
- Open the DMG and drag to `/Applications`, or
- Run directly: `open 'dist/OpenClaw Doctor.app'`

### Manual Build

```bash
swift build -c release
# Binary at .build/release/OpenClawDoctor
```

## Configuration

OpenClaw Doctor reads your existing OpenClaw configuration automatically. No separate config needed.

### Notification Channels

Channels are auto-detected from `~/.openclaw/openclaw.json`:

| Channel | How it sends | What it reads |
|---|---|---|
| **BlueBubbles** | HTTP API to your BlueBubbles server | `channels.bluebubbles.serverUrl`, `password`, `allowFrom` |
| **Feishu/Lark** | Direct Lark Open API (tenant token) | `channels.feishu.appId`, `appSecret` + `credentials/feishu-*-allowFrom.json` |
| **iMessage** | Native AppleScript | `channels.*.allowFrom` phone numbers |

Toggle each channel for **alerts** and/or **reports** in the Settings window.

### Check Intervals

Configurable in the Settings window:

| Check | Default | Range |
|---|---|---|
| Gateway health | 15 seconds | 15s – 2min |
| Config validation | 5 minutes | 1min – 30min |
| Health report | 24 hours | 1h – 24h |

## Architecture

```
OpenClawDoctor/
├── Models/
│   ├── HealthEvent.swift          # Event types and severity levels
│   └── HealthStatus.swift         # Aggregated health state
├── Services/
│   ├── ChannelManager.swift       # Multi-channel detection & sending
│   ├── ConfigChecker.swift        # openclaw.json validation & repair
│   ├── EnvironmentChecker.swift   # Node, opencode, API key checks
│   ├── GatewayChecker.swift       # Process & HTTP health monitoring
│   ├── HealthMonitor.swift        # Orchestrates all check loops
│   ├── LaunchAgentManager.swift   # macOS login item management
│   ├── Logger.swift               # File-based logging
│   ├── Notifier.swift             # System notifications + channel routing
│   ├── OpenCodeConfigManager.swift # opencode config read/write
│   ├── OpenCodeRunner.swift       # opencode CLI wrapper with retry
│   └── ReportGenerator.swift      # Daily health report formatter
├── Views/
│   ├── DesignSystem.swift         # DS tokens (colors, spacing)
│   ├── EventLogView.swift         # Scrollable event history
│   ├── MainWindowView.swift       # Detailed dashboard window
│   ├── OnboardingView.swift       # First-launch setup wizard
│   ├── OpenCodeSetupView.swift    # opencode installation helper
│   ├── SettingsView.swift         # Preferences + channel toggles
│   └── StatusPopover.swift        # Menu bar popover UI
└── OpenClawDoctorApp.swift        # App entry point (MenuBarExtra)
```

## How Auto-Repair Works

```
Gateway Down Detected
        │
        ▼
  Attempt restart via CLI
  (openclaw gateway restart)
        │
   ┌────┴────┐
   │ Success  │ Failure
   │         ▼
   │   Invoke opencode with
   │   diagnostic prompt
   │   (stdin closed, non-interactive)
   │         │
   │    ┌────┴────┐
   │    │ Success  │ Timeout/Stall
   │    │         ▼
   │    │   Save session ID
   │    │   Resume with --session
   │    │         │
   ▼    ▼         ▼
  Notify user   Notify user
  (via channels) (escalate severity)
```

## Privacy & Security

- **No hardcoded credentials** — all secrets are read from your local OpenClaw config at runtime
- **No telemetry** — the app never phones home
- **No network calls** except to your own configured services (BlueBubbles server, Feishu API, localhost gateway)
- `doctor-config.json` is in `.gitignore` to prevent accidental credential leaks

## License

MIT License — see [LICENSE](LICENSE) for details.

---

<p align="center">
  Built with SwiftUI for the OpenClaw community.
</p>
