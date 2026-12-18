import AppKit
import Darwin
import Foundation
import SingleWorkspaceCore
import SwiftUI

public struct ToastPayload: Identifiable, Equatable, Sendable {
    public let id = UUID()
    public let message: String
    public let isError: Bool
    public let undoActionId: String?
    public let undoBucketRestore: (threadId: String, previousBucket: InboxBucket)?

    public init(
        message: String,
        isError: Bool = false,
        undoActionId: String? = nil,
        undoBucketRestore: (threadId: String, previousBucket: InboxBucket)? = nil
    ) {
        self.message = message
        self.isError = isError
        self.undoActionId = undoActionId
        self.undoBucketRestore = undoBucketRestore
    }

    public static func == (lhs: ToastPayload, rhs: ToastPayload) -> Bool {
        lhs.id == rhs.id && lhs.message == rhs.message && lhs.isError == rhs.isError && lhs.undoActionId == rhs.undoActionId
    }
}

public struct KeyHUDPayload: Identifiable, Equatable, Sendable {
    public let id = UUID()
    public let keycap: String
    public let label: String
}

public enum OrcaAgentFilter: String, CaseIterable, Identifiable, Sendable {
    case active
    case needsReply
    case working
    case all

    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .active: "Active"
        case .needsReply: "Needs reply"
        case .working: "Working"
        case .all: "All"
        }
    }
}

public struct GroupedOrcaProject: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let sessions: [InboxRowSummary]

    public var workingCount: Int { sessions.filter { $0.agentState == .working }.count }
    public var needsReplyCount: Int { sessions.filter { $0.replyState == .needsYourReply }.count }
}

/// Reads exact physical memory footprint of this native macOS process via Mach kernel APIs.
public enum ProcessMemoryProbe {
    public static func physicalFootprintMB() -> Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size) / 4
        let kerr: kern_return_t = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        guard kerr == KERN_SUCCESS else { return 0 }
        return Double(info.phys_footprint) / (1024.0 * 1024.0)
    }
}

/// Fast, local-first @Observable coordinator backed by local Orca CLI + OAuth 2.1 M365 MCP + SQLite WAL.
/// Zero fake seed data, sub-millisecond LRU detail switching, diff-gated sync, and live auto-terminal inspection.
@MainActor
@Observable
public final class WorkspaceController {
    private static let onboardingCompletedKey = "sw.onboardingCompleted"

    // Core actors
    public let database: LocalDatabase
    public let orcaBridge: OrcaBridge
    public let m365MCP: M365MCPClient
    public let connectorRegistry: ConnectorRegistry
    public let outboxEngine: OutboxEngine

    // Navigation, Onboarding, Folders & Theme
    public var destination: SidebarDestination = .inbox
    public var inboxGroupingMode: InboxGroupingMode = .bySource
    public var sidebarCollapsed: Bool = false
    public var themeMode: ThemeMode = .light
    public var showOnboarding: Bool = false
    public var showShortcutsOverlay: Bool = false

    // Slack/Gmail-Style Labels, Auto-Remember Rules & Quick Picker
    public var folders: [InboxFolder] = []
    public var folderRules: [FolderRule] = []
    public var selectedFolderId: String? = nil
    public var starredOnlyFilter: Bool = false
    public var foldersSectionExpanded: Bool = true
    public var isCreatingFolderInline: Bool = false
    public var newFolderNameInput: String = ""
    public var quickLabelTargetRow: InboxRowSummary? = nil
    public var collapsedInboxSections: Set<String> = []

    // Inbox list state (lightweight row summaries only)
    public var activeBucket: InboxBucket = .needsYou
    public var activeSourceFilter: SourceKind? = nil
    public var activeScopeFilter: ConnectorScope? = nil
    public var rows: [InboxRowSummary] = []
    public var allWorkRows: [InboxRowSummary] = []
    public var selectedRowIndex: Int = 0
    public var openThreadId: String? = nil

    // Hydrated active thread state (instant swap from bounded LRU cache)
    public var activeThread: ThreadDetail? = nil
    public var draftText: String = ""
    public var outlookReplyAll: Bool = false
    public var composerExpanded: Bool = false
    public var agentReplyText: String = ""
    public var showRawTerminal: Bool = false
    public var isLoadingTerminal: Bool = false
    public var isSendingReply: Bool = false

    // Orca Project-Grouped & Dual View State
    public var orcaViewMode: OrcaViewMode = .agentChats
    public var orcaAgentFilter: OrcaAgentFilter = .active
    public var orcaProjects: [OrcaProjectGroup] = []
    public var orcaSessions: [InboxRowSummary] = []
    public var collapsedProjectNames: Set<String> = []
    public var selectedOrcaSessionId: String? = nil
    public var unifiedReplyTargetId: String? = nil
    public var unifiedComposerText: String = ""
    public var orcaRuntimeConnected: Bool = false
    public var orcaStatusNote: String = "Checking local Orca…"

    // Teams & Outlook MCP (OAuth 2.1, auto-discovers local Claude/Cursor/Codex/Antigravity MCP servers)
    public var mcpServerURLInput: String = ""
    public var discoveredMCPServers: [DiscoveredLocalMCPServer] = []
    public var m365Auth: M365AuthStatus = M365AuthStatus(
        signedIn: false,
        message: "Sign in to load live Teams chats and Outlook mail"
    )
    public var isSigningInM365: Bool = false
    public var isOAuthModalVisible: Bool = false
    public var pendingOAuthURL: URL? = nil
    public var isSyncing: Bool = false
    public var lastSyncedAt: Date? = nil

    // Command Palette (⌘K)
    public var isPaletteOpen: Bool = false
    public var paletteQuery: String = ""
    public var paletteResults: [InboxRowSummary] = []
    public var paletteSelectionIndex: Int = 0

    // Connections, Rules & Style Learning
    public var connectors: [ConnectorHealth] = []
    public var hasPersonalConnector: Bool = false
    public var triageRules: [TriageRule] = []
    public var styleDiffs: [StyleMemoryEntry] = []

    // Feedback (Toast + Keypress HUD)
    public var activeToast: ToastPayload? = nil
    public var keyHUD: KeyHUDPayload? = nil

    // Runtime Efficiency Telemetry (shown only in Settings, never cluttering sidebar)
    public var memoryFootprintMB: Double = 0
    public var dbStats: DatabaseStats = DatabaseStats(totalThreads: 0, ftsIndexedThreads: 0, dbFileBytes: 0, walFileBytes: 0)
    public var isWindowOccluded: Bool = false

    // Bounded in-memory LRU cache (max 40 ThreadDetails) for <0.5ms instant switching
    private var detailCache: [String: ThreadDetail] = [:]
    private var detailCacheOrder: [String] = []
    private let maxCachedThreads = 40

    // Per-thread unsent reply drafts so switching conversations never wipes half-typed replies
    private var unsentDrafts: [String: String] = [:]

    private var toastDismissTask: Task<Void, Never>?
    private var hudDismissTask: Task<Void, Never>?
    private var syncLoopTask: Task<Void, Never>?
    private var activeTerminalPollTask: Task<Void, Never>?
    private var signInTask: Task<Void, Never>?
    private var occlusionObserver: NSObjectProtocol?
    private let inMemoryMode: Bool

    public var currentUserDisplayName: String {
        if let name = m365Auth.userName, !name.isEmpty { return name }
        return "You"
    }

    public init(inMemory: Bool = false) {
        self.inMemoryMode = inMemory
        let db: LocalDatabase
        if inMemory {
            db = try! LocalDatabase(path: ":memory:")
        } else {
            db = (try? LocalDatabase()) ?? (try! LocalDatabase(path: ":memory:"))
        }
        self.database = db
        self.orcaBridge = OrcaBridge()
        self.m365MCP = M365MCPClient(autoDiscoverLocalMCP: !inMemory)
        self.connectorRegistry = ConnectorRegistry(database: db)
        self.outboxEngine = OutboxEngine(database: db, graceIntervalSeconds: 5.0)
    }

    public func bootstrap() async {
        if !inMemoryMode {
            try? await database.purgeLegacyDemoData()
        }
        discoveredMCPServers = await m365MCP.discoveredLocalServers()
        m365Auth = await m365MCP.authStatus()
        mcpServerURLInput = m365Auth.configuredURL
        await reloadAll()

        async let orcaTask: Void = syncOrcaLive(silent: true)
        async let m365Task: Void = syncM365(silent: true)
        _ = await (orcaTask, m365Task)

        // Show calm first-run onboarding ONLY for brand-new installs that haven't dismissed it yet
        if !inMemoryMode {
            let completed = UserDefaults.standard.bool(forKey: Self.onboardingCompletedKey)
            if !completed && !m365Auth.signedIn && !orcaRuntimeConnected {
                showOnboarding = true
            }
        }

        refreshTelemetry()
        startAdaptiveBackgroundSync()
        observeWindowOcclusion()
    }

    public func completeOnboarding() {
        UserDefaults.standard.set(true, forKey: Self.onboardingCompletedKey)
        withAnimation(DreamMotion.snappy) {
            showOnboarding = false
        }
    }

    public func reopenOnboarding() {
        withAnimation(DreamMotion.snappy) {
            showOnboarding = true
        }
    }

    public func stopBackgroundTasks() {
        syncLoopTask?.cancel()
        activeTerminalPollTask?.cancel()
        signInTask?.cancel()
        toastDismissTask?.cancel()
        hudDismissTask?.cancel()
        if let occlusionObserver {
            NotificationCenter.default.removeObserver(occlusionObserver)
        }
    }

    // MARK: - Bounded LRU Detail Cache

    private func cacheDetail(_ detail: ThreadDetail) {
        detailCache[detail.id] = detail
        detailCacheOrder.removeAll { $0 == detail.id }
        detailCacheOrder.append(detail.id)
        while detailCacheOrder.count > maxCachedThreads {
            let evicted = detailCacheOrder.removeFirst()
            detailCache.removeValue(forKey: evicted)
        }
    }

    private func invalidateDetailCache(id: String? = nil) {
        if let id {
            detailCache.removeValue(forKey: id)
            detailCacheOrder.removeAll { $0 == id }
        } else {
            detailCache.removeAll(keepingCapacity: false)
            detailCacheOrder.removeAll(keepingCapacity: false)
        }
    }

    // MARK: - Counts & Orca Project Grouping

    /// Inbox stays calm: includes all Teams & Outlook threads plus ONLY Orca sessions that actively need your reply, are blocked, or are working.
    private func isInboxEligible(_ row: InboxRowSummary) -> Bool {
        if row.source != .orca { return true }
        return row.agentState == .working || row.agentState == .blocked || row.replyState == .needsYourReply
    }

    public var inboxRowsPool: [InboxRowSummary] {
        allWorkRows.filter(isInboxEligible)
    }

    public var needsYouCount: Int {
        inboxRowsPool.filter { $0.bucket == .needsYou }.count
    }

    public var waitingCount: Int {
        inboxRowsPool.filter { $0.bucket == .inProgress }.count
    }

    public var hiddenCount: Int {
        inboxRowsPool.filter { $0.bucket == .hidden }.count
    }

    public var starredCount: Int {
        allWorkRows.filter { $0.isStarred }.count
    }

    public var activeFolder: InboxFolder? {
        guard let selectedFolderId else { return nil }
        return folders.first(where: { $0.id == selectedFolderId })
    }

    public func itemCount(forFolder folderId: String) -> Int {
        allWorkRows.filter { $0.folderId == folderId && $0.bucket != .closed && $0.bucket != .hidden }.count
    }

    public func folderName(for folderId: String?) -> String? {
        guard let folderId else { return nil }
        return folders.first(where: { $0.id == folderId })?.name
    }

    public func folder(for folderId: String?) -> InboxFolder? {
        guard let folderId else { return nil }
        return folders.first(where: { $0.id == folderId })
    }

    public func selectInboxRoot() {
        showOnboarding = false
        destination = .inbox
        selectedFolderId = nil
        starredOnlyFilter = false
        selectedRowIndex = 0
        closeThread()
        applyLocalFilter()
    }

    public func selectStarred() {
        showOnboarding = false
        destination = .inbox
        selectedFolderId = nil
        starredOnlyFilter = true
        selectedRowIndex = 0
        closeThread()
        applyLocalFilter()
    }

    public func selectFolder(_ folderId: String) {
        showOnboarding = false
        destination = .inbox
        selectedFolderId = folderId
        starredOnlyFilter = false
        selectedRowIndex = 0
        closeThread()
        applyLocalFilter()
    }

    @discardableResult
    public func createFolder(name: String, colorName: String? = nil) async -> InboxFolder? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let chosenColor = colorName ?? InboxFolder.paletteNames[(folders.count + 1) % InboxFolder.paletteNames.count]
        let folder = InboxFolder(name: trimmed, colorName: chosenColor, sortOrder: folders.count)
        try? await database.saveFolder(folder)
        isCreatingFolderInline = false
        newFolderNameInput = ""
        await reloadAll()
        showToast(ToastPayload(message: "Created folder \"\(trimmed)\""))
        return folder
    }

    public func renameFolder(id: String, name: String, colorName: String? = nil) async {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        try? await database.renameFolder(id: id, name: trimmed, colorName: colorName)
        await reloadAll()
    }

    public func updateFolderColor(id: String, colorName: String) async {
        guard let existing = folders.first(where: { $0.id == id }) else { return }
        try? await database.renameFolder(id: id, name: existing.name, colorName: colorName)
        await reloadAll()
    }

    public func deleteFolder(id: String) async {
        let name = folders.first(where: { $0.id == id })?.name ?? "folder"
        try? await database.deleteFolder(id: id)
        if selectedFolderId == id {
            selectedFolderId = nil
        }
        invalidateDetailCache()
        await reloadAll()
        showToast(ToastPayload(message: "Removed folder \"\(name)\" · threads kept in Inbox"))
    }

    public func assignThread(_ threadId: String, toFolder folderId: String?) async {
        try? await database.assignFolder(threadId: threadId, folderId: folderId)
        invalidateDetailCache(id: threadId)
        if let idx = allWorkRows.firstIndex(where: { $0.id == threadId }) {
            allWorkRows[idx].folderId = folderId
        }
        if openThreadId == threadId, let refreshed = try? await database.fetchThreadDetail(id: threadId) {
            cacheDetail(refreshed)
            activeThread = refreshed
        }
        applyLocalFilter()
        if let folderId, let fname = folderName(for: folderId) {
            showToast(ToastPayload(message: "Moved to \"\(fname)\""))
        } else {
            showToast(ToastPayload(message: "Removed from folder"))
        }
    }

    public func toggleStar(threadId: String? = nil) async {
        guard let id = threadId ?? openThreadId ?? rows[safe: selectedRowIndex]?.id,
              let idx = allWorkRows.firstIndex(where: { $0.id == id }) else { return }
        let nextVal = !allWorkRows[idx].isStarred
        try? await database.setStarred(threadId: id, isStarred: nextVal)
        invalidateDetailCache(id: id)
        allWorkRows[idx].isStarred = nextVal
        if openThreadId == id, let refreshed = try? await database.fetchThreadDetail(id: id) {
            cacheDetail(refreshed)
            activeThread = refreshed
        }
        applyLocalFilter()
        showKeyHUD("S", nextVal ? "Starred" : "Unstarred")
    }

    public var activeOrcaAttentionCount: Int {
        orcaSessions.filter { $0.agentState == .working || $0.agentState == .blocked || $0.replyState == .needsYourReply }.count
    }

    public var teamsNeedsReplyCount: Int {
        allWorkRows.filter { $0.source == .teams && $0.bucket == .needsYou }.count
    }

    public var outlookNeedsReplyCount: Int {
        allWorkRows.filter { $0.source == .outlook && $0.bucket == .needsYou }.count
    }

    /// Bucket counts scoped to the current destination (All Inbox vs Teams vs Outlook).
    public var activeDestinationPool: [InboxRowSummary] {
        switch destination {
        case .teams:
            return allWorkRows.filter { $0.source == .teams }
        case .outlook:
            return allWorkRows.filter { $0.source == .outlook }
        default:
            return inboxRowsPool
        }
    }

    public func bucketCount(_ bucket: InboxBucket) -> Int {
        activeDestinationPool.filter { $0.bucket == bucket }.count
    }

    public var isSplitChannelDestination: Bool {
        destination == .teams || destination == .outlook
    }

    public func selectTeamsView() {
        showOnboarding = false
        destination = .teams
        selectedFolderId = nil
        starredOnlyFilter = false
        activeSourceFilter = nil
        selectedRowIndex = 0
        closeThread()
        applyLocalFilter()
        ensureSplitSelection()
    }

    public func selectOutlookView() {
        showOnboarding = false
        destination = .outlook
        selectedFolderId = nil
        starredOnlyFilter = false
        activeSourceFilter = nil
        selectedRowIndex = 0
        closeThread()
        applyLocalFilter()
        ensureSplitSelection()
    }

    public func selectBucket(_ bucket: InboxBucket) {
        activeBucket = bucket
        selectedRowIndex = 0
        applyLocalFilter()
        if isSplitChannelDestination {
            ensureSplitSelection()
        }
    }

    public func ensureSplitSelection() {
        guard isSplitChannelDestination else { return }
        if let currentId = openThreadId, rows.contains(where: { $0.id == currentId }) {
            return
        }
        if let first = rows[safe: selectedRowIndex] ?? rows.first {
            Task { await openThread(id: first.id) }
        } else {
            closeThread()
        }
    }

    public func toggleInboxSectionCollapsed(_ key: String) {
        if collapsedInboxSections.contains(key) {
            collapsedInboxSections.remove(key)
        } else {
            collapsedInboxSections.insert(key)
        }
    }

    public func openQuickLabelPicker(for row: InboxRowSummary? = nil) {
        let target: InboxRowSummary? = row
            ?? activeThread?.summary
            ?? rows[safe: selectedRowIndex]
        guard let target else { return }
        quickLabelTargetRow = target
    }

    public func closeQuickLabelPicker() {
        quickLabelTargetRow = nil
    }

    public func applyQuickLabel(row: InboxRowSummary, folderId: String?, rememberRule: Bool) async {
        closeQuickLabelPicker()
        await assignThread(row.id, toFolder: folderId)

        guard rememberRule, let folderId, let candidate = SmartLabelEngine.recommendedRule(for: row) else {
            return
        }
        let rule = FolderRule(
            folderId: folderId,
            matchKind: candidate.matchKind,
            matchValue: candidate.matchValue,
            displayLabel: candidate.displayLabel
        )
        try? await database.saveFolderRule(rule)

        // Immediately backfill matching existing conversations (Gmail "Also apply to matching conversations")
        let updatedRules = (try? await database.fetchFolderRules()) ?? [rule]
        var backfilled = 0
        for item in allWorkRows where item.id != row.id && item.folderId == nil {
            if SmartLabelEngine.matchFolderId(for: item, rules: [rule]) == folderId {
                try? await database.assignFolder(threadId: item.id, folderId: folderId)
                backfilled += 1
            }
        }
        folderRules = updatedRules
        if backfilled > 0 {
            invalidateDetailCache()
            await reloadAll()
        }
        if let fname = folderName(for: folderId) {
            let extra = backfilled > 0 ? " (+\(backfilled) matching)" : ""
            showToast(ToastPayload(message: "Labeled \"\(fname)\"\(extra) · auto-labeling future \(candidate.displayLabel)"))
        }
    }

    public func createAndApplyQuickLabel(row: InboxRowSummary, name: String, rememberRule: Bool) async {
        guard let created = await createFolder(name: name) else { return }
        await applyQuickLabel(row: row, folderId: created.id, rememberRule: rememberRule)
    }

    public func deleteFolderRule(id: String) async {
        try? await database.deleteFolderRule(id: id)
        await reloadAll()
        showToast(ToastPayload(message: "Removed auto-label rule"))
    }

    public func countForSource(_ source: SourceKind) -> Int {
        inboxRowsPool.filter { $0.bucket == activeBucket && $0.source == source }.count
    }

    /// Filtered Orca sessions based on calm filter pill (`Active`, `Needs reply`, `Working`, `All`).
    public var filteredOrcaSessions: [InboxRowSummary] {
        let now = Date()
        return orcaSessions.filter { s in
            switch orcaAgentFilter {
            case .active:
                return s.agentState == .working
                    || s.agentState == .blocked
                    || s.replyState == .needsYourReply
                    || now.timeIntervalSince(s.updatedAt) < 12 * 3600
            case .needsReply:
                return s.replyState == .needsYourReply || s.agentState == .blocked
            case .working:
                return s.agentState == .working
            case .all:
                return true
            }
        }
    }

    /// Exact Orca sidebar project grouping.
    public var groupedOrcaProjects: [GroupedOrcaProject] {
        let sessions = filteredOrcaSessions
        var byProject: [String: [InboxRowSummary]] = [:]
        for s in sessions {
            let key = s.projectName ?? s.channelOrWorkspace ?? "Other"
            byProject[key, default: []].append(s)
        }

        var orderedNames: [String] = []
        var seen = Set<String>()
        for proj in orcaProjects {
            if byProject[proj.name] != nil {
                orderedNames.append(proj.name)
                seen.insert(proj.name)
            }
        }
        for key in byProject.keys.sorted() where !seen.contains(key) {
            orderedNames.append(key)
        }

        return orderedNames.compactMap { name in
            guard let list = byProject[name], !list.isEmpty else { return nil }
            let sorted = list.sorted { lhs, rhs in
                let lActive = (lhs.agentState == .working || lhs.agentState == .blocked) ? 2 : (lhs.replyState == .needsYourReply ? 1 : 0)
                let rActive = (rhs.agentState == .working || rhs.agentState == .blocked) ? 2 : (rhs.replyState == .needsYourReply ? 1 : 0)
                if lActive != rActive { return lActive > rActive }
                return lhs.updatedAt > rhs.updatedAt
            }
            return GroupedOrcaProject(id: name, name: name, sessions: sorted)
        }.sorted { lhs, rhs in
            let lHasActive = lhs.workingCount > 0 || lhs.needsReplyCount > 0
            let rHasActive = rhs.workingCount > 0 || rhs.needsReplyCount > 0
            if lHasActive != rHasActive { return lHasActive }
            let lMax = lhs.sessions.first?.updatedAt ?? .distantPast
            let rMax = rhs.sessions.first?.updatedAt ?? .distantPast
            return lMax > rMax
        }
    }

    public func setOrcaFilter(_ filter: OrcaAgentFilter) {
        orcaAgentFilter = filter
        // When browsing `All`, auto-collapse quiet idle projects so 30+ historical tabs stay calm and scannable
        if filter == .all {
            let groups = groupedOrcaProjects
            var quiet: Set<String> = []
            for (idx, group) in groups.enumerated() {
                if idx > 0 && group.workingCount == 0 && group.needsReplyCount == 0 {
                    quiet.insert(group.name)
                }
            }
            collapsedProjectNames = quiet
        } else {
            collapsedProjectNames.removeAll()
        }
        if let selected = selectedOrcaSessionId,
           !filteredOrcaSessions.contains(where: { $0.id == selected }) {
            selectedOrcaSessionId = filteredOrcaSessions.first?.id
        }
    }

    public func toggleProjectCollapsed(_ projectName: String) {
        if collapsedProjectNames.contains(projectName) {
            collapsedProjectNames.remove(projectName)
        } else {
            collapsedProjectNames.insert(projectName)
        }
    }

    // MARK: - Local-First Reload (<2ms SQLite read, diff-gated to prevent SwiftUI stutter)

    public func reloadAll() async {
        let includePersonal = await connectorRegistry.hasAnyPersonalConnectorEnabled()
        if hasPersonalConnector != includePersonal { hasPersonalConnector = includePersonal }

        let nextConnectors = await connectorRegistry.allHealth()
        if connectors != nextConnectors { connectors = nextConnectors }

        let fetchedAll = (try? await database.fetchSummaries(includePersonal: includePersonal)) ?? []
        if fetchedAll != allWorkRows {
            allWorkRows = fetchedAll
        }

        let nextOrca = fetchedAll.filter { $0.source == .orca }
        if nextOrca != orcaSessions {
            orcaSessions = nextOrca
        }

        if selectedOrcaSessionId == nil || !nextOrca.contains(where: { $0.id == selectedOrcaSessionId }) {
            selectedOrcaSessionId = filteredOrcaSessions.first?.id ?? nextOrca.first?.id
        }
        if unifiedReplyTargetId == nil || !nextOrca.contains(where: { $0.id == unifiedReplyTargetId }) {
            unifiedReplyTargetId = filteredOrcaSessions.first?.id ?? nextOrca.first?.id
        }

        let fetchedFolders = (try? await database.fetchFolders()) ?? []
        if fetchedFolders != folders { folders = fetchedFolders }
        if let selectedFolderId, !fetchedFolders.contains(where: { $0.id == selectedFolderId }) {
            self.selectedFolderId = nil
        }

        let fetchedFolderRules = (try? await database.fetchFolderRules()) ?? []
        if fetchedFolderRules != folderRules { folderRules = fetchedFolderRules }

        applyLocalFilter()

        let rules = (try? await database.fetchTriageRules()) ?? []
        if rules != triageRules { triageRules = rules }
        let diffs = (try? await database.fetchStyleDiffs()) ?? []
        if diffs != styleDiffs { styleDiffs = diffs }
    }

    public func applyLocalFilter() {
        let pool: [InboxRowSummary]
        if destination == .teams {
            pool = allWorkRows.filter { $0.source == .teams && $0.bucket == activeBucket }
        } else if destination == .outlook {
            pool = allWorkRows.filter { $0.source == .outlook && $0.bucket == activeBucket }
        } else if starredOnlyFilter {
            pool = allWorkRows.filter { $0.isStarred }
        } else if let selectedFolderId {
            pool = allWorkRows.filter { $0.folderId == selectedFolderId }
        } else {
            pool = inboxRowsPool.filter { $0.bucket == activeBucket }
        }

        let filtered = pool.filter { row in
            if destination == .inbox, let source = activeSourceFilter, row.source != source { return false }
            if let scope = activeScopeFilter, row.scope != scope { return false }
            return true
        }
        if filtered != rows {
            rows = filtered
        }
        if selectedRowIndex >= filtered.count {
            selectedRowIndex = max(0, filtered.count - 1)
        }
    }

    // MARK: - Sub-Millisecond Thread Hydration + Live Working-Agent Auto-Terminal

    private func saveCurrentUnsentDraft() {
        guard let prevId = openThreadId else { return }
        let isAgent = activeThread?.summary.source == .orca
        let current = isAgent ? agentReplyText : draftText
        if current.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            unsentDrafts.removeValue(forKey: prevId)
        } else {
            unsentDrafts[prevId] = current
        }
    }

    public func openThread(id: String) async {
        if openThreadId != id {
            saveCurrentUnsentDraft()
        }
        activeTerminalPollTask?.cancel()
        openThreadId = id
        composerExpanded = false
        outlookReplyAll = false
        agentReplyText = ""
        draftText = ""

        // 1. Instant <0.5ms swap from bounded RAM cache when warm
        if let cached = detailCache[id] {
            activeThread = cached
            restoreDraft(for: cached)
        }

        try? await database.markRead(threadId: id)
        guard let detail = try? await database.fetchThreadDetail(id: id) else { return }

        cacheDetail(detail)
        activeThread = detail
        if let idx = rows.firstIndex(where: { $0.id == id }) {
            selectedRowIndex = idx
        }
        restoreDraft(for: detail)

        if let idx = allWorkRows.firstIndex(where: { $0.id == id }), allWorkRows[idx].isUnread {
            allWorkRows[idx].isUnread = false
            applyLocalFilter()
        }

        // 2. For Orca sessions that are actively working OR have no assistant summary yet,
        //    auto-expand & stream cleaned terminal output so the right pane is NEVER a blank void!
        let hasAssistantReply = detail.messages.contains { !$0.isFromUser }
        let shouldAutoShowTerminal = detail.summary.source == .orca
            && detail.summary.orcaTerminalId != nil
            && (detail.summary.agentState == .working || !hasAssistantReply)
        showRawTerminal = shouldAutoShowTerminal

        if shouldAutoShowTerminal {
            Task { [weak self] in
                await self?.loadTerminalOutputIfNeeded(for: detail)
            }
            if detail.summary.agentState == .working {
                startLiveTerminalPolling(threadId: id, handle: detail.summary.orcaTerminalId!)
            }
        }

        // 3. Lazy background hydration of full Outlook body or latest Teams messages (never blocks UI!)
        if detail.summary.source == .outlook, let msgId = detail.summary.externalId, await m365MCP.isSignedIn() {
            Task { [weak self] in
                guard let self, let fullBody = try? await self.m365MCP.fetchFullMailBody(messageId: msgId), !fullBody.isEmpty else { return }
                if let firstMsgId = detail.messages.first?.id {
                    try? await self.database.updateMessageBody(messageId: firstMsgId, body: fullBody)
                }
                if let refreshed = try? await self.database.fetchThreadDetail(id: id) {
                    self.cacheDetail(refreshed)
                    if self.openThreadId == id { self.activeThread = refreshed }
                }
            }
        } else if detail.summary.source == .teams, let chatId = detail.summary.externalId, await m365MCP.isSignedIn() {
            Task { [weak self] in
                guard let self, let freshMsgs = try? await self.m365MCP.fetchLatestTeamsMessages(chatId: chatId, threadId: id), !freshMsgs.isEmpty else { return }
                try? await self.database.replaceMessages(threadId: id, messages: freshMsgs)
                if let refreshed = try? await self.database.fetchThreadDetail(id: id) {
                    self.cacheDetail(refreshed)
                    if self.openThreadId == id { self.activeThread = refreshed }
                }
            }
        }
    }

    private func startLiveTerminalPolling(threadId: String, handle: String) {
        activeTerminalPollTask?.cancel()
        activeTerminalPollTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 3_500_000_000)
                guard !Task.isCancelled, let self else { break }
                let shouldPoll = await MainActor.run {
                    self.openThreadId == threadId
                        && self.showRawTerminal
                        && !self.isWindowOccluded
                        && self.activeThread?.summary.agentState == .working
                }
                guard shouldPoll else { break }
                if let tail = await self.orcaBridge.readTerminal(handle: handle, limit: 80) {
                    let previousTail = await MainActor.run { self.activeThread?.rawTerminalTail }
                    if tail != previousTail {
                        try? await self.database.updateTerminalTail(threadId: threadId, tail: tail)
                        if let refreshed = try? await self.database.fetchThreadDetail(id: threadId) {
                            await MainActor.run {
                                self.cacheDetail(refreshed)
                                if self.openThreadId == threadId {
                                    self.activeThread = refreshed
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    public func loadTerminalOutputIfNeeded(for thread: ThreadDetail) async {
        guard let handle = thread.summary.orcaTerminalId, !handle.isEmpty else { return }
        isLoadingTerminal = true
        let tail = await orcaBridge.readTerminal(handle: handle, limit: 80)
        isLoadingTerminal = false
        if let tail {
            try? await database.updateTerminalTail(threadId: thread.id, tail: tail)
            if let refreshed = try? await database.fetchThreadDetail(id: thread.id) {
                cacheDetail(refreshed)
                if activeThread?.id == thread.id {
                    activeThread = refreshed
                }
            }
        }
    }

    private func restoreDraft(for detail: ThreadDetail) {
        if let saved = unsentDrafts[detail.id], !saved.isEmpty {
            if detail.summary.source == .orca {
                agentReplyText = saved
            } else {
                draftText = saved
            }
        } else if let drafted = detail.draftedReply, !drafted.isEmpty, detail.summary.source != .orca {
            draftText = drafted
        }
    }

    public func closeThread() {
        saveCurrentUnsentDraft()
        activeTerminalPollTask?.cancel()
        openThreadId = nil
        activeThread = nil
        draftText = ""
        agentReplyText = ""
        composerExpanded = false
    }

    public func stepThread(delta: Int) async {
        // Support crisp J/K / ↑↓ stepping in Agents view as well as Inbox
        if destination == .agents {
            await stepOrcaSession(delta: delta)
            return
        }
        guard !rows.isEmpty else { return }
        let next = max(0, min(rows.count - 1, selectedRowIndex + delta))
        selectedRowIndex = next
        if openThreadId != nil || isSplitChannelDestination {
            await openThread(id: rows[next].id)
        }
    }

    public func stepOrcaSession(delta: Int) async {
        let visibleList: [InboxRowSummary]
        if orcaViewMode == .agentChats {
            visibleList = groupedOrcaProjects.flatMap { group in
                collapsedProjectNames.contains(group.name) ? [] : group.sessions
            }
        } else {
            visibleList = filteredOrcaSessions
        }
        guard !visibleList.isEmpty else { return }

        let currentId = orcaViewMode == .agentChats ? selectedOrcaSessionId : unifiedReplyTargetId
        let currentIdx = visibleList.firstIndex(where: { $0.id == currentId }) ?? 0
        let nextIdx = max(0, min(visibleList.count - 1, currentIdx + delta))
        let nextSession = visibleList[nextIdx]

        if orcaViewMode == .agentChats {
            selectedOrcaSessionId = nextSession.id
            await openThread(id: nextSession.id)
        } else {
            unifiedReplyTargetId = nextSession.id
        }
    }

    // MARK: - Triage Actions (Done E, Later L, Promote, Undo Z)

    public func markDone(threadId: String? = nil) async {
        guard let id = threadId ?? openThreadId ?? rows[safe: selectedRowIndex]?.id,
              let current = allWorkRows.first(where: { $0.id == id }) else { return }

        let previousBucket = current.bucket
        try? await database.updateBucket(threadId: id, bucket: .closed, hiddenReason: nil)
        invalidateDetailCache(id: id)
        showKeyHUD("E", "Done")
        showToast(ToastPayload(message: "Marked done", undoBucketRestore: (id, previousBucket)))

        let wasOpen = openThreadId == id
        await reloadAll()
        if wasOpen {
            if (destination == .inbox || isSplitChannelDestination), let nextRow = rows[safe: selectedRowIndex] {
                await openThread(id: nextRow.id)
            } else if destination == .inbox || isSplitChannelDestination {
                closeThread()
            }
        }
    }

    public func snoozeLater(threadId: String? = nil) async {
        guard let id = threadId ?? openThreadId ?? rows[safe: selectedRowIndex]?.id,
              let current = allWorkRows.first(where: { $0.id == id }) else { return }

        let previousBucket = current.bucket
        try? await database.updateBucket(threadId: id, bucket: .hidden, hiddenReason: "Snoozed")
        invalidateDetailCache(id: id)
        showKeyHUD("L", "Muted / Later")
        showToast(ToastPayload(message: "Moved to Muted", undoBucketRestore: (id, previousBucket)))

        let wasOpen = openThreadId == id
        await reloadAll()
        if wasOpen {
            if isSplitChannelDestination, let nextRow = rows[safe: selectedRowIndex] {
                await openThread(id: nextRow.id)
            } else if destination == .inbox || isSplitChannelDestination {
                closeThread()
            }
        }
    }

    public func promoteToNeedsYou(threadId: String) async {
        try? await database.updateBucket(threadId: threadId, bucket: .needsYou, hiddenReason: nil, markRead: false)
        invalidateDetailCache(id: threadId)
        if let row = allWorkRows.first(where: { $0.id == threadId }) {
            let rule = TriageRule(
                note: "Messages from \(row.senderName) need reply.",
                matchKeyword: row.senderName.lowercased(),
                targetBucket: .needsYou
            )
            try? await database.saveTriageRule(rule)
        }
        showToast(ToastPayload(message: "Moved to Needs reply"))
        await reloadAll()
    }

    // MARK: - REAL External Delivery (Teams / Outlook via OAuth 2.1 MCP, Orca via `orca terminal send`)
    // Strict zero-fake-send rule: NEVER marks a message delivered unless the real API / CLI confirms it.

    public func sendHumanReply() async {
        guard let thread = activeThread else { return }
        let trimmed = draftText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        if thread.summary.source == .teams || thread.summary.source == .outlook {
            guard await m365MCP.isSignedIn() else {
                showToast(ToastPayload(message: "Sign in to Microsoft 365 in Connections to send", isError: true))
                return
            }
            guard let extId = thread.summary.externalId, !extId.isEmpty else {
                showToast(ToastPayload(message: "Missing external conversation ID — refresh sync first", isError: true))
                return
            }
        }

        let targetLabel = thread.summary.channelOrWorkspace ?? thread.summary.senderName
        let original = thread.draftedReply
        let threadSummary = thread.summary
        let useReplyAll = outlookReplyAll
        let mcp = self.m365MCP

        draftText = ""
        outlookReplyAll = false
        unsentDrafts.removeValue(forKey: thread.id)
        isSendingReply = true
        showKeyHUD("⌘↵", "Sending in 5s")

        if let action = try? await outboxEngine.enqueue(
            threadId: thread.id,
            source: thread.summary.source,
            targetLabel: targetLabel,
            body: trimmed,
            originalDraft: original,
            performDelivery: { _ in
                switch threadSummary.source {
                case .teams:
                    return await mcp.sendTeamsMessage(
                        chatId: threadSummary.externalId ?? "",
                        recipientType: threadSummary.recipientType ?? "chat",
                        recipientTarget: threadSummary.recipientTarget ?? targetLabel,
                        text: trimmed
                    )
                case .outlook:
                    return await mcp.replyToOutlookMail(
                        messageId: threadSummary.externalId ?? "",
                        comment: trimmed,
                        replyAll: useReplyAll
                    )
                default:
                    return ExternalDeliveryResult(delivered: false, message: "\(threadSummary.source.fullConnectorName) sending is not yet connected")
                }
            },
            onResult: { [weak self] _, result in
                await MainActor.run {
                    guard let self else { return }
                    self.isSendingReply = false
                    if result.delivered {
                        Task {
                            let sentMsg = MessageItem(
                                id: result.serverMessageId ?? "sent-\(UUID().uuidString)",
                                threadId: threadSummary.id,
                                authorName: "You",
                                isFromUser: true,
                                body: trimmed,
                                timestamp: Date()
                            )
                            try? await self.database.appendMessage(sentMsg, clearDraft: true)
                            try? await self.database.updateReplyState(
                                threadId: threadSummary.id,
                                replyState: .youReplied,
                                bucket: .inProgress,
                                preview: "You: \(trimmed)"
                            )
                            self.invalidateDetailCache(id: threadSummary.id)
                            if let refreshed = try? await self.database.fetchThreadDetail(id: threadSummary.id) {
                                self.cacheDetail(refreshed)
                                if self.openThreadId == threadSummary.id {
                                    self.activeThread = refreshed
                                }
                            }
                            await self.reloadAll()
                            self.showToast(ToastPayload(message: result.message))
                        }
                    } else {
                        if self.openThreadId == threadSummary.id && self.draftText.isEmpty {
                            self.draftText = trimmed
                        }
                        self.showToast(ToastPayload(message: "Not sent: \(result.message)", isError: true))
                    }
                }
            }
        ) {
            showToast(ToastPayload(
                message: "Sending to \(targetLabel) in 5s…",
                undoActionId: action.id
            ))
        }
    }

    public func sendAgentReply(threadId: String, text: String) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        guard let detail = try? await database.fetchThreadDetail(id: threadId) else { return }

        let sessionLabel = detail.summary.title
        agentReplyText = ""
        unifiedComposerText = ""
        unsentDrafts.removeValue(forKey: threadId)
        composerExpanded = false
        isSendingReply = true

        let result = await orcaBridge.sendReply(
            terminalHandle: detail.summary.orcaTerminalId,
            sessionName: sessionLabel,
            text: trimmed
        )
        isSendingReply = false

        if result.delivered {
            let userMsg = MessageItem(
                id: "msg-you-\(UUID().uuidString)",
                threadId: threadId,
                authorName: "You",
                isFromUser: true,
                body: trimmed,
                timestamp: Date()
            )
            try? await database.appendMessage(userMsg, clearDraft: false)
            try? await database.updateReplyState(
                threadId: threadId,
                replyState: .working,
                bucket: .inProgress,
                preview: "You: \(trimmed)"
            )
            invalidateDetailCache(id: threadId)
            showKeyHUD("⌘↵", "Sent to \(sessionLabel)")
            showToast(ToastPayload(message: result.message))

            if let refreshed = try? await database.fetchThreadDetail(id: threadId) {
                cacheDetail(refreshed)
                if openThreadId == threadId {
                    activeThread = refreshed
                    if let handle = refreshed.summary.orcaTerminalId {
                        showRawTerminal = true
                        startLiveTerminalPolling(threadId: threadId, handle: handle)
                    }
                }
            }
            await reloadAll()

            Task { [weak self] in
                try? await Task.sleep(nanoseconds: 2_500_000_000)
                await self?.syncOrcaLive(silent: true)
            }
        } else {
            agentReplyText = trimmed
            unifiedComposerText = trimmed
            showToast(ToastPayload(message: "Not sent: \(result.message)", isError: true))
        }
    }

    public func interruptAgent(threadId: String) async {
        guard let detail = activeThread?.id == threadId ? activeThread : (try? await database.fetchThreadDetail(id: threadId)) else {
            return
        }
        let result = await orcaBridge.interruptTerminal(
            terminalHandle: detail.summary.orcaTerminalId,
            sessionName: detail.summary.title
        )
        showToast(ToastPayload(message: result.message, isError: !result.delivered))
        if result.delivered {
            Task { [weak self] in
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                await self?.syncOrcaLive(silent: true)
                if let current = self?.activeThread, current.id == threadId {
                    await self?.loadTerminalOutputIfNeeded(for: current)
                }
            }
        }
    }

    public func undoLastAction() async {
        guard let toast = activeToast else { return }
        showKeyHUD("Z", "Undo")

        if let actionId = toast.undoActionId {
            let cancelled = await outboxEngine.cancel(actionId: actionId)
            isSendingReply = false
            showToast(ToastPayload(message: cancelled ? "Cancelled before sending" : "Already dispatched"))
            return
        }

        if let restore = toast.undoBucketRestore {
            try? await database.updateBucket(threadId: restore.threadId, bucket: restore.previousBucket, hiddenReason: nil, markRead: false)
            invalidateDetailCache(id: restore.threadId)
            activeToast = nil
            await reloadAll()
            showToast(ToastPayload(message: "Restored to \(restore.previousBucket.label)"))
        }
    }

    // MARK: - REAL Live Orca Discovery (`orca repo list`, `worktree ps`, `terminal list`)

    public func toggleOrcaViewMode() {
        withAnimation(DreamMotion.snappy) {
            orcaViewMode = (orcaViewMode == .agentChats) ? .unifiedFlow : .agentChats
        }
        showKeyHUD("⌘⇧O", orcaViewMode.label)
    }

    public func syncOrcaLive(silent: Bool = false) async {
        let snapshot = await orcaBridge.discoverLiveSnapshot()
        orcaRuntimeConnected = snapshot.runtimeRunning

        if snapshot.projects != orcaProjects {
            orcaProjects = snapshot.projects
        }

        if snapshot.runtimeRunning {
            let fRules = (try? await database.fetchFolderRules()) ?? []
            let threadDetails = applyFolderRules(fRules, to: snapshot.sessions.map(Self.makeThreadDetail(from:)))
            try? await database.upsertThreads(threadDetails, preserveUserBucket: true, pruneSource: .orca)
            // Refresh cached Orca entries cleanly
            for d in threadDetails {
                if detailCache[d.id] != nil {
                    detailCache.removeValue(forKey: d.id)
                }
            }

            let workingCount = snapshot.sessions.filter { $0.state == .working }.count
            let note = "\(snapshot.projects.count) projects · \(snapshot.sessions.count) live sessions" + (workingCount > 0 ? " (\(workingCount) working)" : "")
            orcaStatusNote = note

            await connectorRegistry.updateHealth(ConnectorHealth(
                source: .orca,
                enabled: true,
                state: .live,
                subtitle: note,
                lastSyncedAt: Date(),
                itemCount: snapshot.sessions.count
            ))
            lastSyncedAt = Date()
        } else {
            let note = snapshot.errorMessage ?? "Open Orca to sync live agents"
            orcaStatusNote = note
            await connectorRegistry.updateHealth(ConnectorHealth(
                source: .orca,
                enabled: snapshot.cliAvailable,
                state: .disconnected,
                subtitle: note,
                lastSyncedAt: nil,
                itemCount: 0
            ))
        }

        await reloadAll()
        if let openId = openThreadId, openId.hasPrefix("orca-pane-"),
           let refreshed = try? await database.fetchThreadDetail(id: openId),
           refreshed != activeThread {
            cacheDetail(refreshed)
            activeThread = refreshed
        }

        if !silent {
            showToast(ToastPayload(
                message: snapshot.runtimeRunning ? "Synced \(snapshot.sessions.count) Orca sessions" : orcaStatusNote,
                isError: !snapshot.runtimeRunning
            ))
        }
    }

    private static func makeThreadDetail(from s: DiscoveredOrcaSession) -> ThreadDetail {
        let bucket: InboxBucket
        switch s.state {
        case .working: bucket = .inProgress
        case .blocked, .waiting: bucket = .needsYou
        case .done, .later, .queued: bucket = .closed
        }

        let priority: ThreadPriority
        switch s.state {
        case .blocked: priority = .urgent
        case .working: priority = .high
        case .waiting: priority = .medium
        default: priority = .low
        }

        var msgs: [MessageItem] = []
        if let prompt = s.prompt, !prompt.isEmpty {
            msgs.append(MessageItem(
                id: "\(s.id)-prompt",
                threadId: s.id,
                authorName: "You",
                isFromUser: true,
                body: prompt,
                timestamp: s.lastActivityAt.addingTimeInterval(-1)
            ))
        }
        if let reply = s.lastAssistantMessage, !reply.isEmpty {
            msgs.append(MessageItem(
                id: "\(s.id)-reply",
                threadId: s.id,
                authorName: s.harness.displayName,
                isFromUser: false,
                isFromAgent: true,
                agentHarness: s.harness,
                body: reply,
                timestamp: s.lastActivityAt
            ))
        }

        let toolActivity: String? = (s.state == .working && s.toolName != nil)
            ? (s.toolInput.map { "\(s.toolName!): \($0.prefix(80))" } ?? s.toolName)
            : nil

        let whereLabel = "\(s.projectName) · \(s.branch ?? s.worktreeName) · \(s.harness.displayName)"

        return ThreadDetail(
            summary: InboxRowSummary(
                id: s.id,
                source: .orca,
                scope: .work,
                bucket: bucket,
                replyState: s.replyState,
                priority: priority,
                isUnread: s.isUnread,
                senderName: s.harness.displayName,
                channelOrWorkspace: s.projectName,
                projectName: s.projectName,
                title: s.tabTitle,
                preview: s.preview,
                whyBadge: s.state == .working ? "Working" : (s.replyState == .needsYourReply ? "Needs reply" : nil),
                agentHarness: s.harness,
                agentState: s.state,
                updatedAt: s.lastActivityAt,
                orcaWorkspaceId: s.worktreeId,
                orcaTerminalId: s.terminalHandle,
                branchName: s.branch,
                toolActivity: toolActivity
            ),
            whereLabel: whereLabel,
            statusCallout: toolActivity,
            messages: msgs
        )
    }

    public func openInOrca(terminalHandle: String?) async {
        let focused = await orcaBridge.focusTerminal(handle: terminalHandle)
        if !focused {
            showToast(ToastPayload(message: "Could not focus Orca tab", isError: true))
        }
    }

    // MARK: - REAL OAuth 2.1 MCP + Live Microsoft Teams & Outlook Sync

    public func selectDiscoveredMCPServer(_ server: DiscoveredLocalMCPServer) async {
        mcpServerURLInput = server.url
        _ = await saveMCPEndpointURL(server.url, serverName: server.name)
    }

    public func saveMCPEndpointURL(_ rawURL: String, serverName: String? = nil) async -> Bool {
        do {
            try await m365MCP.setEndpointURL(rawURL, serverName: serverName)
            m365Auth = await m365MCP.authStatus()
            mcpServerURLInput = m365Auth.configuredURL
            return true
        } catch {
            showToast(ToastPayload(message: error.localizedDescription, isError: true))
            return false
        }
    }

    public func signInM365() async {
        // Cancel any lingering attempt cleanly before starting a fresh OAuth handshake
        signInTask?.cancel()
        signInTask = nil

        let targetURL = mcpServerURLInput.trimmingCharacters(in: .whitespacesAndNewlines)
        if targetURL.isEmpty {
            destination = .connections
            showToast(ToastPayload(message: "Select or paste your MCP server URL first", isError: true))
            return
        }

        isSigningInM365 = true
        isOAuthModalVisible = true
        pendingOAuthURL = nil

        let task = Task { [weak self] in
            guard let self else { return }
            do {
                let profile = try await self.m365MCP.signIn(endpointURL: targetURL) { url in
                    Task { @MainActor [weak self] in
                        self?.pendingOAuthURL = url
                        NSWorkspace.shared.open(url)
                    }
                }
                guard !Task.isCancelled else { return }
                self.m365Auth = await self.m365MCP.authStatus()
                self.isSigningInM365 = false
                self.isOAuthModalVisible = false
                self.pendingOAuthURL = nil
                self.showToast(ToastPayload(message: "Signed in as \(profile.displayName) — syncing Teams & Outlook…"))
                await self.syncM365(silent: false)
            } catch is CancellationError {
                self.isSigningInM365 = false
                self.isOAuthModalVisible = false
                self.pendingOAuthURL = nil
            } catch {
                self.isSigningInM365 = false
                self.isOAuthModalVisible = false
                self.pendingOAuthURL = nil
                self.m365Auth = await self.m365MCP.authStatus()
                self.showToast(ToastPayload(message: error.localizedDescription, isError: true))
            }
        }
        signInTask = task
    }

    public func cancelSignInM365() {
        signInTask?.cancel()
        signInTask = nil
        isSigningInM365 = false
        isOAuthModalVisible = false
        pendingOAuthURL = nil
        showToast(ToastPayload(message: "Sign-in cancelled"))
    }

    public func copyPendingOAuthURL() {
        guard let url = pendingOAuthURL else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(url.absoluteString, forType: .string)
        showToast(ToastPayload(message: "Copied sign-in link — paste into your browser"))
    }

    public func reopenPendingOAuthURL() {
        guard let url = pendingOAuthURL else { return }
        NSWorkspace.shared.open(url)
    }

    public func signOutM365() async {
        await m365MCP.signOut()
        try? await database.purgeSource(.teams)
        try? await database.purgeSource(.outlook)
        invalidateDetailCache()
        m365Auth = await m365MCP.authStatus()
        await connectorRegistry.updateHealth(ConnectorHealth(
            source: .teams, enabled: false, state: .disconnected, subtitle: "Signed out"
        ))
        await connectorRegistry.updateHealth(ConnectorHealth(
            source: .outlook, enabled: false, state: .disconnected, subtitle: "Signed out"
        ))
        closeThread()
        await reloadAll()
        showToast(ToastPayload(message: "Signed out · local Microsoft 365 cache cleared"))
    }

    public func syncM365(silent: Bool = false) async {
        guard await m365MCP.isSignedIn() else {
            m365Auth = await m365MCP.authStatus()
            return
        }

        isSyncing = true
        do {
            let result = try await m365MCP.syncTeamsAndOutlook(chatLimit: 18, mailLimit: 25)
            m365Auth = await m365MCP.authStatus()

            let rules = (try? await database.fetchTriageRules()) ?? []
            let fRules = (try? await database.fetchFolderRules()) ?? []
            let teamsProcessed = applyFolderRules(fRules, to: applyRules(rules, to: result.teamsThreads))
            let outlookProcessed = applyFolderRules(fRules, to: applyRules(rules, to: result.outlookThreads))

            try? await database.upsertThreads(teamsProcessed, preserveUserBucket: true, pruneSource: .teams)
            try? await database.upsertThreads(outlookProcessed, preserveUserBucket: true, pruneSource: .outlook)
            invalidateDetailCache()

            let now = Date()
            lastSyncedAt = now
            await connectorRegistry.updateHealth(ConnectorHealth(
                source: .teams,
                enabled: true,
                state: .live,
                subtitle: "\(result.profile.email) · \(teamsProcessed.count) recent chats",
                lastSyncedAt: now,
                itemCount: teamsProcessed.count
            ))
            await connectorRegistry.updateHealth(ConnectorHealth(
                source: .outlook,
                enabled: true,
                state: .live,
                subtitle: "\(result.profile.email) · \(outlookProcessed.count) recent emails",
                lastSyncedAt: now,
                itemCount: outlookProcessed.count
            ))

            isSyncing = false
            await reloadAll()
            if !silent {
                showToast(ToastPayload(message: "Synced \(teamsProcessed.count) Teams chats & \(outlookProcessed.count) emails"))
            }
        } catch {
            isSyncing = false
            m365Auth = await m365MCP.authStatus()
            await connectorRegistry.updateHealth(ConnectorHealth(
                source: .teams, enabled: false, state: .stale, subtitle: error.localizedDescription
            ))
            await connectorRegistry.updateHealth(ConnectorHealth(
                source: .outlook, enabled: false, state: .stale, subtitle: error.localizedDescription
            ))
            await reloadAll()
            if !silent {
                showToast(ToastPayload(message: error.localizedDescription, isError: true))
            }
        }
    }

    public func syncAllNow() async {
        isSyncing = true
        async let o: Void = syncOrcaLive(silent: true)
        async let m: Void = syncM365(silent: true)
        _ = await (o, m)
        isSyncing = false
        showToast(ToastPayload(message: "Workspace synced"))
    }

    private func applyRules(_ rules: [TriageRule], to threads: [ThreadDetail]) -> [ThreadDetail] {
        guard !rules.isEmpty else { return threads }
        return threads.map { detail in
            let eval = TriageEngine.evaluateBucket(
                title: detail.summary.title,
                sender: detail.summary.senderName,
                preview: detail.summary.preview,
                defaultBucket: detail.summary.bucket,
                rules: rules
            )
            guard eval.matchedRule != nil, eval.bucket != detail.summary.bucket else { return detail }
            var s = detail.summary
            s.bucket = eval.bucket
            return ThreadDetail(
                summary: s,
                whereLabel: detail.whereLabel,
                statusCallout: detail.statusCallout,
                agentAskTitle: detail.agentAskTitle,
                agentAskBody: detail.agentAskBody,
                messages: detail.messages,
                steps: detail.steps,
                draftRecipientLabel: detail.draftRecipientLabel,
                draftedReply: detail.draftedReply,
                optionsPrompt: detail.optionsPrompt,
                options: detail.options,
                rawTerminalTail: detail.rawTerminalTail
            )
        }
    }

    private func applyFolderRules(_ rules: [FolderRule], to threads: [ThreadDetail]) -> [ThreadDetail] {
        guard !rules.isEmpty else { return threads }
        return threads.map { detail in
            guard detail.summary.folderId == nil,
                  let matchedId = SmartLabelEngine.matchFolderId(for: detail.summary, rules: rules) else {
                return detail
            }
            var s = detail.summary
            s.folderId = matchedId
            return ThreadDetail(
                summary: s,
                whereLabel: detail.whereLabel,
                statusCallout: detail.statusCallout,
                agentAskTitle: detail.agentAskTitle,
                agentAskBody: detail.agentAskBody,
                messages: detail.messages,
                steps: detail.steps,
                draftRecipientLabel: detail.draftRecipientLabel,
                draftedReply: detail.draftedReply,
                optionsPrompt: detail.optionsPrompt,
                options: detail.options,
                rawTerminalTail: detail.rawTerminalTail
            )
        }
    }

    // MARK: - Opt-In Personal Connectors (Zero Dummy Data)

    public func togglePersonalConnector(_ source: SourceKind) async {
        guard source.scope == .personal else { return }
        let currentlyEnabled = connectors.first(where: { $0.source == source })?.enabled ?? false
        if currentlyEnabled {
            _ = try? await connectorRegistry.disconnectPersonal(source, purgeCache: true)
            if activeSourceFilter == source { activeSourceFilter = nil }
            invalidateDetailCache()
            showToast(ToastPayload(message: "Disconnected \(source.fullConnectorName) · Keychain & cache cleared"))
        } else {
            _ = try? await connectorRegistry.connectPersonal(source)
            showToast(ToastPayload(message: "Enabled \(source.fullConnectorName) (Personal scope isolated)"))
        }
        await reloadAll()
    }

    // MARK: - Command Palette (⌘K)

    public func togglePalette() {
        withAnimation(DreamMotion.palette) {
            isPaletteOpen.toggle()
        }
        if isPaletteOpen {
            paletteQuery = ""
            paletteSelectionIndex = 0
            Task { await updatePaletteSearch() }
        }
    }

    public func closePalette() {
        withAnimation(DreamMotion.palette) {
            isPaletteOpen = false
        }
    }

    public func updatePaletteSearch() async {
        let hits = (try? await database.searchFTS(query: paletteQuery, includePersonal: hasPersonalConnector, limit: 8)) ?? []
        paletteResults = hits
        paletteSelectionIndex = 0
    }

    // MARK: - Triage Rules & Theme

    public func addTriageRule(note: String, keyword: String, bucket: InboxBucket) async {
        let cleanNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanKeyword = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanNote.isEmpty, !cleanKeyword.isEmpty else { return }
        try? await database.saveTriageRule(TriageRule(note: cleanNote, matchKeyword: cleanKeyword, targetBucket: bucket))
        await reloadAll()
        showToast(ToastPayload(message: "Saved triage rule"))
    }

    public func deleteTriageRule(id: String) async {
        try? await database.deleteTriageRule(id: id)
        await reloadAll()
    }

    public func toggleTheme() {
        withAnimation(DreamMotion.micro) {
            themeMode = (themeMode == .light) ? .dark : .light
        }
        showKeyHUD("⌘⇧D", "\(themeMode.label) theme")
    }

    // MARK: - Memory & WAL Maintenance

    public func refreshTelemetry() {
        memoryFootprintMB = ProcessMemoryProbe.physicalFootprintMB()
        Task { [weak self] in
            guard let self else { return }
            if let stats = try? await self.database.stats() {
                await MainActor.run { self.dbStats = stats }
            }
        }
    }

    public func trimMemoryAndCheckpoint() async {
        invalidateDetailCache()
        await database.checkpointWAL()
        if openThreadId == nil {
            activeThread = nil
        }
        refreshTelemetry()
        showToast(ToastPayload(message: "Checkpointed SQLite WAL & trimmed caches"))
    }

    // MARK: - Adaptive Low-Power Sync & Occlusion Awareness

    private func startAdaptiveBackgroundSync() {
        syncLoopTask?.cancel()
        syncLoopTask = Task { [weak self] in
            var tick = 0
            while !Task.isCancelled {
                let lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
                let occluded = await MainActor.run { self?.isWindowOccluded ?? false }
                let intervalSeconds: UInt64 = (occluded || lowPower) ? 45 : 12
                try? await Task.sleep(nanoseconds: intervalSeconds * 1_000_000_000)
                guard !Task.isCancelled else { break }
                tick += 1
                await self?.syncOrcaLive(silent: true)
                if tick % 5 == 0 {
                    await self?.syncM365(silent: true)
                }
            }
        }
    }

    private func observeWindowOcclusion() {
        occlusionObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didChangeOcclusionStateNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                let mainWindows = NSApp.windows.filter { $0.canBecomeMain }
                let anyVisible = mainWindows.isEmpty || mainWindows.contains { $0.occlusionState.contains(.visible) }
                let occluded = !anyVisible
                self.isWindowOccluded = occluded
                if occluded {
                    self.activeTerminalPollTask?.cancel()
                    if self.openThreadId == nil {
                        self.activeThread = nil
                        self.invalidateDetailCache()
                        await self.database.checkpointWAL()
                    }
                }
            }
        }
    }

    // MARK: - Visual Feedback Helpers

    public func showToast(_ payload: ToastPayload) {
        toastDismissTask?.cancel()
        withAnimation(DreamMotion.snappy) {
            activeToast = payload
        }
        let durationNs: UInt64 = payload.undoActionId != nil ? 5_100_000_000 : 3_600_000_000
        toastDismissTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: durationNs)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                withAnimation(DreamMotion.micro) {
                    if self?.activeToast?.id == payload.id {
                        self?.activeToast = nil
                    }
                }
            }
        }
    }

    public func showKeyHUD(_ key: String, _ label: String) {
        hudDismissTask?.cancel()
        let payload = KeyHUDPayload(keycap: key, label: label)
        withAnimation(DreamMotion.snappy) {
            keyHUD = payload
        }
        hudDismissTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 900_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                withAnimation(DreamMotion.micro) {
                    if self?.keyHUD?.id == payload.id {
                        self?.keyHUD = nil
                    }
                }
            }
        }
    }
}

public extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
