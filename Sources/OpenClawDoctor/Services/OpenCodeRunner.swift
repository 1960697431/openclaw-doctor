import Foundation

/// Errors from OpenCode execution
enum OpenCodeError: Error, LocalizedError {
    case timeout(sessionID: String?)
    case stalled(sessionID: String?)
    case processError(exitCode: Int32, stderr: String)
    case apiError(String)
    case noOutput
    case notInstalled
    case allRetriesFailed(lastError: String)

    var errorDescription: String? {
        switch self {
        case .timeout: return "opencode run timed out"
        case .stalled: return "opencode run stalled (no output activity)"
        case .processError(let code, let msg): return "opencode exit \(code): \(msg)"
        case .apiError(let msg): return "API error: \(msg)"
        case .noOutput: return "opencode returned no output"
        case .notInstalled: return "opencode binary not found"
        case .allRetriesFailed(let msg): return "All retries failed: \(msg)"
        }
    }

    /// Extract session ID for potential resume
    var recoverySessionID: String? {
        switch self {
        case .timeout(let sid), .stalled(let sid): return sid
        default: return nil
        }
    }
}

/// Result of an opencode run
struct OpenCodeResult {
    let text: String
    let sessionID: String?
    let tokensUsed: Int
}

/// Wraps `opencode run` CLI calls with timeout, stall detection, and session resume
actor OpenCodeRunner {

    static let shared = OpenCodeRunner()

    private let opencodePath: String
    private let defaultModel = "minimax/MiniMax-M2.5-highspeed"
    /// If no new stdout output for this duration, consider process stalled
    private let stallTimeout: TimeInterval = 90
    /// State directory for persisting session IDs across retries
    private let stateDir: String

    private init() {
        let possiblePaths = [
            "\(NSHomeDirectory())/.opencode/bin/opencode",
            "/usr/local/bin/opencode",
            "/opt/homebrew/bin/opencode"
        ]
        self.opencodePath = possiblePaths.first { FileManager.default.isExecutableFile(atPath: $0) }
            ?? "\(NSHomeDirectory())/.opencode/bin/opencode"
        self.stateDir = NSHomeDirectory() + "/.openclaw/doctor-state"
        try? FileManager.default.createDirectory(atPath: stateDir, withIntermediateDirectories: true)
    }

    // MARK: - Public API

    /// Run opencode with a prompt (single attempt)
    func run(
        prompt: String,
        model: String? = nil,
        timeout: TimeInterval = 120,
        workingDirectory: String? = nil,
        sessionID: String? = nil
    ) async throws -> OpenCodeResult {
        guard FileManager.default.isExecutableFile(atPath: opencodePath) else {
            throw OpenCodeError.notInstalled
        }

        let logger = DoctorLogger.shared
        let effectivePrompt = sessionID != nil ? prompt : injectNonInteractive(prompt)

        var args = ["run", "-m", model ?? defaultModel, "--format", "json"]
        if let sid = sessionID {
            args += ["--session", sid]
        }
        args.append(effectivePrompt)

        let process = Process()
        process.executableURL = URL(fileURLWithPath: opencodePath)
        process.arguments = args
        // Close stdin — prevent opencode from hanging on interactive prompts
        process.standardInput = FileHandle.nullDevice

        if let dir = workingDirectory {
            process.currentDirectoryURL = URL(fileURLWithPath: dir)
        }

        var env = ProcessInfo.processInfo.environment
        let homePath = NSHomeDirectory()
        let extraPaths = [
            "\(homePath)/.bun/bin",
            "\(homePath)/.opencode/bin",
            "\(homePath)/.local/bin",
            "/opt/homebrew/bin",
            "/usr/local/bin",
            "/usr/bin",
            "/bin"
        ]
        env["PATH"] = extraPaths.joined(separator: ":") + ":" + (env["PATH"] ?? "")
        process.environment = env

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        // Shared mutable state for activity monitoring
        let activityTracker = ActivityTracker()

        // Read stdout asynchronously to track activity
        let stdoutHandle = stdoutPipe.fileHandleForReading
        stdoutHandle.readabilityHandler = { handle in
            let chunk = handle.availableData
            if !chunk.isEmpty {
                activityTracker.append(chunk)
            }
        }

        try process.run()
        logger.log("opencode started (PID \(process.processIdentifier), timeout \(Int(timeout))s)")

        // Timeout watchdog
        let timeoutTask = Task {
            try await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
            if process.isRunning {
                logger.log("opencode hard timeout reached (\(Int(timeout))s), terminating", level: .warning)
                process.terminate()
            }
        }

        // Stall watchdog — kill if no output activity for stallTimeout
        let stallTask = Task {
            while !Task.isCancelled && process.isRunning {
                try? await Task.sleep(nanoseconds: 10_000_000_000) // check every 10s
                let idle = activityTracker.secondsSinceLastActivity()
                if idle > stallTimeout && process.isRunning {
                    logger.log("opencode stalled (no output for \(Int(idle))s), terminating", level: .warning)
                    process.terminate()
                    break
                }
            }
        }

        process.waitUntilExit()
        timeoutTask.cancel()
        stallTask.cancel()
        stdoutHandle.readabilityHandler = nil

        let stdoutData = activityTracker.allData()
        let stderrData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
        let stdout = String(data: stdoutData, encoding: .utf8) ?? ""
        let stderr = String(data: stderrData, encoding: .utf8) ?? ""

        // Extract session ID early for error recovery
        let extractedSID = extractSessionID(from: stdout)

        // Stall detection (terminated by our stall watchdog)
        let idleTime = activityTracker.secondsSinceLastActivity()
        if idleTime > stallTimeout && process.terminationReason == .uncaughtSignal {
            throw OpenCodeError.stalled(sessionID: extractedSID)
        }

        // Timeout detection (SIGTERM = 15)
        if process.terminationStatus == 15 || process.terminationReason == .uncaughtSignal {
            throw OpenCodeError.timeout(sessionID: extractedSID)
        }

        return try parseOutput(stdout, stderr: stderr, exitCode: process.terminationStatus)
    }

    /// Run with automatic retry and session resume on timeout/stall
    func runWithRetry(
        taskID: String,
        prompt: String,
        model: String? = nil,
        timeout: TimeInterval = 300,
        workingDirectory: String? = nil,
        maxRetries: Int = 1
    ) async throws -> OpenCodeResult {
        let logger = DoctorLogger.shared
        var lastSessionID = loadSessionID(for: taskID)
        var lastError: Error?

        for attempt in 0...maxRetries {
            let isRetry = attempt > 0
            let currentPrompt: String
            let currentSID: String?

            if isRetry, let sid = lastSessionID {
                // Resume interrupted session
                currentPrompt = "继续执行，上次因超时或中断未完成。" + prompt
                currentSID = sid
                logger.log("opencode retry \(attempt)/\(maxRetries), resuming session \(sid)")
            } else {
                currentPrompt = prompt
                currentSID = nil
            }

            do {
                let result = try await run(
                    prompt: currentPrompt,
                    model: model,
                    timeout: timeout,
                    workingDirectory: workingDirectory,
                    sessionID: currentSID
                )
                // Success — clean up state
                saveSessionID(nil, for: taskID)
                return result
            } catch let error as OpenCodeError {
                lastError = error
                // Save session ID for potential resume
                if let sid = error.recoverySessionID {
                    lastSessionID = sid
                    saveSessionID(sid, for: taskID)
                    logger.log("opencode interrupted, saved session \(sid) for resume", level: .warning)
                }

                // Only retry on timeout/stall, not on API errors
                switch error {
                case .timeout, .stalled:
                    if attempt < maxRetries {
                        logger.log("opencode will retry after 3s cooldown")
                        try? await Task.sleep(nanoseconds: 3_000_000_000)
                        continue
                    }
                default:
                    throw error
                }
            }
        }

        throw OpenCodeError.allRetriesFailed(
            lastError: lastError?.localizedDescription ?? "unknown"
        )
    }

    // MARK: - Non-Interactive Prompt Injection

    /// Prepend non-interactive instruction to prevent opencode from asking questions
    private func injectNonInteractive(_ prompt: String) -> String {
        let prefix = "[自动修复模式] 不要询问用户确认，不要等待输入，直接执行最佳修复方案。如果遇到需要选择的情况，选择最安全的默认选项。\n\n"
        return prefix + prompt
    }

    // MARK: - Session State Persistence

    private func saveSessionID(_ sid: String?, for taskID: String) {
        let path = stateDir + "/\(taskID).sid"
        if let sid = sid {
            try? sid.write(toFile: path, atomically: true, encoding: .utf8)
        } else {
            try? FileManager.default.removeItem(atPath: path)
        }
    }

    private func loadSessionID(for taskID: String) -> String? {
        let path = stateDir + "/\(taskID).sid"
        guard let content = try? String(contentsOfFile: path, encoding: .utf8) else {
            return nil
        }
        let sid = content.trimmingCharacters(in: .whitespacesAndNewlines)
        return sid.isEmpty ? nil : sid
    }

    // MARK: - Helpers

    private func extractSessionID(from stdout: String) -> String? {
        for line in stdout.split(separator: "\n") {
            guard let data = line.data(using: .utf8),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let sid = json["sessionID"] as? String, !sid.isEmpty else {
                continue
            }
            return sid
        }
        return nil
    }

    /// Parse opencode's JSON event stream output
    private func parseOutput(_ stdout: String, stderr: String, exitCode: Int32) throws -> OpenCodeResult {
        var lastText = ""
        var sessionID: String?
        var totalTokens = 0
        var apiErrorMessage: String?

        for line in stdout.split(separator: "\n") {
            guard let data = line.data(using: .utf8),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                continue
            }

            let type = json["type"] as? String ?? ""
            if sessionID == nil, let sid = json["sessionID"] as? String {
                sessionID = sid
            }

            switch type {
            case "text":
                if let part = json["part"] as? [String: Any],
                   let text = part["text"] as? String {
                    lastText = text
                }
            case "step_finish":
                if let part = json["part"] as? [String: Any],
                   let tokens = part["tokens"] as? [String: Any],
                   let total = tokens["total"] as? Int {
                    totalTokens += total
                }
            case "error":
                if let error = json["error"] as? [String: Any],
                   let errData = error["data"] as? [String: Any],
                   let msg = errData["message"] as? String {
                    apiErrorMessage = msg
                }
            default:
                break
            }
        }

        if let errMsg = apiErrorMessage {
            throw OpenCodeError.apiError(errMsg)
        }

        if exitCode != 0 {
            throw OpenCodeError.processError(exitCode: exitCode, stderr: stderr)
        }

        if lastText.isEmpty {
            throw OpenCodeError.noOutput
        }

        return OpenCodeResult(text: lastText, sessionID: sessionID, tokensUsed: totalTokens)
    }
}

// MARK: - Activity Tracker (thread-safe stdout monitor)

private final class ActivityTracker: @unchecked Sendable {
    private let lock = NSLock()
    private var buffer = Data()
    private var lastActivityTime = Date()

    func append(_ data: Data) {
        lock.lock()
        buffer.append(data)
        lastActivityTime = Date()
        lock.unlock()
    }

    func secondsSinceLastActivity() -> TimeInterval {
        lock.lock()
        let elapsed = Date().timeIntervalSince(lastActivityTime)
        lock.unlock()
        return elapsed
    }

    func allData() -> Data {
        lock.lock()
        let copy = buffer
        lock.unlock()
        return copy
    }
}
