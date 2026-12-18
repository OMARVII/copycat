import AppKit
import SingleWorkspaceCore
import SwiftUI

/// Calm, distraction-free thread detail & honest reply composer for Teams (DMs, Groups & Channels),
/// Outlook (To/CC, Attachments, clickable links, Reply/Reply All), and Orca Agent sessions.
/// Features Human ↔ Orca Agent handoff (`A`), `LazyVStack` message rendering, and per-thread send locks.
struct ThreadDetailView: View {
    @Bindable var controller: WorkspaceController
    let thread: ThreadDetail
    var embeddedInSplit: Bool = false
    @Environment(\.dream) private var p
    @FocusState private var composerFocused: Bool

    private var isAgentThread: Bool {
        thread.summary.source == .orca
    }

    private var isSendingThisThread: Bool {
        controller.isSending(threadId: thread.id)
    }

    private var linkedRow: InboxRowSummary? {
        guard let lid = thread.summary.linkedThreadId else { return nil }
        return controller.allWorkRows.first(where: { $0.id == lid })
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                topActionBar
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        headerBlock
                        if let linked = linkedRow {
                            linkedThreadBanner(linked)
                        }
                        if isAgentThread {
                            agentContent
                        } else {
                            humanMessagesContent
                        }
                    }
                    .frame(maxWidth: 720, alignment: .leading)
                    .padding(.horizontal, embeddedInSplit ? 26 : 44)
                    .padding(.top, 18)
                    .padding(.bottom, 134)
                    .frame(maxWidth: .infinity)
                }
            }
            .background(p.appBg)

            // Bottom gradient scrim + clean calm composer
            VStack(spacing: 0) {
                LinearGradient(
                    colors: [p.appBg.opacity(0), p.appBg],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 20)
                .allowsHitTesting(false)

                replyComposer
                    .frame(maxWidth: 720)
                    .padding(.horizontal, embeddedInSplit ? 26 : 44)
                    .padding(.bottom, 14)
                    .frame(maxWidth: .infinity)
                    .background(p.appBg)
            }
        }
        .onChange(of: controller.focusComposerToken) { _, _ in
            composerFocused = true
        }
        .onChange(of: composerFocused) { _, focused in
            controller.composerExpanded = focused
        }
    }

    // MARK: - Compact Non-Duplicated Top Bar

    private var topActionBar: some View {
        HStack(spacing: 6) {
            if !embeddedInSplit {
                Button {
                    controller.closeThread()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(p.dim)
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(DreamPressButtonStyle())
                .help("Back (Esc)")
            }

            // Contextual non-repeating breadcrumb — strictly single-line even at 900px min-width
            if isAgentThread {
                HStack(spacing: 5) {
                    Text(thread.summary.agentHarness?.displayName ?? "Agent")
                        .font(DreamFont.sans(12, weight: .medium))
                        .foregroundStyle(p.dim)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .layoutPriority(1)
                    if let branch = thread.summary.branchName {
                        Text("· \(branch)")
                            .font(DreamFont.mono(11))
                            .foregroundStyle(p.faint)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                }
                .frame(minWidth: 52, alignment: .leading)
            } else {
                HStack(spacing: 5) {
                    Text(thread.summary.channelOrWorkspace ?? thread.summary.senderName)
                        .font(DreamFont.sans(12.5, weight: .medium))
                        .foregroundStyle(p.dim)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Text("· \(RelativeTimeFormatter.shortAge(from: thread.summary.updatedAt))")
                        .font(DreamFont.sans(11.5))
                        .monospacedDigit()
                        .foregroundStyle(p.faint)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .frame(minWidth: 52, alignment: .leading)
            }

            Spacer(minLength: 4)

            if isAgentThread {
                if thread.summary.agentState == .working, thread.summary.orcaTerminalId != nil {
                    Button {
                        Task { await controller.interruptAgent(threadId: thread.id) }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "stop.fill")
                                .font(.system(size: 8))
                            Text("Stop")
                                .font(DreamFont.sans(12, weight: .medium))
                        }
                        .foregroundStyle(p.danger)
                        .padding(.horizontal, 9)
                        .frame(height: 26)
                        .background(p.dangerSoft)
                        .clipShape(RoundedRectangle(cornerRadius: 6.5, style: .continuous))
                    }
                    .buttonStyle(DreamPressButtonStyle())
                    .fixedSize(horizontal: true, vertical: false)
                    .help("Send interrupt (⌃C) to Orca terminal")
                }

                Button {
                    Task { await controller.openInOrca(terminalHandle: thread.summary.orcaTerminalId) }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.up.right.square")
                            .font(.system(size: 11))
                        Text("Orca")
                            .font(DreamFont.sans(12, weight: .medium))
                    }
                    .foregroundStyle(p.dim)
                    .padding(.horizontal, 9)
                    .frame(height: 26)
                    .background(p.wash)
                    .clipShape(RoundedRectangle(cornerRadius: 6.5, style: .continuous))
                }
                .buttonStyle(DreamPressButtonStyle())
                .fixedSize(horizontal: true, vertical: false)
                .help("Open terminal tab in Orca")
            } else {
                // Copycat's 100× Moat: Hand off any Teams/Outlook message to an Orca coding agent!
                if !controller.orcaSessions.isEmpty {
                    Button {
                        controller.openAgentHandoff(for: thread)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "arrow.triangle.branch")
                                .font(.system(size: 10.5, weight: .medium))
                            Text("Agent")
                                .font(DreamFont.sans(12, weight: .medium))
                        }
                        .foregroundStyle(p.accentText)
                        .padding(.horizontal, 9)
                        .frame(height: 26)
                        .background(p.accentSoft)
                        .clipShape(RoundedRectangle(cornerRadius: 6.5, style: .continuous))
                    }
                    .buttonStyle(DreamPressButtonStyle())
                    .fixedSize(horizontal: true, vertical: false)
                    .help("Hand off to an Orca coding agent (A)")
                }

                if let urlStr = thread.summary.webUrl, let url = URL(string: urlStr) {
                    Button {
                        NSWorkspace.shared.open(url)
                    } label: {
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(p.dim)
                            .frame(width: 27, height: 27)
                            .clipShape(Circle())
                            .overlay(Circle().strokeBorder(p.line, lineWidth: 1))
                    }
                    .buttonStyle(DreamPressButtonStyle(scale: 0.94))
                    .help("Open in \(thread.summary.source.displayName)")
                }
            }

            // Quick Label (`F`)
            Button {
                controller.openQuickLabelPicker(for: thread.summary)
            } label: {
                if let folder = controller.folder(for: thread.summary.folderId) {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(folder.swatchColor(in: p))
                            .frame(width: 6, height: 6)
                        Text(folder.name)
                            .font(DreamFont.sans(11.5, weight: .medium))
                            .foregroundStyle(p.text)
                    }
                    .padding(.horizontal, 9)
                    .frame(height: 26)
                    .background(p.wash)
                    .clipShape(Capsule())
                } else {
                    Image(systemName: "tag")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(p.dim)
                        .frame(width: 27, height: 27)
                        .clipShape(Circle())
                        .overlay(Circle().strokeBorder(p.line, lineWidth: 1))
                }
            }
            .buttonStyle(DreamPressButtonStyle(scale: 0.94))
            .fixedSize(horizontal: true, vertical: false)
            .help("Quick label (F)")

            CircleActionButton(
                icon: "clock",
                tooltip: "Snooze until… (H)",
                isActive: thread.summary.snoozeUntil != nil
            ) {
                controller.openSnoozePicker(for: thread.summary)
            }

            CircleActionButton(
                icon: thread.summary.isUnread ? "envelope.open" : "envelope.badge",
                tooltip: thread.summary.isUnread ? "Mark read (U)" : "Mark unread (U)"
            ) {
                Task { await controller.toggleUnread(threadId: thread.id) }
            }

            CircleActionButton(
                icon: thread.summary.isStarred ? "star.fill" : "star",
                tooltip: thread.summary.isStarred ? "Unstar (S)" : "Star (S)",
                isActive: thread.summary.isStarred,
                activeColor: Color(hex: 0xD99018)
            ) {
                Task { await controller.toggleStar(threadId: thread.id) }
            }

            CircleActionButton(icon: "checkmark", tooltip: "Mark done (E)") {
                Task { await controller.markDone(threadId: thread.id) }
            }

            CircleActionButton(icon: "bell.slash", tooltip: "Mute (L)") {
                Task { await controller.snoozeLater(threadId: thread.id) }
            }
        }
        .frame(height: embeddedInSplit ? 46 : 52)
        .padding(.horizontal, 16)
        .overlay(alignment: .bottom) {
            Rectangle().fill(p.line).frame(height: 1)
        }
    }

    // MARK: - Title + Honest Reply Status

    private var headerBlock: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(thread.summary.title)
                .font(DreamFont.sans(18.5, weight: .semibold))
                .tracking(-0.3)
                .foregroundStyle(p.text)

            HStack(spacing: 8) {
                SourceTile(source: thread.summary.source, harness: thread.summary.agentHarness, size: 15)
                Text(embeddedInSplit && isAgentThread
                     ? (thread.summary.projectName ?? "Orca")
                     : thread.whereLabel)
                    .font(DreamFont.sans(12))
                    .foregroundStyle(p.faint)
                    .lineLimit(1)

                if thread.summary.replyState != .none {
                    Text("·").foregroundStyle(p.faint)
                    replyStatusLabel(thread.summary.replyState)
                }

                if let snooze = thread.summary.snoozeUntil, snooze > Date() {
                    Text("·").foregroundStyle(p.faint)
                    HStack(spacing: 4) {
                        Image(systemName: "clock").font(.system(size: 10))
                        Text("Snoozed until \(SnoozePreset.shortWakeLabel(for: snooze))")
                            .font(DreamFont.sans(11.5, weight: .medium))
                    }
                    .foregroundStyle(p.accentText)
                }
            }
        }
    }

    private func linkedThreadBanner(_ linked: InboxRowSummary) -> some View {
        HStack(spacing: 10) {
            if linked.source == .orca {
                StatusGlyph(state: linked.agentState ?? .done, size: 9)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Handed off to \(linked.projectName ?? "Orca") · \(linked.title)")
                        .font(DreamFont.sans(12, weight: .semibold))
                        .foregroundStyle(p.text)
                        .lineLimit(1)
                    Text("\(linked.senderName) · \(linked.agentState?.label ?? "Active")")
                        .font(DreamFont.sans(11))
                        .foregroundStyle(p.faint)
                }
                Spacer()
                Button("Open Agent →") {
                    controller.jumpToThread(id: linked.id)
                }
                .font(DreamFont.sans(11.5, weight: .medium))
                .foregroundStyle(p.accentText)
                .padding(.horizontal, 9)
                .frame(height: 24)
                .background(p.accentSoft)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .buttonStyle(DreamPressButtonStyle())
            } else {
                SourceTile(source: linked.source, size: 16)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Linked \(linked.source.displayName): \(linked.channelOrWorkspace ?? linked.senderName)")
                        .font(DreamFont.sans(12, weight: .semibold))
                        .foregroundStyle(p.text)
                        .lineLimit(1)
                    Text(linked.title)
                        .font(DreamFont.sans(11))
                        .foregroundStyle(p.faint)
                        .lineLimit(1)
                }
                Spacer()
                Button("Draft reply →") {
                    controller.draftUpdateFromAgent(thread)
                }
                .font(DreamFont.sans(11.5, weight: .medium))
                .foregroundStyle(p.primaryButtonFg)
                .padding(.horizontal, 10)
                .frame(height: 24)
                .background(p.primaryButtonBg)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .buttonStyle(DreamPressButtonStyle())
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(p.appSurface)
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(p.line, lineWidth: 1))
    }

    @ViewBuilder
    private func replyStatusLabel(_ state: ReplyState) -> some View {
        switch state {
        case .needsYourReply:
            HStack(spacing: 5) {
                Circle().fill(p.accent).frame(width: 5.5, height: 5.5)
                Text("Awaiting your reply")
                    .font(DreamFont.sans(12, weight: .medium))
                    .foregroundStyle(p.accentText)
            }
        case .youReplied:
            HStack(spacing: 4) {
                Image(systemName: "arrowshape.turn.up.left")
                    .font(.system(size: 10))
                Text("You replied")
                    .font(DreamFont.sans(12))
            }
            .foregroundStyle(p.faint)
        case .working:
            HStack(spacing: 5) {
                StatusGlyph(state: .working, size: 8.5)
                Text("Working")
                    .font(DreamFont.sans(12, weight: .medium))
                    .foregroundStyle(p.accentText)
            }
        case .automated:
            Text("Automated notification")
                .font(DreamFont.sans(12))
                .foregroundStyle(p.faint)
        case .none:
            EmptyView()
        }
    }

    // MARK: - Human Messages (Outlook Email Reader + Teams Conversation Thread)

    @ViewBuilder
    private var humanMessagesContent: some View {
        if thread.summary.source == .outlook {
            outlookReaderContent
        } else {
            teamsConversationContent
        }
    }

    private var outlookReaderContent: some View {
        LazyVStack(alignment: .leading, spacing: 14) {
            if thread.messages.isEmpty {
                HStack(spacing: 8) {
                    if controller.isHydratingThread {
                        CopycatSpinner(size: 12)
                        Text("Loading full email…")
                            .font(DreamFont.sans(13))
                            .foregroundStyle(p.faint)
                    } else {
                        Text("This email has no text body.")
                            .font(DreamFont.sans(13))
                            .foregroundStyle(p.faint)
                    }
                }
            } else {
                ForEach(thread.messages) { msg in
                    VStack(alignment: .leading, spacing: 13) {
                        HStack(alignment: .top, spacing: 10) {
                            AvatarCircle(
                                name: msg.isFromUser ? controller.currentUserDisplayName : msg.authorName,
                                isUser: msg.isFromUser,
                                size: 30
                            )
                            VStack(alignment: .leading, spacing: 2.5) {
                                HStack(spacing: 6) {
                                    Text(msg.isFromUser ? "You" : msg.authorName)
                                        .font(DreamFont.sans(13.5, weight: .semibold))
                                        .foregroundStyle(p.text)
                                    if !msg.isFromUser, let email = thread.summary.recipientTarget, email.contains("@") {
                                        Text(email)
                                            .font(DreamFont.mono(11))
                                            .foregroundStyle(p.faint)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                    Text(msg.timestamp.formatted(date: .abbreviated, time: .shortened))
                                        .font(DreamFont.sans(11.5))
                                        .monospacedDigit()
                                        .foregroundStyle(p.faint)
                                }

                                if let toSum = thread.summary.toRecipientsSummary, !toSum.isEmpty {
                                    Text("To: \(toSum)")
                                        .font(DreamFont.sans(11.5))
                                        .foregroundStyle(p.faint)
                                        .lineLimit(1)
                                }
                                if let ccSum = thread.summary.ccRecipientsSummary, !ccSum.isEmpty {
                                    Text("CC: \(ccSum)")
                                        .font(DreamFont.sans(11.5))
                                        .foregroundStyle(p.faint)
                                        .lineLimit(1)
                                }
                            }
                        }

                        if !controller.activeThreadAttachments.isEmpty || thread.summary.hasAttachments {
                            HStack(spacing: 6) {
                                if controller.activeThreadAttachments.isEmpty {
                                    HStack(spacing: 5) {
                                        Image(systemName: "paperclip").font(.system(size: 10.5))
                                        Text("Has attachments — open in Outlook to download")
                                            .font(DreamFont.sans(11.5))
                                    }
                                    .foregroundStyle(p.dim)
                                    .padding(.horizontal, 9)
                                    .frame(height: 24)
                                    .background(p.wash)
                                    .clipShape(Capsule())
                                } else {
                                    ForEach(controller.activeThreadAttachments.prefix(4)) { att in
                                        Button {
                                            if let urlStr = thread.summary.webUrl, let url = URL(string: urlStr) {
                                                NSWorkspace.shared.open(url)
                                            }
                                        } label: {
                                            HStack(spacing: 5) {
                                                Image(systemName: "paperclip").font(.system(size: 10))
                                                Text(att.name)
                                                    .font(DreamFont.sans(11.5, weight: .medium))
                                                    .lineLimit(1)
                                                Text(att.formattedSize)
                                                    .font(DreamFont.mono(10))
                                                    .foregroundStyle(p.faint)
                                            }
                                            .foregroundStyle(p.text)
                                            .padding(.horizontal, 9)
                                            .frame(height: 24)
                                            .background(p.wash)
                                            .clipShape(Capsule())
                                        }
                                        .buttonStyle(DreamPressButtonStyle())
                                        .help("Open email in Outlook to view attachment")
                                    }
                                }
                                Spacer()
                            }
                        }

                        Divider().overlay(p.lineSubtle)

                        RichMessageBodyView(
                            rawText: msg.body,
                            fontSize: 13.8,
                            lineSpacing: 5.5,
                            collapseQuotes: !msg.isFromUser
                        )
                    }
                    .padding(18)
                    .background(msg.isFromUser ? p.appSurface : p.appRaised)
                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(p.line, lineWidth: 1))
                }
            }
        }
    }

    private var teamsConversationContent: some View {
        LazyVStack(alignment: .leading, spacing: 10) {
            if thread.messages.isEmpty {
                Text("No messages loaded yet.")
                    .font(DreamFont.sans(13))
                    .foregroundStyle(p.faint)
            } else {
                ForEach(thread.messages) { msg in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 8) {
                            AvatarCircle(
                                name: msg.isFromUser ? controller.currentUserDisplayName : msg.authorName,
                                isUser: msg.isFromUser,
                                size: 22
                            )
                            Text(msg.isFromUser ? "You" : msg.authorName)
                                .font(DreamFont.sans(13, weight: .semibold))
                                .foregroundStyle(p.text)
                            Text(RelativeTimeFormatter.shortAge(from: msg.timestamp))
                                .font(DreamFont.sans(11))
                                .monospacedDigit()
                                .foregroundStyle(p.faint)
                            Spacer()
                        }
                        RichMessageBodyView(rawText: msg.body, fontSize: 13.5, lineSpacing: 4.8)
                            .padding(.leading, 30)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(msg.isFromUser ? p.appSurface : Color.clear)
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(msg.isFromUser ? p.line : p.lineSubtle, lineWidth: 1)
                    )
                }
            }
        }
    }

    // MARK: - Real Orca Agent Content

    private var agentContent: some View {
        LazyVStack(alignment: .leading, spacing: 14) {
            if let tool = thread.summary.toolActivity, thread.summary.agentState == .working {
                HStack(spacing: 9) {
                    CopycatSpinner(size: 12)
                    Text(tool)
                        .font(DreamFont.mono(11.5))
                        .foregroundStyle(p.dim)
                        .lineLimit(1)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(p.appSurface)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(p.line, lineWidth: 1))
            }

            if !thread.messages.isEmpty {
                ForEach(thread.messages) { msg in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 8) {
                            if msg.isFromUser {
                                AvatarCircle(name: controller.currentUserDisplayName, isUser: true, size: 20)
                            } else {
                                SourceTile(source: .orca, harness: msg.agentHarness ?? thread.summary.agentHarness, size: 20)
                            }
                            Text(msg.isFromUser ? "You" : msg.authorName)
                                .font(DreamFont.sans(13, weight: .semibold))
                                .foregroundStyle(p.text)
                            Text(RelativeTimeFormatter.shortAge(from: msg.timestamp))
                                .font(DreamFont.sans(11.5))
                                .monospacedDigit()
                                .foregroundStyle(p.faint)
                        }
                        RichMessageBodyView(rawText: msg.body, fontSize: 13.5, lineSpacing: 4.8)
                            .padding(.leading, 28)
                    }
                    .padding(.vertical, 5)
                }
            } else if thread.summary.orcaTerminalId == nil {
                Text("No transcript available for this idle Orca session.")
                    .font(DreamFont.sans(13))
                    .foregroundStyle(p.faint)
            }

            if thread.summary.orcaTerminalId != nil {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 8) {
                        Button {
                            withAnimation(DreamMotion.snappy) {
                                controller.showRawTerminal.toggle()
                            }
                            if controller.showRawTerminal {
                                Task { await controller.loadTerminalOutputIfNeeded(for: thread) }
                            }
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundStyle(p.faint)
                                    .rotationEffect(.degrees(controller.showRawTerminal ? 90 : 0))
                                Text(thread.summary.agentState == .working ? "Live terminal output" : "Terminal output")
                                    .font(DreamFont.sans(12, weight: .medium))
                                    .foregroundStyle(p.dim)
                                if thread.summary.agentState == .working {
                                    Circle().fill(p.accent).frame(width: 5, height: 5)
                                }
                                if controller.isLoadingTerminal && thread.rawTerminalTail == nil {
                                    CopycatSpinner(size: 10)
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(DreamPressButtonStyle())

                        Spacer()

                        if controller.showRawTerminal {
                            Button("Refresh") {
                                Task { await controller.loadTerminalOutputIfNeeded(for: thread) }
                            }
                            .font(DreamFont.sans(11.5))
                            .foregroundStyle(p.faint)
                            .buttonStyle(DreamPressButtonStyle())
                        }
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 32)

                    if controller.showRawTerminal {
                        let content = thread.rawTerminalTail ?? (controller.isLoadingTerminal ? "Reading live terminal…" : "No recent output.")
                        Text(content)
                            .font(DreamFont.mono(11))
                            .lineSpacing(3.5)
                            .foregroundStyle(Color(hex: 0xEDEEF0))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                            .background(Color(hex: 0x15171B))
                    }
                }
                .background(p.appSurface)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(p.line, lineWidth: 1))
            }
        }
    }

    // MARK: - Clean, Honest Bottom Reply Composer (Per-Thread Send Lock + Focus Border Ring)

    private var replyComposer: some View {
        let binding = isAgentThread ? $controller.agentReplyText : $controller.draftText
        let canSend = !binding.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isSendingThisThread
        let placeholder: String = {
            if isAgentThread {
                if thread.summary.title.count > 24 {
                    return "Message \(thread.summary.agentHarness?.displayName ?? "agent") in Orca…"
                }
                return "Message \(thread.summary.title) in Orca…"
            }
            if !controller.m365Auth.signedIn {
                return "Connect Microsoft 365 in Connections to reply on \(thread.summary.source.displayName)…"
            }
            let target = thread.summary.channelOrWorkspace ?? thread.summary.senderName
            return "Reply to \(target)…"
        }()

        return VStack(spacing: 0) {
            // Quick prompt chips when an Orca agent is waiting/blocked (pre-fills composer, zero auto-send!)
            if isAgentThread && (thread.summary.agentState == .waiting || thread.summary.agentState == .blocked) && controller.agentReplyText.isEmpty {
                HStack(spacing: 6) {
                    ForEach(["Looks good, proceed", "Run tests & verify", "Summarize changes"], id: \.self) { chip in
                        Button(chip) {
                            controller.agentReplyText = chip
                            composerFocused = true
                        }
                        .font(DreamFont.sans(11.5))
                        .foregroundStyle(p.dim)
                        .padding(.horizontal, 9)
                        .frame(height: 23)
                        .background(p.wash)
                        .clipShape(Capsule())
                        .buttonStyle(DreamPressButtonStyle())
                    }
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)
                .padding(.bottom, 5)
                .overlay(alignment: .bottom) { Rectangle().fill(p.lineSubtle).frame(height: 1) }
            }

            if thread.summary.source == .outlook {
                HStack(spacing: 6) {
                    Image(systemName: controller.outlookReplyAll ? "arrowshape.turn.up.left.2" : "arrowshape.turn.up.left")
                        .font(.system(size: 10.5))
                        .foregroundStyle(p.faint)
                    let recipientsNote: String = {
                        if !controller.outlookReplyAll {
                            return "Reply to \(thread.summary.senderName)"
                        }
                        let extras = [thread.summary.toRecipientsSummary, thread.summary.ccRecipientsSummary]
                            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · CC: ")
                        return extras.isEmpty ? "Reply all to thread" : "Reply all: \(extras)"
                    }()
                    Text(recipientsNote)
                        .font(DreamFont.sans(11.5))
                        .foregroundStyle(p.dim)
                        .lineLimit(1)
                    Spacer()
                    HStack(spacing: 2) {
                        replyModePill("Reply", active: !controller.outlookReplyAll) {
                            controller.outlookReplyAll = false
                        }
                        replyModePill("Reply all", active: controller.outlookReplyAll) {
                            controller.outlookReplyAll = true
                        }
                    }
                    .padding(2)
                    .background(p.wash)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)
                .padding(.bottom, 6)
                .overlay(alignment: .bottom) {
                    Rectangle().fill(p.lineSubtle).frame(height: 1)
                }
            }

            HStack(spacing: 10) {
                TextField(placeholder, text: binding, axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(DreamFont.sans(13.5))
                    .foregroundStyle(p.text)
                    .lineLimit(1...5)
                    .focused($composerFocused)

                Button {
                    if isAgentThread {
                        Task { await controller.sendAgentReply(threadId: thread.id, text: controller.agentReplyText) }
                    } else {
                        Task { await controller.sendHumanReply() }
                    }
                } label: {
                    Text(isSendingThisThread ? "Sending…" : "Send ⌘↵")
                        .font(DreamFont.sans(12, weight: .medium))
                        .foregroundStyle(canSend ? p.primaryButtonFg : p.faint)
                        .padding(.horizontal, 11)
                        .frame(height: 28)
                        .background(canSend ? p.primaryButtonBg : p.wash)
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
                .buttonStyle(DreamPressButtonStyle())
                .disabled(!canSend)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
        }
        .background(p.appSurface)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(composerFocused ? p.accent.opacity(0.55) : p.lineStrong, lineWidth: 1)
        )
    }

    private func replyModePill(_ title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(DreamFont.sans(10.5, weight: active ? .medium : .regular))
                .foregroundStyle(active ? p.text : p.faint)
                .padding(.horizontal, 7)
                .frame(height: 19)
                .background(active ? p.appRaised : Color.clear)
                .clipShape(RoundedRectangle(cornerRadius: 4.5, style: .continuous))
        }
        .buttonStyle(DreamPressButtonStyle(scale: 0.97))
    }
}
