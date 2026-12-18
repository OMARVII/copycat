import Foundation
import Testing
@testable import SingleWorkspaceCore

@Suite("SingleWorkspaceCore — Smart Orca Signals, OAuth 2.1 Discovery, Teams/Outlook Noise Filters, Honest Outbox & SQLite")
struct CoreTests {

    @Test("Orca parser groups by project, strips noise, and only flags genuine questions/approvals as Needs reply")
    func orcaSmartAttentionAndTerminalCleaning() {
        let reposJSON = """
        {"ok":true,"result":{"repos":[
            {"id":"r1","displayName":"api-gateway","path":"/Users/dev/projects/api-gateway","addedAt":1794303718493},
            {"id":"r2","displayName":"web-dashboard","path":"/Users/dev/projects/web-dashboard","addedAt":1797591171800}
        ]}}
        """
        let projects = OrcaBridge.parseProjects(from: reposJSON)
        #expect(projects.count == 2)
        #expect(projects[0].name == "api-gateway")

        let terminalJSON = """
        {"ok":true,"result":{
            "terminals":[
                {"handle":"term_abc","tabId":"tab1","leafId":"leaf1","title":"Antigravity CLI · Working task","connected":true,"writable":true,"lastOutputAt":1797594794555},
                {"handle":"term_def","tabId":"tab2","leafId":"leaf2","title":"✳ PR Review Question","connected":true,"writable":true,"lastOutputAt":1797576381030},
                {"handle":"term_ghi","tabId":"tab3","leafId":"leaf3","title":"Cleanup finished","connected":true,"writable":true,"lastOutputAt":1797576381030}
            ],
            "visualLayouts":[
                {"worktreeId":"w1","root":{"type":"group","tabs":[
                    {"tabId":"tab1","title":"AUTH-42","panes":{"type":"terminal","handle":"term_abc","tabId":"tab1","leafId":"leaf1"}},
                    {"tabId":"tab2","title":"⚑ 1 needs you · Antigravity CLI · PR Review Question","panes":{"type":"terminal","handle":"term_def","tabId":"tab2","leafId":"leaf2"}},
                    {"tabId":"tab3","title":"Cleanup finished","panes":{"type":"terminal","handle":"term_ghi","tabId":"tab3","leafId":"leaf3"}}
                ]}}
            ]
        }}
        """
        let termIndex = OrcaBridge.parseTerminalIndex(from: terminalJSON)
        #expect(termIndex["tab1:leaf1"]?.tabTitle == "AUTH-42")

        let now = Date(timeIntervalSince1970: 1797594800)
        let worktrees: [[String: Any]] = [
            [
                "repoId": "r1",
                "repo": "api-gateway",
                "worktreeId": "w1",
                "displayName": "main",
                "branch": "refs/heads/main",
                "path": "/Users/dev/projects/api-gateway",
                "isArchived": false,
                // Worktree-level unread MUST NOT promote old/finished non-asking sibling tabs into Needs reply
                "unread": true,
                "agents": [
                    [
                        "paneKey": "tab1:leaf1",
                        "state": "working",
                        "agentType": "antigravity",
                        "prompt": "Fix OAuth refresh",
                        "toolName": "run_command",
                        "toolInput": "swift test",
                        "updatedAt": 1797594790000.0
                    ],
                    [
                        "paneKey": "tab2:leaf2",
                        "state": "done",
                        "agentType": "claude",
                        "prompt": "Check migration",
                        "lastAssistantMessage": "Checked `schema.sql` and [Vercel](https://vercel.com/deploy). Ready to merge — want me to push?",
                        "updatedAt": 1797594500000.0
                    ],
                    [
                        "paneKey": "tab3:leaf3",
                        "state": "done",
                        "agentType": "claude",
                        "prompt": "Check stray processes",
                        "lastAssistantMessage": "All clear — nothing was left running.",
                        "updatedAt": 1797594600000.0
                    ]
                ]
            ]
        ]

        let sessions = OrcaBridge.parseSessions(worktrees: worktrees, terminalIndex: termIndex, now: now)
        #expect(sessions.count == 3)

        // 1. Working session sorted first
        #expect(sessions[0].tabTitle == "AUTH-42")
        #expect(sessions[0].state == .working)
        #expect(sessions[0].replyState == .working)

        // 2. Finished agent asking a question -> Needs reply + clean markdown-free preview
        #expect(sessions[1].tabTitle == "PR Review Question")
        #expect(sessions[1].state == .waiting)
        #expect(sessions[1].replyState == .needsYourReply)
        #expect(!sessions[1].preview.contains("`"))
        #expect(!sessions[1].preview.contains("https://"))

        // 3. Finished non-asking "All clear" agent -> stays quiet `.done` (NEVER floods Needs reply!)
        #expect(sessions[2].tabTitle == "Cleanup finished")
        #expect(sessions[2].state == .done)
        #expect(sessions[2].replyState == .none)

        // Verify ANSI & ASCII divider wall cleaning in terminal tail
        let rawTail = [
            "────────────────────────",
            "\u{001B}[32m✔ Test passed\u{001B}[0m",
            "   ",
            "   ",
            "Press Ctrl+C to exit · 42% context left",
            "Next line"
        ]
        let cleanedTail = OrcaBridge.cleanTerminalTail(rawTail)
        #expect(cleanedTail == "✔ Test passed\n\nNext line")
    }

    @Test("Teams smart classifier distinguishes 1:1 DMs, small groups, large broadcast chats, mentions & youReplied")
    func teamsSmartGroupAndMentionRouting() {
        let myId = "user-jordan"
        let myEmail = "jordan@acme.example.com"
        let myName = "Jordan Lee"

        // Case 1: 1:1 DM where other person wrote last -> Needs reply
        let dmChat: [String: Any] = [
            "id": "19:dm-1",
            "chatType": "oneOnOne",
            "viewpoint": ["lastMessageReadDateTime": "2026-12-18T11:00:00Z"],
            "members": [
                ["userId": myId, "displayName": myName, "email": myEmail],
                ["userId": "user-maya", "displayName": "Maya Chen", "email": "maya@acme.example.com"]
            ]
        ]
        let dmMeta = M365MCPClient.extractChatMeta(chat: dmChat, myUserId: myId, myEmail: myEmail)
        let dmMsgs: [[String: Any]] = [
            ["id": "1", "from": ["user": ["id": "user-maya", "displayName": "Maya Chen"]], "createdDateTime": "2026-12-18T11:20:00Z", "readableText": "Are you free to review?"]
        ]
        let dmThread = M365MCPClient.buildTeamsThread(meta: dmMeta, rawMessages: dmMsgs, myUserId: myId, myDisplayName: myName)
        #expect(dmThread?.summary.bucket == .needsYou)
        #expect(dmThread?.summary.replyState == .needsYourReply)
        #expect(dmThread?.summary.recipientTarget == "maya@acme.example.com")

        // Case 2: Small group (4 people) where you replied last + trailing empty reaction -> Waiting (youReplied)
        let smallGroup: [String: Any] = [
            "id": "19:small-group",
            "chatType": "group",
            "topic": "Design Systems",
            "members": [
                ["userId": myId, "displayName": myName, "email": myEmail],
                ["userId": "u2", "displayName": "Alex Rivera", "email": "alex@acme.example.com"],
                ["userId": "u3", "displayName": "Sam Patel", "email": "sam@acme.example.com"],
                ["userId": "u4", "displayName": "Maya Chen", "email": "maya@acme.example.com"]
            ]
        ]
        let sgMeta = M365MCPClient.extractChatMeta(chat: smallGroup, myUserId: myId, myEmail: myEmail)
        let sgMsgs: [[String: Any]] = [
            ["id": "1", "from": ["user": ["id": "u2", "displayName": "Alex Rivera"]], "createdDateTime": "2026-12-18T11:40:00Z", "readableText": "Updated border tokens"],
            ["id": "2", "from": ["user": ["id": myId, "displayName": myName]], "createdDateTime": "2026-12-18T11:45:00Z", "readableText": "Looks great!"],
            ["id": "3", "from": ["user": ["id": "u2", "displayName": "Alex Rivera"]], "createdDateTime": "2026-12-18T11:46:00Z", "readableText": ""]
        ]
        let sgThread = M365MCPClient.buildTeamsThread(meta: sgMeta, rawMessages: sgMsgs, myUserId: myId, myDisplayName: myName)
        #expect(sgThread?.summary.bucket == .inProgress)
        #expect(sgThread?.summary.replyState == .youReplied)

        // Case 3: Large 10-person meeting chat WITHOUT mention -> Muted (prevents Inbox flood!)
        let largeMembers = [["userId": myId, "displayName": myName, "email": myEmail]]
            + (1...9).map { ["userId": "u\($0)", "displayName": "Member \($0)", "email": "m\($0)@acme.example.com"] }
        let largeChat: [String: Any] = [
            "id": "19:all-hands",
            "chatType": "meeting",
            "topic": "All Engineering Standup",
            "members": largeMembers
        ]
        let largeMeta = M365MCPClient.extractChatMeta(chat: largeChat, myUserId: myId, myEmail: myEmail)
        let passiveMsgs: [[String: Any]] = [
            ["id": "1", "from": ["user": ["id": "u1", "displayName": "Member 1"]], "createdDateTime": "2026-12-18T10:00:00Z", "readableText": "Slides uploaded to SharePoint."]
        ]
        let mutedLarge = M365MCPClient.buildTeamsThread(meta: largeMeta, rawMessages: passiveMsgs, myUserId: myId, myDisplayName: myName)
        #expect(mutedLarge?.summary.bucket == .hidden)
        #expect(mutedLarge?.summary.hiddenReason == "Meeting chat (10)")

        // Case 4: Same large meeting chat WITH explicit @Jordan mention -> surfaces to Needs reply!
        let mentionedMsgs: [[String: Any]] = [
            ["id": "2", "from": ["user": ["id": "u1", "displayName": "Member 1"]], "createdDateTime": "2026-12-18T10:05:00Z", "readableText": "@Jordan can you take the rollout check?"]
        ]
        let mentionedLarge = M365MCPClient.buildTeamsThread(meta: largeMeta, rawMessages: mentionedMsgs, myUserId: myId, myDisplayName: myName)
        #expect(mentionedLarge?.summary.bucket == .needsYou)
        #expect(mentionedLarge?.summary.replyState == .needsYourReply)
        #expect(mentionedLarge?.summary.whyBadge == "Mentioned")

        // Case 5: Pure 1:1 closing acknowledgment ("awesome!!" after you replied) -> calm Waiting, NOT Needs reply
        let ackMsgs: [[String: Any]] = [
            ["id": "10", "from": ["user": ["id": myId, "displayName": myName]], "createdDateTime": "2026-12-18T11:10:00Z", "readableText": "Shipped the fix!"],
            ["id": "11", "from": ["user": ["id": "user-maya", "displayName": "Maya Chen"]], "createdDateTime": "2026-12-18T11:12:00Z", "readableText": "awesome!!"]
        ]
        let ackThread = M365MCPClient.buildTeamsThread(meta: dmMeta, rawMessages: ackMsgs, myUserId: myId, myDisplayName: myName)
        #expect(ackThread?.summary.bucket == .inProgress)
        #expect(ackThread?.summary.whyBadge == "Acknowledged")
    }

    @Test("Outlook classifier mutes CI/newsletters/alerts and OAuth 2.1 RFC 8414 parser validates URLs")
    func outlookNoiseAndOAuthMetadataDiscovery() {
        let ciMail: [String: Any] = [
            "id": "m1",
            "subject": "[PR build succeeded] api-gateway",
            "bodyPreview": "Build passed",
            "isRead": false,
            "receivedDateTime": "2026-12-18T11:52:30Z",
            "from": ["emailAddress": ["name": "Azure DevOps", "address": "azuredevops@microsoft.com"]]
        ]
        #expect(M365MCPClient.buildOutlookThread(rawMail: ciMail, myEmail: "jordan@acme.example.com")?.summary.bucket == .hidden)

        let newsletterMail: [String: Any] = [
            "id": "m2",
            "subject": "Weekly digest",
            "bodyPreview": "New listings",
            "isRead": false,
            "receivedDateTime": "2026-12-18T11:50:00Z",
            "from": ["emailAddress": ["name": "Alerts", "address": "alerts@listings.example.com"]]
        ]
        #expect(M365MCPClient.buildOutlookThread(rawMail: newsletterMail, myEmail: "jordan@acme.example.com")?.summary.hiddenReason == "Newsletter / Alert")

        let humanMail: [String: Any] = [
            "id": "m3",
            "subject": "Architecture review notes",
            "bodyPreview": "Hi Jordan, quick check before tomorrow.",
            "isRead": false,
            "receivedDateTime": "2026-12-18T11:40:00Z",
            "from": ["emailAddress": ["name": "Alex Rivera", "address": "alex@acme.example.com"]]
        ]
        let humanThread = M365MCPClient.buildOutlookThread(rawMail: humanMail, myEmail: "jordan@acme.example.com")
        #expect(humanThread?.summary.bucket == .needsYou)
        #expect(humanThread?.summary.replyState == .needsYourReply)
        #expect(humanThread?.summary.senderName == "Alex Rivera")

        // Flat string `from` fallback + German calendar RSVP muting
        let flatRSVP: [String: Any] = [
            "id": "m4",
            "subject": "Angenommen: Weekly Sync",
            "bodyPreview": "",
            "isRead": false,
            "receivedDateTime": "2026-12-18T11:30:00Z",
            "from": "Maya Chen <maya@acme.example.com>"
        ]
        let rsvpThread = M365MCPClient.buildOutlookThread(rawMail: flatRSVP, myEmail: "jordan@acme.example.com")
        #expect(rsvpThread?.summary.senderName == "Maya Chen")
        #expect(rsvpThread?.summary.bucket == .hidden)
        #expect(rsvpThread?.summary.hiddenReason == "Calendar RSVP")

        // SmartLabelEngine local suggestions & Gmail-style auto-label rule matching
        let suggestions = SmartLabelEngine.suggestLabels(for: humanThread!.summary, existingFolders: [])
        #expect(suggestions.contains("Meetings"))
        let autoRule = FolderRule(folderId: "f-vip", matchKind: "sender", matchValue: "alex@acme.example.com", displayLabel: "Alex Rivera")
        #expect(SmartLabelEngine.matchFolderId(for: humanThread!.summary, rules: [autoRule]) == "f-vip")

        // RFC 8414 metadata parsing + endpoint scheme validation
        let metaJSON: [String: Any] = [
            "authorization_endpoint": "https://auth.example.com/oauth/authorize",
            "token_endpoint": "https://auth.example.com/oauth/token",
            "registration_endpoint": "https://auth.example.com/oauth/register",
            "scopes_supported": ["openid", "mcp"]
        ]
        let meta = M365MCPClient.parseOAuthMetadata(json: metaJSON)
        #expect(meta?.authorizationEndpoint.absoluteString == "https://auth.example.com/oauth/authorize")
        #expect(meta?.scope == "mcp")
        #expect(M365MCPClient.validateEndpointURL("https://mcp.example.com/mcp") != nil)
        #expect(M365MCPClient.validateEndpointURL("http://127.0.0.1:8787/mcp") != nil)
        #expect(M365MCPClient.validateEndpointURL("http://insecure.example.com/mcp") == nil)

        // Streamable HTTP SSE envelope parsing
        let sse = "event: message\ndata: {\"jsonrpc\":\"2.0\",\"id\":7,\"result\":{\"ok\":true}}\n\n"
        let env = M365MCPClient.parseMCPResponseEnvelope(data: Data(sse.utf8), expectedId: 7)
        #expect((env?["id"] as? Int) == 7)

        // Local MCP discovery parses both JSON (Claude/Cursor) and TOML (Codex) and prioritizes workspace chat MCPs
        let jsonConfig = """
        {"mcpServers":{
            "docs":{"url":"https://docs.example.com/mcp"},
            "acme-chat":{"url":"https://chat.acme.example.com/api/mcp"}
        }}
        """
        let parsedJSON = LocalMCPDiscovery.parseJSONConfig(data: Data(jsonConfig.utf8), sourceLabel: "Claude Code")
        #expect(parsedJSON.count == 2)
        #expect(parsedJSON.first(where: { $0.name == "acme-chat" })?.isLikelyWorkspaceChat == true)
        #expect(parsedJSON.first(where: { $0.name == "docs" })?.isLikelyWorkspaceChat == false)

        let tomlConfig = """
        [mcp_servers.company-chat]
        url = "https://chat.company.example.com/mcp"
        [mcp_servers.company-chat.http_headers]
        url = "https://ignored.example.com"
        """
        let parsedTOML = LocalMCPDiscovery.parseCodexTOML(text: tomlConfig, sourceLabel: "Codex")
        #expect(parsedTOML.count == 1)
        #expect(parsedTOML[0].name == "company-chat")
        #expect(parsedTOML[0].url == "https://chat.company.example.com/mcp")

        // Outlook HTML body cleaner strips <head>, <style>, comments, CAUTION banners, and decodes entities
        let rawHTML = """
        <html><head><style><!-- body { font-family: Arial; } --></style></head>
        <body>
        <div>CAUTION: Do not click links or open attachments unless you recognize the sender.</div>
        <p>Hi Jordan &#8212; can we ship the OAuth fix today&#63;</p>
        <ul><li>EU-West &lt; 90ms</li><li>Zero regressions &copy; 2026</li></ul>
        </body></html>
        """
        let cleanProse = M365MCPClient.stripHTML(rawHTML)
        #expect(!cleanProse.contains("font-family"))
        #expect(!cleanProse.contains("CAUTION:"))
        #expect(cleanProse.contains("Hi Jordan — can we ship the OAuth fix today?"))
        #expect(cleanProse.contains("• EU-West < 90ms"))
        #expect(cleanProse.contains("© 2026"))
    }

    @Test("Outbox 5-second undo cancels before delivery AND failed delivery never reports dispatched")
    func outboxUndoAndHonestFailure() async throws {
        let db = try LocalDatabase(path: ":memory:")
        let outbox = OutboxEngine(database: db, graceIntervalSeconds: 0.25)

        actor Counter {
            var calls = 0
            func inc() { calls += 1 }
            func value() -> Int { calls }
        }
        let deliveryCalls = Counter()

        let cancelledAction = try await outbox.enqueue(
            threadId: "t1",
            source: .teams,
            targetLabel: "Maya Chen",
            body: "Test",
            originalDraft: nil,
            performDelivery: { _ in
                await deliveryCalls.inc()
                return ExternalDeliveryResult(delivered: true, message: "Delivered")
            },
            onResult: { _, _ in }
        )
        #expect(await outbox.cancel(actionId: cancelledAction.id) == true)
        try await Task.sleep(nanoseconds: 350_000_000)
        #expect(await deliveryCalls.value() == 0)

        let fastOutbox = OutboxEngine(database: db, graceIntervalSeconds: 0.04)
        actor StatusBox {
            var status: OutboxAction.Status?
            func set(_ s: OutboxAction.Status) { status = s }
            func get() -> OutboxAction.Status? { status }
        }
        let box = StatusBox()

        let failedAction = try await fastOutbox.enqueue(
            threadId: "t2",
            source: .teams,
            targetLabel: "Platform Engineering",
            body: "Will not fake send",
            originalDraft: "Will not fake send",
            performDelivery: { _ in
                ExternalDeliveryResult(delivered: false, message: "Not signed in")
            },
            onResult: { action, _ in
                await box.set(action.status)
            }
        )
        try await Task.sleep(nanoseconds: 140_000_000)
        #expect(await box.get() == .failed)
        // Late Undo after dispatch starts MUST return false and pendingTasks MUST be drained (zero leak)
        #expect(await fastOutbox.cancel(actionId: failedAction.id) == false)
        #expect(await fastOutbox.pendingCount() == 0)
        let diffs = try await db.fetchStyleDiffs()
        #expect(diffs.isEmpty)
    }

    @Test("SQLite purges legacy demo data, isolates personal scope, and preserves user Done triage on batch sync")
    func sqliteDemoPurgeIsolationAndBatchSync() async throws {
        let db = try LocalDatabase(path: ":memory:")

        let legacyDemo = ThreadDetail(
            summary: InboxRowSummary(id: "demo-seed-1", source: .teams, scope: .work, bucket: .needsYou, priority: .urgent, isUnread: true, senderName: "Demo", title: "Fake", preview: "Fake", updatedAt: Date()),
            whereLabel: "Demo",
            messages: []
        )
        let realOrca = ThreadDetail(
            summary: InboxRowSummary(id: "orca-pane-live1", source: .orca, scope: .work, bucket: .needsYou, priority: .medium, isUnread: false, senderName: "Antigravity", projectName: "api-gateway", title: "AUTH-42", preview: "Ready", updatedAt: Date(timeIntervalSince1970: 1000)),
            whereLabel: "Orca",
            messages: []
        )
        try await db.upsertThreads([legacyDemo, realOrca], preserveUserBucket: false, pruneSource: nil)
        try await db.purgeLegacyDemoData()

        let remaining = try await db.fetchSummaries(includePersonal: false)
        #expect(remaining.count == 1)
        #expect(remaining[0].id == "orca-pane-live1")

        try await db.updateBucket(threadId: "orca-pane-live1", bucket: .closed)
        try await db.upsertThreads([realOrca], preserveUserBucket: true, pruneSource: .orca)
        let afterSync = try await db.fetchSummaries(includePersonal: false)
        #expect(afterSync.first?.bucket == .closed)

        let personalThread = ThreadDetail(
            summary: InboxRowSummary(id: "wa-real-1", source: .whatsapp, scope: .personal, bucket: .needsYou, priority: .low, isUnread: true, senderName: "Home", title: "Dinner", preview: "7pm", updatedAt: Date()),
            whereLabel: "WhatsApp",
            messages: []
        )
        try await db.upsertThread(personalThread)
        #expect((try await db.fetchSummaries(includePersonal: false)).count == 1)
        #expect((try await db.fetchSummaries(includePersonal: true)).count == 2)

        // Substring fallback search: mid-word "42" matches "AUTH-42" (work only unless includePersonal=true)
        let subHits = try await db.searchFTS(query: "42", includePersonal: false)
        #expect(subHits.count == 1)
        #expect(subHits[0].id == "orca-pane-live1")

        // Slack-style custom folders & stars survive subsequent background syncs and deleting a folder keeps threads safe
        let folder = InboxFolder(id: "f-launch", name: "Launch", colorName: "orange", sortOrder: 0)
        try await db.saveFolder(folder)
        try await db.assignFolder(threadId: "orca-pane-live1", folderId: folder.id)
        try await db.setStarred(threadId: "orca-pane-live1", isStarred: true)

        // Simulate background sync arriving with default folderId=nil, isStarred=false -> MUST preserve user's folder & star!
        try await db.upsertThreads([realOrca], preserveUserBucket: true, pruneSource: .orca)
        let synced = try await db.fetchThreadDetail(id: "orca-pane-live1")
        #expect(synced?.summary.folderId == "f-launch")
        #expect(synced?.summary.isStarred == true)

        try await db.renameFolder(id: "f-launch", name: "Q4 Launch", colorName: "blue")
        #expect((try await db.fetchFolders()).first?.name == "Q4 Launch")

        // Deleting folder clears folder_id on threads WITHOUT deleting the thread itself
        try await db.deleteFolder(id: "f-launch")
        #expect((try await db.fetchFolders()).isEmpty)
        let afterDelete = try await db.fetchThreadDetail(id: "orca-pane-live1")
        #expect(afterDelete != nil)
        #expect(afterDelete?.summary.folderId == nil)
    }

    @Test("TeamsMessageFormatter enforces clean HTML blank-line spacers and escapes special chars")
    func teamsHTMLFormatting() {
        let html = TeamsMessageFormatter.formatHTML("Line 1\n\nLine 2 & <check>", footerText: "Sent via Single Workspace")
        #expect(html == "<p>Line 1</p><p>&nbsp;</p><p>Line 2 &amp; &lt;check&gt;</p><p>&nbsp;</p><p><em>Sent via Single Workspace</em></p>")
    }
}
