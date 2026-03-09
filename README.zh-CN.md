<p align="center">
  <img src="https://img.shields.io/badge/platform-macOS%2013%2B-blue?style=flat-square" />
  <img src="https://img.shields.io/badge/Swift-5.9-orange?style=flat-square&logo=swift" />
  <img src="https://img.shields.io/badge/UI-SwiftUI-purple?style=flat-square" />
  <img src="https://img.shields.io/badge/license-MIT-green?style=flat-square" />
</p>

<h1 align="center">🩺 OpenClaw Doctor</h1>

<p align="center">
  <b>轻量级 macOS 菜单栏应用，7×24 小时守护你的 <a href="https://openclaw.ai">OpenClaw</a> 实例。</b><br/>
  自动检测 Gateway 崩溃、配置损坏、环境异常，并尝试自动修复。
</p>

<p align="center">
  <a href="README.md">English</a>
</p>

---

## 功能特性

- **实时监控** — Gateway 进程/HTTP 存活检查、配置文件完整性校验、运行环境检查
- **自动修复** — 崩溃自动重启，复杂问题调用 [opencode](https://opencode.ai) AI 诊断修复
- **多通道通知** — 自动检测 openclaw.json 中的 BlueBubbles / 飞书 / iMessage 通道
- **原生 macOS 体验** — 菜单栏常驻、暗色主题 UI、开机自启动

## 系统要求

| 依赖 | 版本 | 说明 |
|---|---|---|
| **macOS** | 13.0 (Ventura) 或更高 | SwiftUI MenuBarExtra 需要 Ventura |
| **OpenClaw** | 最新版 | 已安装并配置在 `~/.openclaw/` |
| **Node.js** | 18+ | OpenClaw Gateway 运行依赖 |
| **opencode** *(可选)* | 最新版 | 启用自动修复功能需要 |

## 安装

### 下载安装包

前往 [Releases](https://github.com/1960697431/openclaw-doctor/releases) 下载最新 `.dmg` 文件，打开后拖入 Applications 即可。

### 从源码构建

```bash
git clone https://github.com/1960697431/openclaw-doctor.git
cd openclaw-doctor
bash build.sh
open 'dist/OpenClaw Doctor.app'
```

`build.sh` 会自动完成：生成应用图标 → 编译 Release 二进制 → 打包 `.app` 和 `.dmg`。

## 配置指南

### 第一步：OpenClaw（必需）

Doctor 直接读取你已有的 `~/.openclaw/openclaw.json`，无需额外配置。

确保 OpenClaw 已安装且 Gateway 正在运行：

```bash
# 安装 OpenClaw（如果还没有）
npm install -g openclaw

# 启动 Gateway
openclaw gateway start
```

### 第二步：opencode（可选 — 启用 AI 自动修复）

[opencode](https://opencode.ai) 是一个 AI 驱动的 CLI 工具。当 Doctor 检测到无法通过简单重启解决的问题时，会调用 `opencode run` 来自动诊断和修复。

**安装 opencode：**

```bash
# 官方安装器
curl -fsSL https://opencode.ai/install | bash

# 或通过 Homebrew
brew install opencode
```

Doctor 会自动在以下路径查找 opencode：
- `~/.opencode/bin/opencode`
- `/opt/homebrew/bin/opencode`
- `/usr/local/bin/opencode`

**配置模型提供商：**

opencode 需要一个 LLM 来驱动修复能力。创建或编辑 `~/.opencode/config.json`：

```json
{
  "provider": {
    "name": "anthropic",
    "model": "claude-sonnet-4-20250514",
    "apiKey": "${ANTHROPIC_API_KEY}"
  }
}
```

你也可以通过 Doctor 内置的 **opencode 配置面板**（图形界面）完成配置，支持以下提供商：

| 提供商 | 默认模型 | 环境变量 |
|---|---|---|
| OpenAI | `gpt-4o` | `OPENAI_API_KEY` |
| Anthropic | `claude-sonnet-4-20250514` | `ANTHROPIC_API_KEY` |
| 阿里云 DashScope | `qwen-max` | `DASHSCOPE_API_KEY` |
| MiniMax | `MiniMax-M2.5-highspeed` | `MINIMAX_API_KEY` |
| DeepSeek | `deepseek-chat` | `DEEPSEEK_API_KEY` |
| OpenRouter | `openai/gpt-4o` | `OPENROUTER_API_KEY` |
| 自定义 | — | 任何 OpenAI 兼容端点 |

> **提示**：Doctor 默认使用 `minimax/MiniMax-M2.5-highspeed` 执行修复任务（速度快、成本低）。可在 opencode 配置中修改。

**验证安装：**

```bash
opencode --version
opencode run "echo hello"   # 应无报错返回结果
```

### 第三步：通知通道（可选）

Doctor 自动扫描 `~/.openclaw/openclaw.json` 中配置的通道，无需额外设置。在设置面板中启用/关闭即可。

| 通道 | 发送方式 | 配置来源 |
|---|---|---|
| **BlueBubbles** | HTTP API 调用你的 BB 服务器 | `channels.bluebubbles` 中的 `serverUrl`、`password`、`allowFrom` |
| **飞书 (Feishu)** | 直接调用飞书开放平台 API | `channels.feishu` 中的 `appId`、`appSecret` + `credentials/feishu-*-allowFrom.json` |
| **iMessage (原生)** | macOS AppleScript | `channels.*.allowFrom` 中的手机号 |

每个通道有独立的 **告警**（警告/严重事件）和 **报告**（每日健康摘要）开关。

#### 通知防刷机制

- 同类事件 **5 分钟冷却期**（同一 category 不重复发送）
- 全局 **每小时最多 6 条**通道消息
- 系统通知不受限制，始终发送

## 自动修复流程

```
检测到 Gateway 异常
        │
        ▼
  尝试 CLI 重启
  (openclaw gateway restart)
        │
   ┌────┴─────┐
   │ 成功     │ 失败
   │          ▼
   │    调用 opencode
   │    （关闭 stdin，非交互模式）
   │          │
   │    ┌─────┴─────┐
   │    │ 成功      │ 超时/卡住 (90s)
   │    │          ▼
   │    │    保存 session ID
   │    │    通过 --session 恢复
   │    │          │
   ▼    ▼          ▼
  通知用户      通知用户
  （通过通道）  （提升严重程度）
```

**关键设计：**
- **关闭 stdin** — `FileHandle.nullDevice` 防止 opencode 卡在交互提示
- **活动检测** — 90 秒无 stdout 输出则判定卡死，自动终止并重试
- **会话续接** — session ID 持久化到 `~/.openclaw/doctor-state/`，中断后可恢复
- **非交互 Prompt** — 自动注入 `[自动修复模式] 不要询问用户确认，直接执行最佳方案`

## 监控参数

在设置面板中可调：

| 检查项 | 默认间隔 | 可选范围 |
|---|---|---|
| Gateway 健康检查 | 15 秒 | 15 秒 – 2 分钟 |
| 配置文件校验 | 5 分钟 | 1 分钟 – 30 分钟 |
| 健康报告 | 24 小时 | 1 小时 – 24 小时 |

## 项目结构

```
Sources/OpenClawDoctor/
├── Models/
│   ├── HealthEvent.swift            # 事件类型与严重程度
│   └── HealthStatus.swift           # 聚合健康状态
├── Services/
│   ├── ChannelManager.swift         # 多通道检测与消息发送
│   ├── ConfigChecker.swift          # openclaw.json 校验与修复
│   ├── EnvironmentChecker.swift     # Node/opencode/API Key 检查
│   ├── GatewayChecker.swift         # 进程与 HTTP 健康监控
│   ├── HealthMonitor.swift          # 调度所有检查循环
│   ├── LaunchAgentManager.swift     # macOS 登录项管理
│   ├── Logger.swift                 # 文件日志
│   ├── Notifier.swift               # 系统通知 + 通道路由
│   ├── OpenCodeConfigManager.swift  # opencode 配置读写
│   ├── OpenCodeRunner.swift         # opencode CLI 封装（含重试）
│   └── ReportGenerator.swift        # 健康报告生成
├── Views/
│   ├── DesignSystem.swift           # 颜色与样式 Token
│   ├── EventLogView.swift           # 事件历史列表
│   ├── MainWindowView.swift         # 详情仪表盘窗口
│   ├── OnboardingView.swift         # 首次启动引导
│   ├── OpenCodeSetupView.swift      # opencode 安装与配置界面
│   ├── SettingsView.swift           # 偏好设置 + 通道选择
│   └── StatusPopover.swift          # 菜单栏弹出面板
└── OpenClawDoctorApp.swift          # 应用入口 (MenuBarExtra)
```

## 隐私与安全

- **无硬编码凭据** — 所有密钥在运行时从本地配置文件读取
- **无遥测** — 应用不会向任何服务器发送数据
- **无外部网络请求** — 仅与你自己配置的服务通信（BlueBubbles 服务器、飞书 API、本地 Gateway）

## 更新日志

### v1.0.1 (2026-03-10)

- **修复**: Gateway 重启通知现在能跨 Doctor 重启正常工作（PID 状态持久化到 `~/.openclaw/doctor-state/`）
- **修复**: 通道配置检测现在在发送前执行，避免 "no config" 错误
- **优化**: HTTP 超时从 15 秒增加到 30 秒，适配较慢的 BlueBubbles 服务器

## 许可证

MIT — 详见 [LICENSE](LICENSE)
