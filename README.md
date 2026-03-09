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

<p align="center">
  <a href="README.zh-CN.md">中文文档</a>
</p>

---

## Features

- **Real-time Monitoring** — Gateway process & HTTP health, config integrity, environment checks
- **Auto-Repair** — Restarts crashed gateways, invokes [opencode](https://opencode.ai) for complex fixes
- **Multi-Channel Notifications** — Auto-detects BlueBubbles / Feishu / iMessage from your OpenClaw config
- **Native macOS** — Menu bar app, dark theme, LaunchAgent auto-start

## Requirements

| Requirement | Version | Notes |
|---|---|---|
| **macOS** | 13.0 (Ventura)+ | SwiftUI MenuBarExtra requires Ventura |
| **OpenClaw** | Latest | Installed & configured at `~/.openclaw/` |
| **Node.js** | 18+ | Required by OpenClaw gateway |
| **opencode** *(optional)* | Latest | Required for auto-repair feature |

## Installation

### Download DMG

Go to [Releases](https://github.com/1960697431/openclaw-doctor/releases) and download the latest `.dmg`.

### Build from Source

```bash
git clone https://github.com/1960697431/openclaw-doctor.git
cd openclaw-doctor
bash build.sh
open 'dist/OpenClaw Doctor.app'
```

## Setup Guide

### 1. OpenClaw (Required)

Doctor reads your existing `~/.openclaw/openclaw.json` — no separate config needed.

Make sure OpenClaw is installed and the gateway is running:

```bash
# Install OpenClaw (if not already)
npm install -g openclaw

# Start the gateway
openclaw gateway start
```

### 2. opencode (Optional — enables auto-repair)

[opencode](https://opencode.ai) is an AI-powered CLI tool. When Doctor detects issues it can't fix with a simple restart, it invokes `opencode run` to diagnose and repair automatically.

**Install opencode:**

```bash
# Via the official installer
curl -fsSL https://opencode.ai/install | bash

# Or via Homebrew
brew install opencode
```

**Configure a model provider** (opencode needs an LLM to work):

Create or edit `~/.opencode/config.json`:

```json
{
  "provider": {
    "name": "anthropic",
    "model": "claude-sonnet-4-20250514",
    "apiKey": "${ANTHROPIC_API_KEY}"
  }
}
```

Or use the built-in setup wizard in Doctor's **opencode Configuration** panel, which supports:

| Provider | Default Model | Notes |
|---|---|---|
| OpenAI | `gpt-4o` | Needs `OPENAI_API_KEY` |
| Anthropic | `claude-sonnet-4-20250514` | Needs `ANTHROPIC_API_KEY` |
| DashScope (Alibaba) | `qwen-max` | Needs `DASHSCOPE_API_KEY` |
| MiniMax | `MiniMax-M2.5-highspeed` | Needs `MINIMAX_API_KEY` |
| DeepSeek | `deepseek-chat` | Needs `DEEPSEEK_API_KEY` |
| OpenRouter | `openai/gpt-4o` | Needs `OPENROUTER_API_KEY` |
| Custom | — | Any OpenAI-compatible endpoint |

> **Tip**: Doctor defaults to `minimax/MiniMax-M2.5-highspeed` for repair tasks (fast and cost-effective). You can change this in the opencode config.

**Verify installation:**

```bash
opencode --version
opencode run "echo hello"   # Should respond without errors
```

### 3. Notification Channels (Optional)

Doctor auto-detects all channels configured in `~/.openclaw/openclaw.json`. No extra setup needed — just toggle channels in Settings.

| Channel | How it sends | Config source |
|---|---|---|
| **BlueBubbles** | HTTP API → your BB server | `channels.bluebubbles` |
| **Feishu/Lark** | Direct Lark Open API | `channels.feishu` + `credentials/feishu-*-allowFrom.json` |
| **iMessage** | Native AppleScript | `channels.*.allowFrom` phone numbers |

Each channel has independent **Alert** (warning/critical events) and **Report** (daily health summary) toggles.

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
   │    │ Success  │ Timeout/Stall (90s)
   │    │         ▼
   │    │   Save session ID → retry
   │    │   Resume via --session
   │    │         │
   ▼    ▼         ▼
  Notify user   Notify user
  (via channels) (escalate severity)
```

Key design decisions:
- **stdin closed** (`FileHandle.nullDevice`) — prevents opencode from hanging on interactive prompts
- **Stall detection** — if no stdout for 90 seconds, the process is terminated and retried
- **Session resume** — session IDs are persisted to `~/.openclaw/doctor-state/`, allowing interrupted repairs to continue
- **Non-interactive prompt injection** — prepends `[Auto-repair mode] Do not ask for confirmation...` to all prompts

## Architecture

```
Sources/OpenClawDoctor/
├── Models/
│   ├── HealthEvent.swift            # Event types and severity levels
│   └── HealthStatus.swift           # Aggregated health state
├── Services/
│   ├── ChannelManager.swift         # Multi-channel detection & sending
│   ├── ConfigChecker.swift          # openclaw.json validation & repair
│   ├── EnvironmentChecker.swift     # Node, opencode, API key checks
│   ├── GatewayChecker.swift         # Process & HTTP health monitoring
│   ├── HealthMonitor.swift          # Orchestrates all check loops
│   ├── LaunchAgentManager.swift     # macOS login item management
│   ├── Logger.swift                 # File-based logging
│   ├── Notifier.swift               # System notifications + channel routing
│   ├── OpenCodeConfigManager.swift  # opencode config read/write
│   ├── OpenCodeRunner.swift         # opencode CLI wrapper with retry
│   └── ReportGenerator.swift        # Daily health report formatter
├── Views/
│   ├── DesignSystem.swift           # Color tokens and styling
│   ├── EventLogView.swift           # Scrollable event history
│   ├── MainWindowView.swift         # Detailed dashboard window
│   ├── OnboardingView.swift         # First-launch setup wizard
│   ├── OpenCodeSetupView.swift      # opencode installation & config UI
│   ├── SettingsView.swift           # Preferences + channel toggles
│   └── StatusPopover.swift          # Menu bar popover UI
└── OpenClawDoctorApp.swift          # App entry point (MenuBarExtra)
```

## Privacy & Security

- **No hardcoded credentials** — all secrets read from local config at runtime
- **No telemetry** — the app never phones home
- **No network calls** except to your own services (BlueBubbles server, Feishu API, localhost gateway)

## Changelog

### v1.0.1 (2026-03-10)

- **Fix**: Gateway restart notifications now work reliably across Doctor restarts (PID state persisted to `~/.openclaw/doctor-state/`)
- **Fix**: Channel config detection now happens before sending, preventing "no config" errors
- **Improve**: Increased HTTP timeout from 15s to 30s for slower BlueBubbles servers

## License

MIT — see [LICENSE](LICENSE)
