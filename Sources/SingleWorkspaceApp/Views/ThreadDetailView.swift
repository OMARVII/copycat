import AppKit
import SingleWorkspaceCore
import SwiftUI

/// Calm, distraction-free thread detail & honest reply composer for Teams, Outlook, and Orca sessions.
/// Zero fake AI drafts, zero artificial delays, auto-expanded cleaned terminal output for live working agents.
struct ThreadDetailView: View {
    @Bindable var controller: WorkspaceController
    let thread: ThreadDetail
    var embeddedInSplit: Bool = false
    @Environment(\.dream) private var p
    @FocusState private var composerFocused: Bool

    private var isAgentThread: Bool {
        thread.summary.source == .orca
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                topActionBar
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        headerBlock
                        if isAgentThread {
                            agentContent
                        } else {
                            humanMessagesContent
                        }
                    }
                    .frame(maxWidth: 700, alignment: .leading)
                    .padding(.horizontal, embeddedInSplit ? 28 : 44)
                    .padding(.top, 20)
                    .padding(.bottom, 128)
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
                    .frame(maxWidth: 700)
                    .padding(.horizontal, embeddedInSplit ? 28 : 44)
                    .padding(.bottom, 14)
                    .frame(maxWidth: .infinity)
                    .background(p.appBg)
            }
        }
        .onChange(of: controller.composerExpanded) { _, expanded in
            if expanded { composerFocused = true }
        }
    }

    // MARK: - Top Bar

    private var topActionBar: some View {
        HStack(spacing: 10) {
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
                .buttonStyle(.plain)
                .help("Back (Esc)")
            }

            Text(thread.summary.projectName ?? thread.summary.channelOrWorkspace ?? thread.summary.source.displayName)
                .font(DreamFont.sans(12.5, weight: .medium))
                .foregroundStyle(p.dim)
                .lineLimit(1)

            if let branch = thread.summary.branchName {
                Text("· \(branch)")
                    .font(DreamFont.mono(11))
                    .foregroundStyle(p.faint)
                    .lineLimit(1)
            }

            Spacer(minLength: 12)

            if isAgentThread {
                if thread.summary.agentState == .working, thread.summary.orcaTerminalId != nil {
                    Button {
                        Task { await controller.interruptAgent(threadId: thread.id) }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "stop.fill")
                                .font(.system(size: 8.5))
                            Text("Stop")
                                .font(DreamFont.sans(12))
                        }
                        .foregroundStyle(p.danger)
                        .padding(.horizontal, 9)
                        .frame(height: 26)
                        .background(p.dangerSoft)
                        .clipShape(RoundedRectangle(cornerRadius: 6.5, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .fixedSize(horizontal: true, vertical: false)
                    .help("Send interrupt (⌃C) to Orca terminal")
                }

                Button {
                    Task { await controller.openInOrca(terminalHandle: thread.summary.orcaTerminalId) }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.up.right.square")
                            .font(.system(size: 11))
                        Text("Open in Orca")
                            .font(DreamFont.sans(12))
                    }
                    .foregroundStyle(p.dim)
                    .padding(.horizontal, 9)
                    .frame(height: 26)
                    .background(p.wash)
                    .clipShape(RoundedRectangle(cornerRadius: 6.5, style: .continuous))
                }
                .buttonStyle(.plain)
                .fixedSize(horizontal: true, vertical: false)
            } else if let urlStr = thread.summary.webUrl, let url = URL(string: urlStr) {
                Button {
                    NSWorkspace.shared.open(url)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 10.5))
                        Text("Open in \(thread.summary.source.displayName)")
                            .font(DreamFont.sans(12))
                    }
                    .foregroundStyle(p.dim)
                    .padding(.horizontal, 9)
                    .frame(height: 26)
                    .background(p.wash)
                    .clipShape(RoundedRectangle(cornerRadius: 6.5, style: .continuous))
                }
                .buttonStyle(.plain)
                .fixedSize(horizontal: true, vertical: false)
            }

            // Gmail-speed Quick Label button (`F`) + active label pill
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
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(p.dim)
                        .frame(width: 27, height: 27)
                        .clipShape(Circle())
                        .overlay(Circle().strokeBorder(p.line, lineWidth: 1))
                }
            }
            .buttonStyle(.plain)
            .fixedSize(horizontal: true, vertical: false)
            .help("Quick label (F)")

            CircleActionButton(
                icon: thread.summary.isStarred ? "star.fill" : "star",
                tooltip: thread.summary.isStarred ? "Unstar (S)" : "Star (S)"
            ) {
                Task { await controller.toggleStar(threadId: thread.id) }
            }

            CircleActionButton(icon: "checkmark", tooltip: "Mark done (E)") {
                Task { await controller.markDone(threadId: thread.id) }
            }

            CircleActionButton(icon: "bell.slash", tooltip: "Mute / Later (L)") {
                Task { await controller.snoozeLater(threadId: thread.id) }
            }
        }
        .frame(height: 52)
        .padding(.horizontal, 18)
        .overlay(alignment: .bottom) {
            Rectangle().fill(p.line).frame(height: 1)
        }
    }

    // MARK: - Title + Honest Reply Status

    private var headerBlock: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(thread.summary.title)
                .font(DreamFont.sans(19, weight: .medium))
                .tracking(-0.3)
                .foregroundStyle(p.text)

            HStack(spacing: 8) {
                SourceTile(source: thread.summary.source, harness: thread.summary.agentHarness, size: 15)
                Text(thread.whereLabel)
                    .font(DreamFont.sans(12))
                    .foregroundStyle(p.faint)
                    .lineLimit(1)

                if thread.summary.replyState != .none {
                    Text("·")
                        .foregroundStyle(p.faint)
                    replyStatusLabel(thread.summary.replyState)
                }
            }
        }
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
        VStack(alignment: .leading, spacing: 14) {
            if thread.messages.isEmpty {
                Text("Loading full email…")
                    .font(DreamFont.sans(13))
                    .foregroundStyle(p.faint)
            } else {
                ForEach(thread.messages) { msg in
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(spacing: 10) {
                            AvatarCircle(
                                name: msg.isFromUser ? controller.currentUserDisplayName : msg.authorName,
                                isUser: msg.isFromUser,
                                size: 30
                            )
                            VStack(alignment: .leading, spacing: 2) {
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
                                }
                                Text(msg.timestamp.formatted(date: .abbreviated, time: .shortened))
                                    .font(DreamFont.sans(11.5))
                                    .monospacedDigit()
                                    .foregroundStyle(p.faint)
                            }
                            Spacer()
                        }

                        Divider().overlay(p.lineSubtle)

                        Text(msg.body)
                            .font(DreamFont.sans(14))
                            .lineSpacing(5.5)
                            .foregroundStyle(p.text.opacity(0.94))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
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
        VStack(alignment: .leading, spacing: 10) {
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
                        Text(msg.body)
                            .font(DreamFont.sans(13.5))
                            .lineSpacing(4.8)
                            .foregroundStyle(p.text.opacity(0.93))
                            .textSelection(.enabled)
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
        VStack(alignment: .leading, spacing: 16) {
            if let tool = thread.summary.toolActivity, thread.summary.agentState == .working {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.mini)
                        .scaleEffect(0.75)
                    Text(tool)
                        .font(DreamFont.mono(11.5))
                        .foregroundStyle(p.dim)
                        .lineLimit(1)
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(p.appSurface)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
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
                                .font(DreamFont.sans(13, weight: .medium))
                                .foregroundStyle(p.text)
                            Text(RelativeTimeFormatter.shortAge(from: msg.timestamp))
                                .font(DreamFont.sans(11.5))
                                .monospacedDigit()
                                .foregroundStyle(p.faint)
                        }
                        Text(msg.body)
                            .font(DreamFont.sans(13.5))
                            .lineSpacing(4.5)
                            .foregroundStyle(p.text.opacity(0.92))
                            .textSelection(.enabled)
                            .padding(.leading, 28)
                    }
                    .padding(.vertical, 6)
                }
            } else if thread.summary.orcaTerminalId == nil {
                Text("No transcript available for this idle Orca session.")
                    .font(DreamFont.sans(13))
                    .foregroundStyle(p.faint)
            }

            // Live cleaned terminal console (auto-expanded when working or summary-less; collapsible otherwise)
            if thread.summary.orcaTerminalId != nil {
                VStack(alignment: .leading, spacing: 0) {
                    Button {
                        controller.showRawTerminal.toggle()
                        if controller.showRawTerminal {
                            Task { await controller.loadTerminalOutputIfNeeded(for: thread) }
                        }
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: controller.showRawTerminal ? "chevron.down" : "chevron.right")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(p.faint)
                            Text(thread.summary.agentState == .working ? "Live terminal output" : "Terminal output")
                                .font(DreamFont.sans(12, weight: .medium))
                                .foregroundStyle(p.dim)
                            if thread.summary.agentState == .working {
                                Circle().fill(p.accent).frame(width: 5, height: 5)
                            }
                            if controller.isLoadingTerminal && thread.rawTerminalTail == nil {
                                ProgressView().controlSize(.mini).scaleEffect(0.65)
                            }
                            Spacer()
                            if controller.showRawTerminal {
                                Button("Refresh") {
                                    Task { await controller.loadTerminalOutputIfNeeded(for: thread) }
                                }
                                .font(DreamFont.sans(11.5))
                                .foregroundStyle(p.faint)
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 12)
                        .frame(height: 32)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if controller.showRawTerminal {
                        let content = thread.rawTerminalTail ?? (controller.isLoadingTerminal ? "Reading live terminal…" : "No recent output.")
                        Text(content)
                            .font(DreamFont.mono(11))
                            .lineSpacing(3.5)
                            .foregroundStyle(Color(hex: 0xEDEEF0))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                            .background(Color(hex: 0x16171B))
                    }
                }
                .background(p.appSurface)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(p.line, lineWidth: 1))
            }
        }
    }

    // MARK: - Clean, Honest Bottom Reply Composer

    private var replyComposer: some View {
        let binding = isAgentThread ? $controller.agentReplyText : $controller.draftText
        let canSend = !binding.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !controller.isSendingReply
        let placeholder: String = {
            if isAgentThread {
                return "Message \(thread.summary.title) in Orca…"
            }
            if !controller.m365Auth.signedIn {
                return "Connect Microsoft 365 in Connections to reply on \(thread.summary.source.displayName)…"
            }
            let target = thread.summary.channelOrWorkspace ?? thread.summary.senderName
            return "Reply to \(target)…"
        }()

        return VStack(spacing: 0) {
            if thread.summary.source == .outlook {
                HStack(spacing: 6) {
                    Image(systemName: controller.outlookReplyAll ? "arrowshape.turn.up.left.2" : "arrowshape.turn.up.left")
                        .font(.system(size: 10.5))
                        .foregroundStyle(p.faint)
                    Text(controller.outlookReplyAll ? "Reply all to thread" : "Reply to \(thread.summary.senderName)")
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
                    Text(controller.isSendingReply ? "Sending…" : "Send ⌘↵")
                        .font(DreamFont.sans(12, weight: .medium))
                        .foregroundStyle(canSend ? p.primaryButtonFg : p.faint)
                        .padding(.horizontal, 11)
                        .frame(height: 28)
                        .background(canSend ? p.primaryButtonBg : p.wash)
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(!canSend)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
        }
        .background(p.appSurface)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(p.lineStrong, lineWidth: 1))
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
        .buttonStyle(.plain)
    }
}
