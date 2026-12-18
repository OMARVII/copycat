import Foundation

public struct DiscoveredOrcaSession: Identifiable, Equatable, Sendable {
    public let id: String
    public let projectId: String
    public let projectName: String
    public let worktreeId: String
    public let worktreeName: String
    public let path: String
    public let branch: String?
    public let paneKey: String?
    public let tabTitle: String
    public let harness: AgentHarness
    public let state: AgentRunState
    public let replyState: ReplyState
    public let isUnread: Bool
    public let terminalHandle: String?
    public let isWritable: Bool
    public let prompt: String?
    public let lastAssistantMessage: String?
    public let toolName: String?
    public let toolInput: String?
    public let preview: String
    public let lastActivityAt: Date

    public init(
        id: String,
        projectId: String,
        projectName: String,
        worktreeId: String,
        worktreeName: String,
        path: String,
        branch: String?,
        paneKey: String?,
        tabTitle: String,
        harness: AgentHarness,
        state: AgentRunState,
        replyState: ReplyState,
        isUnread: Bool,
        terminalHandle: String?,
        isWritable: Bool,
        prompt: String?,
        lastAssistantMessage: String?,
        toolName: String?,
        toolInput: String?,
        preview: String,
        lastActivityAt: Date
    ) {
        self.id = id
        self.projectId = projectId
        self.projectName = projectName
        self.worktreeId = worktreeId
        self.worktreeName = worktreeName
        self.path = path
        self.branch = branch
        self.paneKey = paneKey
        self.tabTitle = tabTitle
        self.harness = harness
        self.state = state
        self.replyState = replyState
        self.isUnread = isUnread
        self.terminalHandle = terminalHandle
        self.isWritable = isWritable
        self.prompt = prompt
        self.lastAssistantMessage = lastAssistantMessage
        self.toolName = toolName
        self.toolInput = toolInput
        self.preview = preview
        self.lastActivityAt = lastActivityAt
    }
}

public struct OrcaDiscoverySnapshot: Equatable, Sendable {
    public let cliAvailable: Bool
    public let runtimeRunning: Bool
    public let projects: [OrcaProjectGroup]
    public let sessions: [DiscoveredOrcaSession]
    public let errorMessage: String?

    public init(
        cliAvailable: Bool,
        runtimeRunning: Bool,
        projects: [OrcaProjectGroup],
        sessions: [DiscoveredOrcaSession],
        errorMessage: String? = nil
    ) {
        self.cliAvailable = cliAvailable
        self.runtimeRunning = runtimeRunning
        self.projects = projects
        self.sessions = sessions
        self.errorMessage = errorMessage
    }
}

/// Pure native Swift bridge to the running local Orca CLI (`orca`).
/// Queries `repo list`, `worktree ps`, `terminal list/read/send/switch` with zero idle sidecars.
/// Never fabricates dummy agents or fake send confirmations.
public actor OrcaBridge {
    private let cliCandidates: [String]
    private let commandTimeoutSeconds: Double

    public init(commandTimeoutSeconds: Double = 5.0) {
        var candidates: [String] = []
        if let envCmd = ProcessInfo.processInfo.environment["ORCA_CLI_COMMAND"], !envCmd.isEmpty {
            candidates.append(envCmd)
        }
        candidates.append(contentsOf: [
            "/usr/local/bin/orca",
            "/opt/homebrew/bin/orca",
            "/Applications/Orca.app/Contents/Resources/bin/orca",
            "/Applications/Orca.app/Contents/MacOS/orca"
        ])
        self.cliCandidates = candidates
        self.commandTimeoutSeconds = commandTimeoutSeconds
    }

    public func resolvedCLIPath() -> String? {
        let fm = FileManager.default
        for path in cliCandidates where fm.isExecutableFile(atPath: path) {
            return path
        }
        return nil
    }

    /// Concurrently queries Orca's live repos, worktree agents, and terminal handles.
    public func discoverLiveSnapshot() async -> OrcaDiscoverySnapshot {
        guard let cli = resolvedCLIPath() else {
            return OrcaDiscoverySnapshot(
                cliAvailable: false,
                runtimeRunning: false,
                projects: [],
                sessions: [],
                errorMessage: "Orca CLI not found. Install Orca to connect live coding agents."
            )
        }

        async let reposRes = runProcess(executable: cli, arguments: ["repo", "list", "--json"])
        async let psRes = runProcess(executable: cli, arguments: ["worktree", "ps", "--json"])
        async let termRes = runProcess(executable: cli, arguments: ["terminal", "list", "--json"])

        let (reposOut, psOut, termOut) = await (reposRes, psRes, termRes)

        guard let psJSON = Self.extractJSONObject(from: psOut.stdout),
              (psJSON["ok"] as? Bool) == true,
              let psResult = psJSON["result"] as? [String: Any] else {
            let errDetail = Self.extractErrorMessage(from: psOut.stdout) ?? "Orca app is not running"
            return OrcaDiscoverySnapshot(
                cliAvailable: true,
                runtimeRunning: false,
                projects: [],
                sessions: [],
                errorMessage: errDetail
            )
        }

        let projects = Self.parseProjects(from: reposOut.stdout)
        let terminalMeta = Self.parseTerminalIndex(from: termOut.stdout)
        let sessions = Self.parseSessions(
            worktrees: psResult["worktrees"] as? [[String: Any]] ?? [],
            terminalIndex: terminalMeta
        )

        return OrcaDiscoverySnapshot(
            cliAvailable: true,
            runtimeRunning: true,
            projects: projects,
            sessions: sessions,
            errorMessage: nil
        )
    }

    /// Reads bounded, cleaned terminal tail lines for an agent on demand (never called in bulk loops).
    public func readTerminal(handle: String, limit: Int = 80) async -> String? {
        guard let cli = resolvedCLIPath(), !handle.isEmpty else { return nil }
        let res = await runProcess(
            executable: cli,
            arguments: ["terminal", "read", "--terminal", handle, "--limit", "\(limit)", "--json"]
        )
        guard res.exitCode == 0,
              let json = Self.extractJSONObject(from: res.stdout),
              (json["ok"] as? Bool) == true,
              let result = json["result"] as? [String: Any],
              let terminal = result["terminal"] as? [String: Any],
              let tail = terminal["tail"] as? [String] else {
            return nil
        }
        let cleaned = Self.cleanTerminalTail(tail)
        return cleaned.isEmpty ? nil : cleaned
    }

    /// Sends a real message straight into the target live Orca terminal. Never fakes success.
    public func sendReply(terminalHandle: String?, sessionName: String, text: String) async -> ExternalDeliveryResult {
        guard let cli = resolvedCLIPath() else {
            return ExternalDeliveryResult(delivered: false, message: "Orca CLI not found on this Mac")
        }
        guard let handle = terminalHandle, !handle.isEmpty else {
            return ExternalDeliveryResult(delivered: false, message: "No live Orca terminal attached to \(sessionName)")
        }

        let res = await runProcess(
            executable: cli,
            arguments: ["terminal", "send", "--terminal", handle, "--text", text, "--enter", "--json"]
        )
        if res.exitCode == 0,
           let json = Self.extractJSONObject(from: res.stdout),
           (json["ok"] as? Bool) == true {
            return ExternalDeliveryResult(delivered: true, message: "Sent to \(sessionName) in Orca")
        }
        let err = Self.extractErrorMessage(from: res.stdout) ?? "Orca terminal did not accept input"
        return ExternalDeliveryResult(delivered: false, message: err)
    }

    /// Sends an interrupt signal (`⌃C`) to a running Orca agent terminal.
    public func interruptTerminal(terminalHandle: String?, sessionName: String) async -> ExternalDeliveryResult {
        guard let cli = resolvedCLIPath() else {
            return ExternalDeliveryResult(delivered: false, message: "Orca CLI not found on this Mac")
        }
        guard let handle = terminalHandle, !handle.isEmpty else {
            return ExternalDeliveryResult(delivered: false, message: "No live Orca terminal attached to \(sessionName)")
        }
        let res = await runProcess(
            executable: cli,
            arguments: ["terminal", "send", "--terminal", handle, "--interrupt", "--json"]
        )
        if res.exitCode == 0,
           let json = Self.extractJSONObject(from: res.stdout),
           (json["ok"] as? Bool) == true {
            return ExternalDeliveryResult(delivered: true, message: "Interrupted \(sessionName)")
        }
        let err = Self.extractErrorMessage(from: res.stdout) ?? "Could not interrupt \(sessionName)"
        return ExternalDeliveryResult(delivered: false, message: err)
    }

    /// Switches directly to the exact agent tab inside Orca.
    public func focusTerminal(handle: String?) async -> Bool {
        guard let cli = resolvedCLIPath() else { return false }
        if let handle, !handle.isEmpty {
            let res = await runProcess(executable: cli, arguments: ["terminal", "switch", "--terminal", handle, "--json"])
            if res.exitCode == 0,
               let json = Self.extractJSONObject(from: res.stdout),
               (json["ok"] as? Bool) == true {
                _ = await runProcess(executable: "/usr/bin/open", arguments: ["-a", "Orca"])
                return true
            }
        }
        let appURL = URL(fileURLWithPath: "/Applications/Orca.app")
        guard FileManager.default.fileExists(atPath: appURL.path) else { return false }
        let res = await runProcess(executable: "/usr/bin/open", arguments: ["-a", "Orca"])
        return res.exitCode == 0
    }

    // MARK: - Pure Parsers & Signal Classifiers (Unit-Testable Without Spawning Processes)

    public struct TerminalLookupEntry: Sendable {
        public let handle: String
        public let paneKey: String
        public let tabTitle: String?
        public let terminalTitle: String?
        public let writable: Bool
        public let connected: Bool
        public let lastOutputAt: Date?
    }

    public static func parseProjects(from stdout: String) -> [OrcaProjectGroup] {
        guard let json = extractJSONObject(from: stdout),
              let result = json["result"] as? [String: Any],
              let repos = result["repos"] as? [[String: Any]] else {
            return []
        }
        return repos.compactMap { repo in
            guard let id = repo["id"] as? String,
                  let name = repo["displayName"] as? String else { return nil }
            let path = (repo["path"] as? String) ?? ""
            let addedMs = (repo["addedAt"] as? Double) ?? 0
            return OrcaProjectGroup(
                id: id,
                name: name,
                path: path,
                addedAt: Date(timeIntervalSince1970: addedMs / 1000.0)
            )
        }
    }

    public static func parseTerminalIndex(from stdout: String) -> [String: TerminalLookupEntry] {
        guard let json = extractJSONObject(from: stdout),
              let result = json["result"] as? [String: Any] else {
            return [:]
        }

        var tabTitlesById: [String: String] = [:]
        let layouts = (result["visualLayouts"] as? [[String: Any]])
            ?? (result["worktreeLayouts"] as? [[String: Any]])
            ?? []
        for layout in layouts {
            if let root = layout["root"] as? [String: Any] {
                collectTabTitles(node: root, into: &tabTitlesById)
            }
        }

        var byPaneKey: [String: TerminalLookupEntry] = [:]
        if let terminals = result["terminals"] as? [[String: Any]] {
            for term in terminals {
                guard let handle = term["handle"] as? String,
                      let tabId = term["tabId"] as? String,
                      let leafId = term["leafId"] as? String else { continue }
                let paneKey = "\(tabId):\(leafId)"
                let termTitle = term["title"] as? String
                let customTabTitle = tabTitlesById[tabId]
                let writable = (term["writable"] as? Bool) ?? true
                let connected = (term["connected"] as? Bool) ?? true
                let lastOutMs = term["lastOutputAt"] as? Double
                byPaneKey[paneKey] = TerminalLookupEntry(
                    handle: handle,
                    paneKey: paneKey,
                    tabTitle: customTabTitle,
                    terminalTitle: termTitle,
                    writable: writable,
                    connected: connected,
                    lastOutputAt: lastOutMs.map { Date(timeIntervalSince1970: $0 / 1000.0) }
                )
            }
        }
        return byPaneKey
    }

    private static func collectTabTitles(node: [String: Any], into map: inout [String: String]) {
        if let tabs = node["tabs"] as? [[String: Any]] {
            for tab in tabs {
                if let tabId = tab["tabId"] as? String, let title = tab["title"] as? String, !title.isEmpty {
                    map[tabId] = title
                }
                if let panes = tab["panes"] as? [String: Any] {
                    collectTabTitles(node: panes, into: &map)
                }
            }
        }
        if let children = node["children"] as? [[String: Any]] {
            for child in children {
                collectTabTitles(node: child, into: &map)
            }
        }
        if let first = node["first"] as? [String: Any] {
            collectTabTitles(node: first, into: &map)
        }
        if let second = node["second"] as? [String: Any] {
            collectTabTitles(node: second, into: &map)
        }
    }

    /// Smart attention classifier: prevents completed/acknowledgment agents ("All clear", "Done.")
    /// from flooding the Inbox `Needs reply` tab while reliably surfacing genuine questions, approvals, or unread alerts.
    public static func assistantNeedsReply(_ message: String?) -> Bool {
        guard let raw = message?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return false
        }
        // Strip URLs before checking for `?` query strings
        let withoutURLs = raw.replacingOccurrences(of: "https?://\\S+", with: "", options: .regularExpression)
        if withoutURLs.contains("?") {
            return true
        }
        let lower = withoutURLs.lowercased()
        let actionPhrases = [
            "want me to",
            "should i",
            "would you like",
            "do you want",
            "ready to merge",
            "ready to push",
            "ready to send",
            "ready for your",
            "go-ahead",
            "waiting on your",
            "waiting for your",
            "need your input",
            "needs your approval",
            "please confirm",
            "please approve",
            "please review",
            "let me know",
            "your call",
            "which option",
            "which approach",
            "confirm before"
        ]
        return actionPhrases.contains { lower.contains($0) }
    }

    /// Strips ANSI codes, ASCII divider walls (`────`), and CLI status-bar chrome from raw terminal tail lines.
    public static func cleanTerminalTail(_ lines: [String]) -> String {
        let ansiPattern = "\u{001B}\\[[0-9;?]*[ -/]*[@-~]"
        let boxChars = CharacterSet(charactersIn: "─━═┌┐└┘├┤┬┴┼╭╮╰╯│┃┆┇┈┉┄┅-=~_ ")
        let chromeSnippets = [
            "press ctrl+c",
            "esc to interrupt",
            "? for shortcuts",
            "shift+tab to",
            "bypass permissions",
            "context left"
        ]

        var result: [String] = []
        var previousBlank = false

        for raw in lines {
            let noCR = raw.replacingOccurrences(of: "\r", with: "")
            let stripped = noCR.replacingOccurrences(of: ansiPattern, with: "", options: .regularExpression)
            let trimmed = stripped.trimmingCharacters(in: .whitespaces)

            if trimmed.isEmpty {
                if !previousBlank && !result.isEmpty {
                    result.append("")
                    previousBlank = true
                }
                continue
            }

            // Skip pure divider/box-border lines (`────────`, `┌────────┐`)
            if trimmed.unicodeScalars.allSatisfy({ boxChars.contains($0) }) {
                continue
            }

            // Skip noisy footer status lines
            let lower = trimmed.lowercased()
            if chromeSnippets.contains(where: { lower.contains($0) }) {
                continue
            }

            result.append(stripped.replacingOccurrences(of: "\\s+$", with: "", options: .regularExpression))
            previousBlank = false
        }

        while result.last == "" { result.removeLast() }
        return result.joined(separator: "\n")
    }

    public static func parseSessions(
        worktrees: [[String: Any]],
        terminalIndex: [String: TerminalLookupEntry],
        now: Date = Date()
    ) -> [DiscoveredOrcaSession] {
        var sessions: [DiscoveredOrcaSession] = []
        let recentWindowSeconds: TimeInterval = 24 * 3600

        for wt in worktrees {
            let isArchived = (wt["isArchived"] as? Bool) ?? false
            if isArchived { continue }

            let agents = wt["agents"] as? [[String: Any]] ?? []
            guard !agents.isEmpty else { continue }

            let repoId = (wt["repoId"] as? String) ?? "unknown"
            let repoName = (wt["repo"] as? String) ?? "Orca"
            let worktreeId = (wt["worktreeId"] as? String) ?? repoId
            let worktreeName = (wt["displayName"] as? String) ?? "main"
            let path = (wt["path"] as? String) ?? ""
            let rawBranch = wt["branch"] as? String
            let branch = rawBranch?
                .replacingOccurrences(of: "refs/heads/", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)

            for agent in agents {
                guard let paneKey = agent["paneKey"] as? String else { continue }
                let termEntry = terminalIndex[paneKey]
                let harness = AgentHarness.fromOrcaAgentType(agent["agentType"] as? String)
                let rawState = (agent["state"] as? String ?? "done").lowercased()
                let prompt = cleanText(agent["prompt"] as? String)
                let lastAssistant = cleanText(agent["lastAssistantMessage"] as? String)
                let toolName = cleanText(agent["toolName"] as? String)
                let toolInput = cleanText(agent["toolInput"] as? String)

                let updatedMs = (agent["updatedAt"] as? Double)
                    ?? (agent["stateStartedAt"] as? Double)
                    ?? (wt["lastActivityAt"] as? Double)
                    ?? (now.timeIntervalSince1970 * 1000.0)
                let updatedAt = Date(timeIntervalSince1970: updatedMs / 1000.0)
                let isRecent = now.timeIntervalSince(updatedAt) <= recentWindowSeconds

                let agentUnread = (agent["unread"] as? Bool) ?? false

                let runState: AgentRunState
                let replyState: ReplyState
                switch rawState {
                case "working", "running":
                    runState = .working
                    replyState = .working
                case "permission", "blocked", "needs_approval":
                    runState = .blocked
                    replyState = .needsYourReply
                default:
                    // Never broadcast worktree-level `unread` onto old sibling tabs in the same repo;
                    // only flag Needs reply when THIS agent is unread/recent AND genuinely asks for input.
                    if isRecent && (agentUnread || assistantNeedsReply(lastAssistant)) {
                        runState = .waiting
                        replyState = .needsYourReply
                    } else {
                        runState = .done
                        replyState = .none
                    }
                }

                let title = resolveSessionTitle(
                    customTabTitle: termEntry?.tabTitle,
                    terminalTitle: termEntry?.terminalTitle,
                    taskTitle: agent["taskTitle"] as? String,
                    displayName: agent["displayName"] as? String,
                    prompt: prompt,
                    lastAssistantMessage: lastAssistant,
                    fallbackWorktree: worktreeName
                )

                let preview: String
                if runState == .working, let toolName {
                    if let toolInput, !toolInput.isEmpty {
                        preview = "Running \(toolName): \(cleanPreviewText(toolInput, maxLength: 90))"
                    } else {
                        preview = "Running \(toolName)…"
                    }
                } else if let lastAssistant, !lastAssistant.isEmpty {
                    preview = cleanPreviewText(lastAssistant, maxLength: 140)
                } else if let prompt, !prompt.isEmpty {
                    preview = "You: \(cleanPreviewText(prompt, maxLength: 130))"
                } else {
                    preview = "\(harness.displayName) in \(worktreeName)"
                }

                let formattedPrompt = prompt.map { $0.count >= 198 ? ($0 + "…") : $0 }

                sessions.append(DiscoveredOrcaSession(
                    id: "orca-pane-\(paneKey)",
                    projectId: repoId,
                    projectName: repoName,
                    worktreeId: worktreeId,
                    worktreeName: worktreeName,
                    path: path,
                    branch: (branch?.isEmpty == false) ? branch : nil,
                    paneKey: paneKey,
                    tabTitle: title,
                    harness: harness,
                    state: runState,
                    replyState: replyState,
                    isUnread: agentUnread || (runState == .blocked),
                    terminalHandle: termEntry?.handle,
                    isWritable: termEntry?.writable ?? false,
                    prompt: formattedPrompt,
                    lastAssistantMessage: lastAssistant,
                    toolName: toolName,
                    toolInput: toolInput,
                    preview: preview,
                    lastActivityAt: updatedAt
                ))
            }
        }

        return sessions.sorted { lhs, rhs in
            let lhsRank = lhs.state == .working || lhs.state == .blocked ? 2 : (lhs.replyState == .needsYourReply ? 1 : 0)
            let rhsRank = rhs.state == .working || rhs.state == .blocked ? 2 : (rhs.replyState == .needsYourReply ? 1 : 0)
            if lhsRank != rhsRank { return lhsRank > rhsRank }
            return lhs.lastActivityAt > rhs.lastActivityAt
        }
    }

    public static func resolveSessionTitle(
        customTabTitle: String?,
        terminalTitle: String?,
        taskTitle: String?,
        displayName: String?,
        prompt: String?,
        lastAssistantMessage: String? = nil,
        fallbackWorktree: String
    ) -> String {
        let candidates = [taskTitle, displayName, customTabTitle, terminalTitle]
        for raw in candidates {
            guard let cleaned = cleanSessionTitle(raw), !cleaned.isEmpty else { continue }
            let lower = cleaned.lowercased()
            if lower.hasPrefix("terminal ") || lower == "zsh" || lower == "bash" || lower == "fish" { continue }
            return cleaned
        }
        if let prompt {
            let collapsed = cleanPreviewText(prompt, maxLength: 56)
            if collapsed.count >= 12 {
                return collapsed
            }
        }
        if let lastAssistantMessage {
            let collapsed = cleanPreviewText(lastAssistantMessage, maxLength: 56)
            if !collapsed.isEmpty { return collapsed }
        }
        return fallbackWorktree
    }

    private static func cleanSessionTitle(_ raw: String?) -> String? {
        guard var s = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { return nil }
        s = s.replacingOccurrences(of: "^⚑\\s*\\d+\\s*needs you\\s*·\\s*", with: "", options: .regularExpression)
        for prefix in ["Antigravity CLI · ", "Antigravity CLI - ", "✳ ", "● ", "• ", "Claude Code · "] {
            if s.hasPrefix(prefix) {
                s = String(s.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        // Strip unmatched trailing bracket artifacts (e.g. truncated markdown link titles like "Vercel]")
        if s.hasSuffix("]") && !s.contains("[") {
            s = String(s.dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return s.isEmpty ? nil : s
    }

    private static func cleanText(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// Strips markdown noise (backticks, bold markers, markdown links, bare URLs, stray brackets) for clean 1-line previews.
    public static func cleanPreviewText(_ text: String, maxLength: Int) -> String {
        var s = text
        // Convert markdown links `[label](url)` -> `label`
        s = s.replacingOccurrences(of: "\\[([^\\]]+)\\]\\([^)]+\\)", with: "$1", options: .regularExpression)
        // Remove bare long URLs
        s = s.replacingOccurrences(of: "https?://\\S+", with: "", options: .regularExpression)
        // Strip inline markdown tokens
        s = s
            .replacingOccurrences(of: "```", with: "")
            .replacingOccurrences(of: "`", with: "")
            .replacingOccurrences(of: "**", with: "")
            .replacingOccurrences(of: "### ", with: "")
            .replacingOccurrences(of: "## ", with: "")
            .replacingOccurrences(of: "# ", with: "")
        // Collapse whitespace
        var collapsed = s
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        // Strip unmatched trailing bracket fragments (e.g. from truncated markdown links)
        if collapsed.hasSuffix("]") && !collapsed.contains("[") {
            collapsed = String(collapsed.dropLast()).trimmingCharacters(in: .whitespaces)
        }
        if collapsed.count <= maxLength { return collapsed }
        return String(collapsed.prefix(maxLength - 1)).trimmingCharacters(in: .whitespaces) + "…"
    }

    public static func extractJSONObject(from output: String) -> [String: Any]? {
        guard let braceIdx = output.firstIndex(of: "{") else { return nil }
        let jsonSlice = String(output[braceIdx...])
        guard let data = jsonSlice.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        return obj
    }

    private static func extractErrorMessage(from output: String) -> String? {
        guard let json = extractJSONObject(from: output) else { return nil }
        if let err = json["error"] as? [String: Any], let msg = err["message"] as? String {
            return msg
        }
        if let msg = json["message"] as? String { return msg }
        return nil
    }

    private func runProcess(executable: String, arguments: [String]) async -> (exitCode: Int32, stdout: String) {
        let timeoutSeconds = self.commandTimeoutSeconds
        return await withCheckedContinuation { continuation in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: executable)
            process.arguments = arguments

            var env = ProcessInfo.processInfo.environment
            if env["PATH"] == nil {
                env["PATH"] = "/usr/local/bin:/opt/homebrew/bin:/usr/bin:/bin"
            }
            process.environment = env

            let outPipe = Pipe()
            process.standardOutput = outPipe
            process.standardError = FileHandle.nullDevice

            let box = ProcessResumeBox(continuation)

            let timer = DispatchSource.makeTimerSource(queue: DispatchQueue.global(qos: .utility))
            timer.schedule(deadline: .now() + timeoutSeconds)
            timer.setEventHandler {
                if process.isRunning {
                    process.terminate()
                }
                box.resumeOnce(code: -2, output: "")
            }
            timer.resume()

            do {
                try process.run()
                try? outPipe.fileHandleForWriting.close()
                // Drain stdout concurrently so >64 KB JSON outputs never block the kernel pipe buffer.
                DispatchQueue.global(qos: .utility).async {
                    let data = outPipe.fileHandleForReading.readDataToEndOfFile()
                    process.waitUntilExit()
                    timer.cancel()
                    let output = String(data: data, encoding: .utf8) ?? ""
                    box.resumeOnce(code: process.terminationStatus, output: output)
                }
            } catch {
                timer.cancel()
                box.resumeOnce(code: -1, output: "")
            }
        }
    }
}

private final class ProcessResumeBox: @unchecked Sendable {
    private let lock = NSLock()
    private var finished = false
    private let continuation: CheckedContinuation<(exitCode: Int32, stdout: String), Never>

    init(_ continuation: CheckedContinuation<(exitCode: Int32, stdout: String), Never>) {
        self.continuation = continuation
    }

    func resumeOnce(code: Int32, output: String) {
        lock.lock()
        guard !finished else {
            lock.unlock()
            return
        }
        finished = true
        lock.unlock()
        continuation.resume(returning: (code, output))
    }
}
