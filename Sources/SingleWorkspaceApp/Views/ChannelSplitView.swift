import SingleWorkspaceCore
import SwiftUI

/// Native Master-Detail Split View for dedicated Microsoft Teams (`⌘2`) and Microsoft Outlook (`⌘3`) views.
/// Mirrors the calm precision of Apple Mail, Superhuman, and Copycat's Agents view:
/// - Left 328pt conversation rail with rich 2-line (Teams) / 3-line (Outlook) cards & bucket pills
/// - Right full-height ThreadDetailView with instant <0.5ms LRU switching and zero blank void.
struct ChannelSplitView: View {
    @Bindable var controller: WorkspaceController
    @Environment(\.dream) private var p

    private var isTeams: Bool { controller.destination == .teams }
    private var channelSource: SourceKind { isTeams ? .teams : .outlook }

    var body: some View {
        HStack(spacing: 0) {
            leftListPane
                .frame(width: 328)
                .background(p.appSurface.opacity(p.isDark ? 0.55 : 0.72))
                .overlay(alignment: .trailing) {
                    Rectangle().fill(p.line).frame(width: 1)
                }

            rightDetailPane
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(p.appBg)
        }
        .onAppear {
            controller.ensureSplitSelection()
        }
    }

    // MARK: - Left Conversation Rail

    private var leftListPane: some View {
        VStack(spacing: 0) {
            // Rail Header
            HStack(spacing: 9) {
                SourceTile(source: channelSource, size: 20)
                Text(isTeams ? "Teams" : "Outlook")
                    .font(DreamFont.sans(15.5, weight: .semibold))
                    .tracking(-0.2)
                    .foregroundStyle(p.text)

                if controller.rows.count > 0 {
                    Text("\(controller.rows.count)")
                        .font(DreamFont.sans(11.5, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(p.faint)
                        .padding(.horizontal, 6)
                        .frame(height: 18)
                        .background(p.wash)
                        .clipShape(Capsule())
                }

                Spacer()

                Button {
                    Task { await controller.syncAllNow() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(controller.isSyncing ? p.accent : p.faint)
                        .frame(width: 26, height: 26)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Sync workspace (⌘⇧R)")
            }
            .frame(height: 52)
            .padding(.horizontal, 14)

            // Compact Bucket Pills
            HStack(spacing: 3) {
                compactBucketPill(.needsYou, label: "Needs reply", count: controller.bucketCount(.needsYou))
                compactBucketPill(.inProgress, label: "Waiting", count: controller.bucketCount(.inProgress))
                compactBucketPill(.closed, label: "Done", count: nil)
                compactBucketPill(.hidden, label: "Muted", count: controller.bucketCount(.hidden))
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 10)
            .overlay(alignment: .bottom) {
                Rectangle().fill(p.line).frame(height: 1)
            }

            if !controller.m365Auth.signedIn {
                notConnectedRailBanner
            }

            if controller.rows.isEmpty {
                railEmptyState
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        if isTeams {
                            teamsGroupedList
                        } else {
                            ForEach(Array(controller.rows.enumerated()), id: \.element.id) { idx, row in
                                splitCard(index: idx, row: row)
                            }
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 8)
                }
            }
        }
    }

    @ViewBuilder
    private var teamsGroupedList: some View {
        let indexed = Array(controller.rows.enumerated()).map { (index: $0.offset, row: $0.element) }
        let dms = indexed.filter { $0.row.channelOrWorkspace == nil }
        let groups = indexed.filter { $0.row.channelOrWorkspace != nil }

        if !dms.isEmpty && !groups.isEmpty {
            railSectionHeader("DIRECT MESSAGES", count: dms.count)
            ForEach(dms, id: \.row.id) { item in
                splitCard(index: item.index, row: item.row)
            }
            railSectionHeader("GROUP CHATS", count: groups.count)
                .padding(.top, 8)
            ForEach(groups, id: \.row.id) { item in
                splitCard(index: item.index, row: item.row)
            }
        } else {
            ForEach(indexed, id: \.row.id) { item in
                splitCard(index: item.index, row: item.row)
            }
        }
    }

    private func railSectionHeader(_ title: String, count: Int) -> some View {
        HStack(spacing: 6) {
            Text(title)
                .font(DreamFont.mono(9.5, weight: .medium))
                .tracking(0.8)
                .foregroundStyle(p.faint)
            Text("\(count)")
                .font(DreamFont.mono(9.5))
                .monospacedDigit()
                .foregroundStyle(p.faint.opacity(0.75))
            Spacer()
        }
        .padding(.horizontal, 10)
        .padding(.top, 4)
        .padding(.bottom, 4)
    }

    private func compactBucketPill(_ bucket: InboxBucket, label: String, count: Int?) -> some View {
        let active = controller.activeBucket == bucket
        return Button {
            withAnimation(DreamMotion.micro) {
                controller.selectBucket(bucket)
            }
        } label: {
            HStack(spacing: 4) {
                Text(label)
                    .font(DreamFont.sans(11.5, weight: active ? .medium : .regular))
                    .foregroundStyle(active ? p.text : p.dim)
                    .lineLimit(1)
                if let count, count > 0 {
                    Text("\(count)")
                        .font(DreamFont.sans(10.5))
                        .monospacedDigit()
                        .foregroundStyle(active ? p.accentText : p.faint)
                }
            }
            .padding(.horizontal, 8)
            .frame(height: 24)
            .background(active ? p.appRaised : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(active ? p.line : Color.clear, lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func splitCard(index: Int, row: InboxRowSummary) -> some View {
        ChannelSplitCard(
            row: row,
            isTeams: isTeams,
            isSelected: controller.openThreadId == row.id || (controller.openThreadId == nil && index == controller.selectedRowIndex),
            folderTag: controller.folder(for: row.folderId),
            folders: controller.folders,
            showHiddenReason: controller.activeBucket == .hidden,
            onSelect: {
                controller.selectedRowIndex = index
                Task { await controller.openThread(id: row.id) }
            },
            onQuickLabel: {
                controller.openQuickLabelPicker(for: row)
            },
            onToggleStar: {
                Task { await controller.toggleStar(threadId: row.id) }
            },
            onAssignFolder: { folderId in
                Task { await controller.assignThread(row.id, toFolder: folderId) }
            },
            onStartNewFolder: {
                controller.foldersSectionExpanded = true
                controller.isCreatingFolderInline = true
                controller.newFolderNameInput = ""
            },
            onMarkDone: {
                Task { await controller.markDone(threadId: row.id) }
            },
            onMute: {
                Task { await controller.snoozeLater(threadId: row.id) }
            },
            onPromote: {
                Task { await controller.promoteToNeedsYou(threadId: row.id) }
            }
        )
        .draggable(row.id)
    }

    private var notConnectedRailBanner: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(controller.m365Auth.configuredURL.isEmpty
                 ? "Connect your MCP server to sync \(isTeams ? "Teams" : "Outlook")."
                 : "Sign in with \(controller.m365Auth.serverName) to sync live \(isTeams ? "Teams chats" : "Outlook mail").")
                .font(DreamFont.sans(12))
                .foregroundStyle(p.dim)
            Button {
                if controller.m365Auth.configuredURL.isEmpty {
                    controller.destination = .connections
                } else {
                    Task { await controller.signInM365() }
                }
            } label: {
                Text(controller.isSigningInM365 ? "Waiting for sign-in…" : (controller.m365Auth.configuredURL.isEmpty ? "Open Connections" : "Sign in"))
                    .font(DreamFont.sans(12, weight: .medium))
                    .foregroundStyle(p.primaryButtonFg)
                    .padding(.horizontal, 11)
                    .frame(height: 26)
                    .background(p.primaryButtonBg)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(p.appRaised)
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(p.line, lineWidth: 1))
        .padding(10)
    }

    private var railEmptyState: some View {
        VStack(spacing: 6) {
            Text(emptyHeading)
                .font(DreamFont.sans(13.5, weight: .medium))
                .foregroundStyle(p.text)
            Text("Switch tabs above or press ⌘⇧R to sync.")
                .font(DreamFont.sans(12))
                .foregroundStyle(p.faint)
                .multilineTextAlignment(.center)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Right Reader & Composer Pane

    @ViewBuilder
    private var rightDetailPane: some View {
        if let thread = controller.activeThread, thread.summary.source == channelSource {
            ThreadDetailView(controller: controller, thread: thread, embeddedInSplit: true)
        } else {
            VStack(spacing: 12) {
                SourceTile(source: channelSource, size: 32)
                Text(emptyHeading)
                    .font(DreamFont.sans(15.5, weight: .medium))
                    .foregroundStyle(p.text)
                Text(controller.rows.isEmpty
                     ? "Everything in \(isTeams ? "Teams" : "Outlook") \(controller.activeBucket.label.lowercased()) is clear."
                     : "Select a conversation on the left or press J / K to browse.")
                    .font(DreamFont.sans(12.5))
                    .foregroundStyle(p.faint)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var emptyHeading: String {
        switch controller.activeBucket {
        case .needsYou: return isTeams ? "No Teams chats awaiting reply" : "No Outlook mail awaiting reply"
        case .inProgress: return "Nothing waiting on others"
        case .closed: return "No completed items"
        case .hidden: return "No muted items"
        }
    }
}

/// Rich 2-line (Teams) / 3-line (Outlook) split-pane conversation card with inline hover actions & unread indicator.
private struct ChannelSplitCard: View {
    let row: InboxRowSummary
    let isTeams: Bool
    let isSelected: Bool
    let folderTag: InboxFolder?
    let folders: [InboxFolder]
    let showHiddenReason: Bool
    let onSelect: () -> Void
    let onQuickLabel: () -> Void
    let onToggleStar: () -> Void
    let onAssignFolder: (String?) -> Void
    let onStartNewFolder: () -> Void
    let onMarkDone: () -> Void
    let onMute: () -> Void
    let onPromote: () -> Void

    @Environment(\.dream) private var p
    @State private var hovered = false

    private var primaryName: String {
        if isTeams, let ch = row.channelOrWorkspace, !ch.isEmpty {
            return ch
        }
        return row.senderName
    }

    private var isGroupChat: Bool {
        isTeams && row.channelOrWorkspace != nil
    }

    var body: some View {
        Button(action: onSelect) {
            HStack(alignment: .top, spacing: 10) {
                // Avatar or Group Chat badge with crisp unread dot
                ZStack(alignment: .topTrailing) {
                    if isGroupChat {
                        Image(systemName: "person.2.fill")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(p.brandTeams)
                            .frame(width: 28, height: 28)
                            .background(p.brandTeams.opacity(p.isDark ? 0.18 : 0.10))
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    } else {
                        AvatarCircle(name: primaryName, isUser: false, size: 28)
                    }

                    if row.isUnread {
                        Circle()
                            .fill(p.accent)
                            .frame(width: 7, height: 7)
                            .overlay(Circle().strokeBorder(isSelected ? p.appRaised : p.appSurface, lineWidth: 1.5))
                            .offset(x: 2, y: -2)
                    }
                }
                .padding(.top, 1)

                VStack(alignment: .leading, spacing: 3) {
                    // Row 1: Sender / Chat name + timestamp (or hover quick icons)
                    HStack(spacing: 6) {
                        Text(primaryName)
                            .font(DreamFont.sans(13, weight: (row.isUnread || row.replyState == .needsYourReply) ? .semibold : .medium))
                            .foregroundStyle(p.text)
                            .lineLimit(1)
                            .truncationMode(.tail)

                        if row.isStarred && !hovered {
                            Image(systemName: "star.fill")
                                .font(.system(size: 9.5))
                                .foregroundStyle(Color(hex: 0xD99018))
                        }

                        Spacer(minLength: 4)

                        if hovered {
                            HStack(spacing: 3) {
                                miniIcon("tag", active: row.folderId != nil, help: "Label (F)", action: onQuickLabel)
                                miniIcon(row.isStarred ? "star.fill" : "star", active: row.isStarred, color: Color(hex: 0xD99018), help: "Star (S)", action: onToggleStar)
                                miniIcon("checkmark", active: false, help: "Done (E)", action: onMarkDone)
                            }
                        } else {
                            Text(RelativeTimeFormatter.shortAge(from: row.updatedAt))
                                .font(DreamFont.sans(11))
                                .monospacedDigit()
                                .foregroundStyle(row.isUnread ? p.accentText : p.faint)
                        }
                    }

                    // Row 2: Subject line (for Outlook)
                    if !isTeams {
                        Text(row.title)
                            .font(DreamFont.sans(12.5, weight: row.isUnread ? .medium : .regular))
                            .foregroundStyle(row.isUnread ? p.text : p.dim)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }

                    // Row 3: Clean preview line + badges
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        if row.replyState == .youReplied {
                            Image(systemName: "arrowshape.turn.up.left")
                                .font(.system(size: 9.5))
                                .foregroundStyle(p.faint)
                        }
                        Text(row.preview.isEmpty ? row.title : row.preview)
                            .font(DreamFont.sans(11.5))
                            .foregroundStyle(p.faint)
                            .lineLimit(isTeams ? 2 : 1)
                            .truncationMode(.tail)
                    }

                    // Optional pill strip (Mentioned / Label / Hidden reason)
                    if row.whyBadge == "Mentioned" || folderTag != nil || (showHiddenReason && row.hiddenReason != nil) {
                        HStack(spacing: 5) {
                            if row.whyBadge == "Mentioned" {
                                Text("Mentioned")
                                    .font(DreamFont.sans(10, weight: .medium))
                                    .foregroundStyle(p.accentText)
                                    .padding(.horizontal, 6)
                                    .frame(height: 17)
                                    .background(p.accentSoft)
                                    .clipShape(Capsule())
                            }
                            if let folderTag {
                                HStack(spacing: 4) {
                                    Circle().fill(folderTag.swatchColor(in: p)).frame(width: 5, height: 5)
                                    Text(folderTag.name)
                                        .font(DreamFont.sans(10))
                                        .foregroundStyle(p.dim)
                                }
                                .padding(.horizontal, 6)
                                .frame(height: 17)
                                .background(p.wash)
                                .clipShape(Capsule())
                            }
                            if showHiddenReason, let reason = row.hiddenReason {
                                Text(reason)
                                    .font(DreamFont.sans(10))
                                    .foregroundStyle(p.faint)
                                    .padding(.horizontal, 6)
                                    .frame(height: 17)
                                    .background(p.wash)
                                    .clipShape(Capsule())
                            }
                        }
                        .padding(.top, 2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                    .fill(isSelected ? p.appRaised : (hovered ? p.rowHover : Color.clear))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                    .strokeBorder(isSelected ? p.lineStrong : Color.clear, lineWidth: 1)
            )
            .shadow(color: isSelected && !p.isDark ? p.cardShadow.opacity(0.35) : .clear, radius: 4, x: 0, y: 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .contextMenu {
            if showHiddenReason {
                Button("Move to Needs reply", action: onPromote)
                Divider()
            }
            Button("Quick label… (F)", action: onQuickLabel)
            Button(row.isStarred ? "Remove star" : "Star (S)", action: onToggleStar)
            Menu("Move to label") {
                ForEach(folders) { folder in
                    Button {
                        onAssignFolder(folder.id)
                    } label: {
                        if row.folderId == folder.id {
                            Label(folder.name, systemImage: "checkmark")
                        } else {
                            Text(folder.name)
                        }
                    }
                }
                if row.folderId != nil {
                    Divider()
                    Button("Remove label") { onAssignFolder(nil) }
                }
                Divider()
                Button("+ New label…", action: onStartNewFolder)
            }
            Divider()
            Button("Mark done (E)", action: onMarkDone)
            Button("Mute / Later (L)", action: onMute)
        }
    }

    private func miniIcon(_ symbol: String, active: Bool, color: Color? = nil, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(active ? (color ?? p.accent) : p.dim)
                .frame(width: 20, height: 20)
                .background(p.appRaised)
                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(p.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .help(help)
    }
}
