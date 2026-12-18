import AppKit
import SingleWorkspaceCore
import SwiftUI

struct NativeWindowChromeConfigurator: NSViewRepresentable {
    let surfaceColor: NSColor
    let isDark: Bool

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            apply(to: view.window)
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async {
            apply(to: nsView.window)
        }
    }

    private func apply(to window: NSWindow?) {
        guard let window else { return }
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.styleMask.insert(.fullSizeContentView)
        window.isMovableByWindowBackground = true
        window.backgroundColor = surfaceColor
        window.appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
    }
}

/// Calm Dream App Shell: quiet sidebar with Slack-style Inbox folders on `--app-surface`
/// wrapping the inset 12pt `--app-bg` canvas, plus Anthropic-style OAuth Sign-In modal and `?` Shortcuts sheet.
struct RootShellView: View {
    @Bindable var controller: WorkspaceController
    var enableLiveServices: Bool = true
    @State private var keyboardRouter = KeyboardRouter()
    @State private var dropTargetedFolderId: String? = nil
    @State private var renamingFolderId: String? = nil
    @State private var renameFolderDraft: String = ""
    @FocusState private var inlineFolderFocused: Bool
    @FocusState private var renameFolderFocused: Bool

    private var palette: DreamPalette {
        DreamPalette.forMode(controller.themeMode)
    }

    var body: some View {
        ZStack {
            HStack(spacing: 0) {
                sidebar
                mainInsetPanel
            }
            .padding(.top, 10)
            .padding(.trailing, 10)
            .padding(.bottom, 10)
            .background(palette.appSurface)

            if controller.isPaletteOpen {
                CommandPaletteView(controller: controller)
                    .transition(.opacity)
            }

            if controller.isOAuthModalVisible {
                OAuthSignInOverlay(controller: controller)
                    .transition(.opacity)
            }

            if let targetRow = controller.quickLabelTargetRow {
                QuickLabelOverlay(controller: controller, targetRow: targetRow)
                    .transition(.opacity)
            }

            if controller.showShortcutsOverlay {
                ShortcutsHelpOverlay(controller: controller)
                    .transition(.opacity)
            }

            if let toast = controller.activeToast {
                VStack {
                    Spacer()
                    toastPill(toast)
                        .padding(.bottom, 22)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            if let hud = controller.keyHUD {
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        HStack(spacing: 9) {
                            Text(hud.keycap)
                                .font(DreamFont.mono(12, weight: .medium))
                                .foregroundStyle(Color(hex: 0x16171B))
                                .padding(.horizontal, 7)
                                .frame(minWidth: 24)
                                .frame(height: 24)
                                .background(Color.white)
                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                            Text(hud.label)
                                .font(DreamFont.sans(12.5))
                                .foregroundStyle(.white)
                        }
                        .padding(.leading, 6)
                        .padding(.trailing, 12)
                        .padding(.vertical, 5)
                        .background(Color(hex: 0x16171B).opacity(0.90))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .padding(.trailing, 24)
                        .padding(.bottom, 24)
                    }
                }
                .allowsHitTesting(false)
                .transition(.opacity)
            }
        }
        .background(NativeWindowChromeConfigurator(surfaceColor: palette.windowSurfaceNSColor, isDark: palette.isDark))
        .environment(\.dream, palette)
        .preferredColorScheme(palette.isDark ? .dark : .light)
        .onAppear {
            if enableLiveServices {
                keyboardRouter.install(controller: controller)
            }
        }
        .onDisappear {
            if enableLiveServices {
                keyboardRouter.uninstall()
                controller.stopBackgroundTasks()
            }
        }
        .task {
            if enableLiveServices {
                await controller.bootstrap()
            }
        }
    }

    // MARK: - Calm Sidebar (196pt Expanded / 58pt Collapsed Rail)

    @ViewBuilder
    private var sidebar: some View {
        if controller.sidebarCollapsed {
            VStack(spacing: 6) {
                Spacer().frame(height: 24)
                CopycatMark(size: 22)
                    .padding(.bottom, 12)

                railIcon("magnifyingglass", active: false, hasDot: false, help: "Search (⌘K)") {
                    controller.togglePalette()
                }
                railIcon("tray", active: controller.destination == .inbox, hasDot: controller.needsYouCount > 0, help: "All Inbox (⌘1)") {
                    controller.selectInboxRoot()
                }
                railIcon("bubble.left.and.text.bubble.right", active: controller.destination == .teams, hasDot: controller.teamsNeedsReplyCount > 0, help: "Teams (⌘2)") {
                    controller.selectTeamsView()
                }
                railIcon("envelope", active: controller.destination == .outlook, hasDot: controller.outlookNeedsReplyCount > 0, help: "Outlook (⌘3)") {
                    controller.selectOutlookView()
                }
                railIcon("cpu", active: controller.destination == .agents, hasDot: controller.activeOrcaAttentionCount > 0, help: "Agents (⌘4)") {
                    controller.showOnboarding = false
                    controller.destination = .agents
                }
                railIcon("link", active: controller.destination == .connections, hasDot: !controller.m365Auth.signedIn, help: "Connections (⌘5)") {
                    controller.showOnboarding = false
                    controller.destination = .connections
                }

                Spacer()

                railIcon("sidebar.left", active: false, hasDot: false, help: "Expand sidebar") {
                    withAnimation(DreamMotion.snappy) { controller.sidebarCollapsed = false }
                }
                railIcon("slider.horizontal.3", active: controller.destination == .settings, hasDot: false, help: "Settings (⌘,)") {
                    controller.showOnboarding = false
                    controller.destination = .settings
                }
            }
            .frame(width: 58)
            .padding(.bottom, 4)
        } else {
            VStack(alignment: .leading, spacing: 2) {
                Spacer().frame(height: 24)

                HStack(spacing: 8) {
                    CopycatMark(size: 21)
                    Text("Copycat")
                        .font(DreamFont.sans(14, weight: .semibold))
                        .tracking(-0.2)
                        .foregroundStyle(palette.text)
                    Spacer()
                    Button {
                        withAnimation(DreamMotion.snappy) { controller.sidebarCollapsed = true }
                    } label: {
                        Image(systemName: "sidebar.left")
                            .font(.system(size: 13))
                            .foregroundStyle(palette.faint)
                    }
                    .buttonStyle(.plain)
                    .help("Collapse sidebar")
                }
                .frame(height: 30)
                .padding(.leading, 4)
                .padding(.bottom, 6)

                Button {
                    controller.togglePalette()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 12))
                            .foregroundStyle(palette.faint)
                        Text("Search")
                            .font(DreamFont.sans(13))
                            .foregroundStyle(palette.faint)
                        Spacer()
                        Text("⌘K")
                            .font(DreamFont.sans(11))
                            .foregroundStyle(palette.faint)
                    }
                    .padding(.horizontal, 8)
                    .frame(height: 28)
                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(palette.line, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .padding(.bottom, 10)

                // Structured channel homes + Gmail/Slack-style Labels
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 2) {
                        sidebarRow(
                            icon: "tray",
                            label: "All Inbox",
                            count: controller.needsYouCount,
                            active: !controller.showOnboarding
                                && controller.destination == .inbox
                                && controller.selectedFolderId == nil
                                && !controller.starredOnlyFilter
                        ) {
                            controller.selectInboxRoot()
                        }

                        sidebarRow(
                            icon: "bubble.left.and.text.bubble.right",
                            label: "Teams",
                            count: controller.teamsNeedsReplyCount,
                            active: !controller.showOnboarding && controller.destination == .teams
                        ) {
                            controller.selectTeamsView()
                        }

                        sidebarRow(
                            icon: "envelope",
                            label: "Outlook",
                            count: controller.outlookNeedsReplyCount,
                            active: !controller.showOnboarding && controller.destination == .outlook
                        ) {
                            controller.selectOutlookView()
                        }

                        sidebarRow(
                            icon: "cpu",
                            label: "Agents",
                            count: controller.activeOrcaAttentionCount,
                            active: !controller.showOnboarding && controller.destination == .agents
                        ) {
                            controller.showOnboarding = false
                            controller.destination = .agents
                        }

                        Divider()
                            .overlay(palette.lineSubtle)
                            .padding(.vertical, 6)
                            .padding(.horizontal, 6)

                        // Gmail/Slack-style Starred + Custom Labels/Folders
                        inboxFoldersSubtree

                        Divider()
                            .overlay(palette.lineSubtle)
                            .padding(.vertical, 6)
                            .padding(.horizontal, 6)

                        sidebarRow(
                            icon: "link",
                            label: "Connections",
                            count: nil,
                            active: !controller.showOnboarding && controller.destination == .connections
                        ) {
                            controller.showOnboarding = false
                            controller.destination = .connections
                        }
                    }
                }

                Spacer(minLength: 8)

                HStack(spacing: 4) {
                    sidebarRow(
                        icon: "slider.horizontal.3",
                        label: "Settings",
                        count: nil,
                        active: !controller.showOnboarding && controller.destination == .settings
                    ) {
                        controller.showOnboarding = false
                        controller.destination = .settings
                    }

                    Button {
                        controller.showShortcutsOverlay.toggle()
                    } label: {
                        Image(systemName: "keyboard")
                            .font(.system(size: 11.5))
                            .foregroundStyle(palette.faint)
                            .frame(width: 26, height: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Keyboard shortcuts (?)")

                    Button {
                        controller.toggleTheme()
                    } label: {
                        Image(systemName: palette.isDark ? "sun.max" : "moon")
                            .font(.system(size: 12))
                            .foregroundStyle(palette.faint)
                            .frame(width: 26, height: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Toggle Light / Dark (⌘⇧D)")
                }
            }
            .padding(.leading, 12)
            .padding(.trailing, 10)
            .padding(.bottom, 4)
            .frame(width: 196)
        }
    }

    // MARK: - Slack-Style Nested Inbox Folders & Starred

    private var inboxFoldersSubtree: some View {
        VStack(alignment: .leading, spacing: 1) {
            if controller.starredCount > 0 || controller.starredOnlyFilter {
                let active = !controller.showOnboarding && controller.destination == .inbox && controller.starredOnlyFilter
                Button {
                    controller.selectStarred()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "star.fill")
                            .font(.system(size: 10.5))
                            .foregroundStyle(Color(hex: 0xD99018))
                            .frame(width: 14)
                        Text("Starred")
                            .font(DreamFont.sans(12.5, weight: active ? .medium : .regular))
                            .foregroundStyle(active ? palette.text : palette.dim)
                            .lineLimit(1)
                        Spacer()
                        if controller.starredCount > 0 {
                            Text("\(controller.starredCount)")
                                .font(DreamFont.sans(11))
                                .monospacedDigit()
                                .foregroundStyle(palette.faint)
                        }
                    }
                    .padding(.leading, 20)
                    .padding(.trailing, 8)
                    .frame(height: 26)
                    .background(active ? palette.sidebarActive : Color.clear)
                    .clipShape(RoundedRectangle(cornerRadius: 6.5, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            // Collapsible FOLDERS header + inline `+` button
            HStack(spacing: 4) {
                Button {
                    withAnimation(DreamMotion.snappy) {
                        controller.foldersSectionExpanded.toggle()
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: controller.foldersSectionExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 8, weight: .semibold))
                            .foregroundStyle(palette.faint)
                            .frame(width: 9)
                        Text("LABELS")
                            .font(DreamFont.mono(9.5, weight: .medium))
                            .tracking(0.7)
                            .foregroundStyle(palette.faint)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Spacer()

                Button {
                    controller.foldersSectionExpanded = true
                    controller.isCreatingFolderInline = true
                    controller.newFolderNameInput = ""
                    DispatchQueue.main.async { inlineFolderFocused = true }
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(palette.faint)
                        .frame(width: 20, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("New inbox folder")
            }
            .padding(.leading, 14)
            .padding(.trailing, 4)
            .padding(.top, 5)
            .padding(.bottom, 2)

            if controller.foldersSectionExpanded {
                ForEach(controller.folders) { folder in
                    folderSidebarRow(folder)
                }

                if controller.isCreatingFolderInline {
                    HStack(spacing: 6) {
                        Image(systemName: "folder")
                            .font(.system(size: 11))
                            .foregroundStyle(palette.accent)
                            .frame(width: 14)
                        TextField("Folder name…", text: $controller.newFolderNameInput)
                            .textFieldStyle(.plain)
                            .font(DreamFont.sans(12.5))
                            .foregroundStyle(palette.text)
                            .focused($inlineFolderFocused)
                            .onSubmit {
                                let name = controller.newFolderNameInput
                                Task { await controller.createFolder(name: name) }
                            }
                            .onExitCommand {
                                controller.isCreatingFolderInline = false
                                controller.newFolderNameInput = ""
                            }
                    }
                    .padding(.leading, 20)
                    .padding(.trailing, 8)
                    .frame(height: 26)
                    .background(palette.appRaised)
                    .clipShape(RoundedRectangle(cornerRadius: 6.5, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 6.5, style: .continuous).strokeBorder(palette.accent.opacity(0.6), lineWidth: 1))
                    .padding(.vertical, 1)
                } else if controller.folders.isEmpty {
                    Button {
                        controller.isCreatingFolderInline = true
                        controller.newFolderNameInput = ""
                        DispatchQueue.main.async { inlineFolderFocused = true }
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: "folder.badge.plus")
                                .font(.system(size: 11))
                                .foregroundStyle(palette.faint)
                                .frame(width: 14)
                            Text("New folder")
                                .font(DreamFont.sans(12))
                                .foregroundStyle(palette.faint)
                            Spacer()
                        }
                        .padding(.leading, 20)
                        .padding(.trailing, 8)
                        .frame(height: 25)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    @ViewBuilder
    private func folderSidebarRow(_ folder: InboxFolder) -> some View {
        let active = !controller.showOnboarding
            && controller.destination == .inbox
            && controller.selectedFolderId == folder.id
        let isDropTarget = dropTargetedFolderId == folder.id
        let count = controller.itemCount(forFolder: folder.id)

        if renamingFolderId == folder.id {
            HStack(spacing: 6) {
                Image(systemName: "folder.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(folder.swatchColor(in: palette))
                    .frame(width: 14)
                TextField("Folder name", text: $renameFolderDraft)
                    .textFieldStyle(.plain)
                    .font(DreamFont.sans(12.5))
                    .foregroundStyle(palette.text)
                    .focused($renameFolderFocused)
                    .onSubmit {
                        let newName = renameFolderDraft
                        renamingFolderId = nil
                        Task { await controller.renameFolder(id: folder.id, name: newName) }
                    }
                    .onExitCommand { renamingFolderId = nil }
            }
            .padding(.leading, 20)
            .padding(.trailing, 8)
            .frame(height: 26)
            .background(palette.appRaised)
            .clipShape(RoundedRectangle(cornerRadius: 6.5, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 6.5, style: .continuous).strokeBorder(palette.lineStrong, lineWidth: 1))
        } else {
            Button {
                controller.selectFolder(folder.id)
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "folder.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(folder.swatchColor(in: palette))
                        .frame(width: 14)
                    Text(folder.name)
                        .font(DreamFont.sans(12.5, weight: active ? .medium : .regular))
                        .foregroundStyle(active ? palette.text : palette.dim)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer()
                    if count > 0 {
                        Text("\(count)")
                            .font(DreamFont.sans(11))
                            .monospacedDigit()
                            .foregroundStyle(palette.faint)
                    }
                }
                .padding(.leading, 20)
                .padding(.trailing, 8)
                .frame(height: 26)
                .background(isDropTarget ? palette.accentSoft : (active ? palette.sidebarActive : Color.clear))
                .clipShape(RoundedRectangle(cornerRadius: 6.5, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                        .strokeBorder(isDropTarget ? palette.accent : Color.clear, lineWidth: 1)
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .dropDestination(for: String.self) { threadIds, _ in
                guard let threadId = threadIds.first else { return false }
                Task { await controller.assignThread(threadId, toFolder: folder.id) }
                return true
            } isTargeted: { targeted in
                dropTargetedFolderId = targeted ? folder.id : (dropTargetedFolderId == folder.id ? nil : dropTargetedFolderId)
            }
            .contextMenu {
                Button("Rename…") {
                    renameFolderDraft = folder.name
                    renamingFolderId = folder.id
                    DispatchQueue.main.async { renameFolderFocused = true }
                }
                Menu("Color") {
                    ForEach(InboxFolder.paletteNames, id: \.self) { colorName in
                        Button(colorName.capitalized) {
                            Task { await controller.updateFolderColor(id: folder.id, colorName: colorName) }
                        }
                    }
                }
                Divider()
                Button("Delete folder", role: .destructive) {
                    Task { await controller.deleteFolder(id: folder.id) }
                }
            }
        }
    }

    private func sidebarRow(icon: String, label: String, count: Int?, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: icon)
                    .font(.system(size: 13))
                    .foregroundStyle(active ? palette.text : palette.faint)
                    .frame(width: 15)
                Text(label)
                    .font(DreamFont.sans(13, weight: active ? .medium : .regular))
                    .foregroundStyle(active ? palette.text : palette.dim)
                    .lineLimit(1)
                Spacer()
                if let count, count > 0 {
                    Text("\(count)")
                        .font(DreamFont.sans(11.5))
                        .monospacedDigit()
                        .foregroundStyle(palette.faint)
                }
            }
            .padding(.horizontal, 8)
            .frame(height: 29)
            .background(active ? palette.sidebarActive : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func railIcon(_ icon: String, active: Bool, hasDot: Bool, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ZStack(alignment: .topTrailing) {
                Image(systemName: icon)
                    .font(.system(size: 14.5))
                    .foregroundStyle(active ? palette.text : palette.faint)
                    .frame(width: 34, height: 34)
                    .background(active ? palette.appRaised : Color.clear)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(active ? palette.line : Color.clear, lineWidth: 1)
                    )
                if hasDot {
                    Circle()
                        .fill(palette.accent)
                        .frame(width: 5.5, height: 5.5)
                        .offset(x: -6, y: 6)
                }
            }
        }
        .buttonStyle(.plain)
        .help(help)
    }

    // MARK: - Inset Main Panel

    private var mainInsetPanel: some View {
        Group {
            if controller.showOnboarding {
                OnboardingView(controller: controller)
            } else {
                switch controller.destination {
                case .inbox:
                    if let thread = controller.activeThread, controller.openThreadId != nil {
                        ThreadDetailView(controller: controller, thread: thread)
                    } else {
                        InboxListView(controller: controller)
                    }
                case .teams, .outlook:
                    ChannelSplitView(controller: controller)
                case .agents:
                    OrcaAgentsView(controller: controller)
                case .connections:
                    ConnectionsView(controller: controller)
                case .settings:
                    SettingsView(controller: controller)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.appBg)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(palette.line, lineWidth: 1)
        )
        .shadow(color: palette.cardShadow.opacity(palette.isDark ? 0.28 : 0.12), radius: 10, x: 0, y: 2)
    }

    // MARK: - Bottom-Center Toast

    private func toastPill(_ toast: ToastPayload) -> some View {
        HStack(spacing: 10) {
            Circle()
                .fill(toast.isError ? palette.danger : palette.success)
                .frame(width: 6.5, height: 6.5)
            Text(toast.message)
                .font(DreamFont.sans(13, weight: .medium))
                .foregroundStyle(palette.text)
                .lineLimit(2)

            if toast.undoActionId != nil || toast.undoBucketRestore != nil {
                Button {
                    Task { await controller.undoLastAction() }
                } label: {
                    HStack(spacing: 5) {
                        Text("Undo")
                            .font(DreamFont.sans(12.5))
                            .foregroundStyle(palette.dim)
                        KeycapBadge(key: "Z")
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, 12)
        .padding(.vertical, 9)
        .background(palette.appRaised)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(palette.lineStrong, lineWidth: 1))
        .shadow(color: palette.paletteShadow.opacity(0.65), radius: 14, x: 0, y: 6)
    }
}
