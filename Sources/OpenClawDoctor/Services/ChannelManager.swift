import Foundation

/// Represents a detected messaging channel from openclaw.json
struct DetectedChannel: Identifiable, Codable, Equatable {
    let id: String          // e.g. "bluebubbles", "feishu", "imessage"
    let label: String       // Display name
    let type: ChannelType
    var enabled: Bool       // Whether it's enabled in openclaw.json
    var canSend: Bool       // Whether Doctor can send through it
    var detail: String      // e.g. "+861381XXXX078" or "Bot Name"

    enum ChannelType: String, Codable {
        case bluebubbles
        case feishu
        case imessageNative  // AppleScript-based
    }
}

// MARK: - Channel Configs (internal)

private struct BlueBubblesConfig {
    let serverUrl: String
    let password: String
    let phones: [String]   // "+86..." format
}

private struct FeishuConfig {
    let appId: String
    let appSecret: String
    let botName: String
    let openIds: [String]  // user open_ids from allowFrom credentials
}

/// Manages channel detection and message sending across all OpenClaw channels
actor ChannelManager {

    static let shared = ChannelManager()

    private let openclawDir: String
    private var channels: [DetectedChannel] = []
    private var bbConfig: BlueBubblesConfig?
    private var feishuCfg: FeishuConfig?
    private var imessagePhones: [String] = []

    /// Cached feishu tenant access token
    private var feishuToken: String?
    private var feishuTokenExpiry: Date?

    private init() {
        self.openclawDir = NSHomeDirectory() + "/.openclaw"
    }

    // MARK: - Detection

    /// Scan openclaw.json and credential files to detect all available channels
    @discardableResult
    func detectChannels() -> [DetectedChannel] {
        let log = DoctorLogger.shared
        var detected: [DetectedChannel] = []

        let configPath = openclawDir + "/openclaw.json"
        guard let data = FileManager.default.contents(atPath: configPath),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let chs = json["channels"] as? [String: Any] else {
            log.log("ChannelManager: cannot read openclaw.json channels", level: .warning)
            self.channels = detected
            return detected
        }

        // ── BlueBubbles ──
        if let bb = chs["bluebubbles"] as? [String: Any] {
            let isEnabled = bb["enabled"] as? Bool ?? false
            let serverUrl = (bb["serverUrl"] as? String ?? "").trimmingCharacters(in: .init(charactersIn: "/"))
            let password = bb["password"] as? String ?? ""

            // Collect phones from allowFrom (int or string) + credential file
            var phones = parsePhones(from: bb["allowFrom"])
            let credPhones = readAllowFromCredentials("bluebubbles-default-allowFrom.json")
            for p in credPhones where !phones.contains(p) { phones.append(p) }

            let canSend = isEnabled && !serverUrl.isEmpty && !password.isEmpty && !phones.isEmpty

            if canSend {
                bbConfig = BlueBubblesConfig(serverUrl: serverUrl, password: password, phones: phones)
            }

            detected.append(DetectedChannel(
                id: "bluebubbles",
                label: "iMessage (BlueBubbles)",
                type: .bluebubbles,
                enabled: isEnabled,
                canSend: canSend,
                detail: phones.first ?? ""
            ))
        }

        // ── Feishu ──
        if let feishu = chs["feishu"] as? [String: Any] {
            let isEnabled = feishu["enabled"] as? Bool ?? false
            let appId = feishu["appId"] as? String ?? ""
            let appSecret = feishu["appSecret"] as? String ?? ""

            var botName = ""
            if let accounts = feishu["accounts"] as? [String: Any],
               let main = accounts["main"] as? [String: Any],
               let name = main["botName"] as? String {
                botName = name
            }

            // Read user open_ids from credential files
            var openIds: [String] = []
            for credFile in ["feishu-allowFrom.json", "feishu-main-allowFrom.json"] {
                let ids = readFeishuAllowFrom(credFile)
                for id in ids where !openIds.contains(id) { openIds.append(id) }
            }

            let canSend = isEnabled && !appId.isEmpty && !appSecret.isEmpty && !openIds.isEmpty

            if canSend {
                feishuCfg = FeishuConfig(appId: appId, appSecret: appSecret, botName: botName, openIds: openIds)
            }

            detected.append(DetectedChannel(
                id: "feishu",
                label: "飞书 (Feishu)",
                type: .feishu,
                enabled: isEnabled,
                canSend: canSend,
                detail: botName.isEmpty ? "Feishu Bot" : botName
            ))
        }

        // ── Native iMessage (AppleScript, fallback) ──
        do {
            var phones: [String] = []
            if let imsg = chs["imessage"] as? [String: Any] {
                phones = parsePhones(from: imsg["allowFrom"])
            }
            // Fallback: use BlueBubbles phones if native iMessage has none
            if phones.isEmpty, let bb = chs["bluebubbles"] as? [String: Any] {
                phones = parsePhones(from: bb["allowFrom"])
            }
            if phones.isEmpty {
                let credPhones = readAllowFromCredentials("bluebubbles-default-allowFrom.json")
                phones = credPhones
            }
            imessagePhones = phones

            detected.append(DetectedChannel(
                id: "imessage",
                label: "iMessage (原生)",
                type: .imessageNative,
                enabled: !phones.isEmpty,
                canSend: !phones.isEmpty,
                detail: phones.first ?? ""
            ))
        }

        self.channels = detected
        log.log("ChannelManager: \(detected.count) channels — \(detected.map { "\($0.id)(\($0.canSend ? "ok" : "no"))" }.joined(separator: ", "))")
        return detected
    }

    /// Get all detected channels (auto-detect on first call)
    func getChannels() -> [DetectedChannel] {
        if channels.isEmpty { detectChannels() }
        return channels
    }

    // MARK: - Sending

    /// Send a message through a specific channel. Returns true on success.
    func send(message: String, via channelId: String) async -> Bool {
        // Ensure channels are detected before sending (re-detect if config is missing)
        if channels.isEmpty || (channelId == "bluebubbles" && bbConfig == nil) || (channelId == "feishu" && feishuCfg == nil) {
            detectChannels()
        }
        
        switch channelId {
        case "bluebubbles": return await sendViaBlueBubbles(message)
        case "feishu":      return await sendViaFeishu(message)
        case "imessage":    return sendViaAppleScript(message)
        default:
            DoctorLogger.shared.log("ChannelManager: unknown channel '\(channelId)'", level: .warning)
            return false
        }
    }

    /// Send through multiple channels. Returns true if at least one succeeds.
    func sendToChannels(message: String, channelIds: [String]) async -> Bool {
        var ok = false
        for cid in channelIds {
            if await send(message: message, via: cid) { ok = true }
        }
        return ok
    }

    // MARK: - BlueBubbles HTTP API

    private func sendViaBlueBubbles(_ message: String) async -> Bool {
        guard let cfg = bbConfig, let phone = cfg.phones.first else {
            DoctorLogger.shared.log("BB: no config", level: .warning)
            return false
        }

        let chatGuid = "iMessage;-;\(phone)"
        // URL-encode the password (may contain special chars like '=')
        let encodedPwd = cfg.password.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? cfg.password
        guard let url = URL(string: "\(cfg.serverUrl)/api/v1/message/text?password=\(encodedPwd)") else { return false }

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.timeoutInterval = 30

        let tempGuid = "temp-" + UUID().uuidString
        let body: [String: Any] = [
            "chatGuid": chatGuid,
            "message": message,
            "method": "apple-script",
            "tempGuid": tempGuid
        ]
        guard let bodyData = try? JSONSerialization.data(withJSONObject: body) else { return false }
        req.httpBody = bodyData

        do {
            let (_, resp) = try await URLSession.shared.data(for: req)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            if (200...299).contains(code) {
                DoctorLogger.shared.log("BB: sent to \(phone)")
                return true
            }
            DoctorLogger.shared.log("BB: HTTP \(code)", level: .warning)
            return false
        } catch {
            DoctorLogger.shared.log("BB: \(error.localizedDescription)", level: .warning)
            return false
        }
    }

    // MARK: - Feishu (Direct Lark API)

    private func sendViaFeishu(_ message: String) async -> Bool {
        guard let cfg = feishuCfg, let openId = cfg.openIds.first else {
            DoctorLogger.shared.log("Feishu: no config", level: .warning)
            return false
        }

        // 1. Get or refresh tenant_access_token
        guard let token = await getFeishuToken(cfg) else {
            DoctorLogger.shared.log("Feishu: cannot obtain token", level: .warning)
            return false
        }

        // 2. Send message
        guard let url = URL(string: "https://open.feishu.cn/open-apis/im/v1/messages?receive_id_type=open_id") else { return false }

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.timeoutInterval = 30

        // Escape message for JSON string inside JSON
        let escapedMsg = message
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: "\\n")

        let body: [String: Any] = [
            "receive_id": openId,
            "msg_type": "text",
            "content": "{\"text\":\"\(escapedMsg)\"}"
        ]

        guard let bodyData = try? JSONSerialization.data(withJSONObject: body) else { return false }
        req.httpBody = bodyData

        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            if (200...299).contains(code) {
                // Check lark API code
                if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let apiCode = json["code"] as? Int, apiCode == 0 {
                    DoctorLogger.shared.log("Feishu: sent to \(openId)")
                    return true
                }
            }
            let bodyStr = String(data: data, encoding: .utf8) ?? ""
            DoctorLogger.shared.log("Feishu: HTTP \(code) — \(bodyStr.prefix(200))", level: .warning)
            return false
        } catch {
            DoctorLogger.shared.log("Feishu: \(error.localizedDescription)", level: .warning)
            return false
        }
    }

    /// Get or refresh Feishu tenant_access_token (cached for 2h - 5min buffer)
    private func getFeishuToken(_ cfg: FeishuConfig) async -> String? {
        if let token = feishuToken, let expiry = feishuTokenExpiry, Date() < expiry {
            return token
        }

        guard let url = URL(string: "https://open.feishu.cn/open-apis/auth/v3/tenant_access_token/internal") else { return nil }

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        req.timeoutInterval = 10

        let body: [String: String] = ["app_id": cfg.appId, "app_secret": cfg.appSecret]
        guard let bodyData = try? JSONSerialization.data(withJSONObject: body) else { return nil }
        req.httpBody = bodyData

        do {
            let (data, _) = try await URLSession.shared.data(for: req)
            if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let code = json["code"] as? Int, code == 0,
               let token = json["tenant_access_token"] as? String,
               let expire = json["expire"] as? Int {
                feishuToken = token
                feishuTokenExpiry = Date().addingTimeInterval(Double(expire) - 300) // 5min buffer
                DoctorLogger.shared.log("Feishu: token refreshed, expires in \(expire)s")
                return token
            }
            return nil
        } catch {
            DoctorLogger.shared.log("Feishu: token error: \(error.localizedDescription)", level: .warning)
            return nil
        }
    }

    // MARK: - Native iMessage (AppleScript fallback)

    private func sendViaAppleScript(_ message: String) -> Bool {
        guard let phone = imessagePhones.first else {
            DoctorLogger.shared.log("iMessage: no phone", level: .warning)
            return false
        }

        let escaped = message
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")

        let script = """
        tell application "Messages"
            set targetService to 1st account whose service type = iMessage
            set targetBuddy to participant "\(phone)" of targetService
            send "\(escaped)" to targetBuddy
        end tell
        """

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        proc.arguments = ["-e", script]
        proc.standardOutput = FileHandle.nullDevice
        proc.standardError = FileHandle.nullDevice

        do {
            try proc.run()
            proc.waitUntilExit()
            if proc.terminationStatus == 0 {
                DoctorLogger.shared.log("iMessage: sent to \(phone)")
                return true
            }
            DoctorLogger.shared.log("iMessage: exit \(proc.terminationStatus)", level: .warning)
            return false
        } catch {
            DoctorLogger.shared.log("iMessage: \(error.localizedDescription)", level: .warning)
            return false
        }
    }

    // MARK: - Helpers

    /// Parse phone numbers from allowFrom (can be [Int] or [String])
    private func parsePhones(from value: Any?) -> [String] {
        var result: [String] = []
        if let ints = value as? [Int] {
            result = ints.map { "+\($0)" }
        } else if let strs = value as? [String] {
            result = strs.map { $0.hasPrefix("+") ? $0 : "+\($0)" }
        }
        return result
    }

    /// Read phone strings from a credential allowFrom file
    private func readAllowFromCredentials(_ filename: String) -> [String] {
        let path = openclawDir + "/credentials/" + filename
        guard let data = FileManager.default.contents(atPath: path),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = json["allowFrom"] as? [Any] else { return [] }
        return list.compactMap { item -> String? in
            if let s = item as? String { return s.hasPrefix("+") ? s : "+\(s)" }
            if let i = item as? Int { return "+\(i)" }
            return nil
        }
    }

    /// Read feishu open_ids from a credential allowFrom file
    private func readFeishuAllowFrom(_ filename: String) -> [String] {
        let path = openclawDir + "/credentials/" + filename
        guard let data = FileManager.default.contents(atPath: path),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = json["allowFrom"] as? [String] else { return [] }
        return list.filter { $0.hasPrefix("ou_") }
    }
}
