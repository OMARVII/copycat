import Foundation
import SingleWorkspaceCore

/// A message the user told Copycat to send at a chosen time. Stored with the drafts.
struct ScheduledMessage: Codable, Equatable, Identifiable, Sendable {
    let id: String
    let recipient: String
    let content: UnsentDrafts.InFlight.Content
    let sendAt: Date

    var text: String {
        switch content {
        case .reply(_, let text, _): text
        case .compose(let draft): draft.summaryText
        case .outlookChange: ""
        }
    }

    var threadId: String? {
        switch content {
        case .reply(let threadId, _, _): threadId
        case .compose(let draft): draft.channel == .teams ? draft.teamsThreadId : nil
        case .outlookChange(let threadId): threadId
        }
    }
}

/// Which composer the Send later picker was opened from.
enum SendLaterTarget: Equatable {
    case reply(threadId: String)
    case compose
}

extension WorkspaceController {
    func scheduledMessages(for threadId: String) -> [ScheduledMessage] {
        scheduledMessages.filter { $0.threadId == threadId }
    }

    // MARK: Scheduling

    /// Takes the text out of the composer and keeps it until `date`.
    func scheduleMessage(at date: Date) async {
        guard let target = sendLaterTarget else { return }
        closeSendLater()
        guard date > Date() else {
            showToast(ToastPayload(message: "Pick a time in the future", isError: true))
            return
        }

        let content: UnsentDrafts.InFlight.Content
        let recipient: String
        switch target {
        case .reply(let threadId):
            let text = draftText.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let thread = activeThread, thread.id == threadId, openThreadId == threadId, !text.isEmpty else { return }
            content = .reply(threadId: threadId, text: text, replyAll: outlookReplyAll)
            recipient = thread.summary.channelOrWorkspace ?? thread.summary.senderName
            draftText = ""
            outlookReplyAll = false
        case .compose:
            let draft = composeDraft
            guard draft.forward != nil || !draft.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
            content = .compose(draft)
            if draft.channel == .teams {
                let row = allWorkRows.first { $0.id == draft.teamsThreadId }
                recipient = row?.channelOrWorkspace ?? row?.senderName ?? "Teams"
            } else {
                recipient = draft.to.split(separator: ",").first.map { $0.trimmingCharacters(in: .whitespaces) } ?? "Recipient"
            }
            discardComposeDraft()
        }

        scheduledMessages.append(ScheduledMessage(id: UUID().uuidString, recipient: recipient, content: content, sendAt: date))
        scheduledMessages.sort { $0.sendAt < $1.sendAt }
        await saveDraftsNow()
        startSendingScheduledMessages()
        showToast(ToastPayload(message: "Sends to \(recipient) \(SendLater.label(for: date)) if Copycat is running"))
    }

    /// Takes a message off the schedule and puts it back where it was written.
    func editScheduledMessage(id: String) async {
        guard !sendingScheduledIds.contains(id),
              let index = scheduledMessages.firstIndex(where: { $0.id == id }) else { return }
        let message = scheduledMessages.remove(at: index)
        returnToDrafts(message.content)
        await saveDraftsNow()
        isScheduledListOpen = false
        switch message.content {
        case .reply(let threadId, _, _):
            if openThreadId != threadId { jumpToThread(id: threadId) }
            focusReplyComposer()
        case .compose:
            openCompose()
        case .outlookChange:
            break
        }
    }

    func sendScheduledMessageNow(id: String) async {
        guard let message = scheduledMessages.first(where: { $0.id == id }) else { return }
        if let threadId = message.threadId, isSending(threadId: threadId) {
            showToast(ToastPayload(message: "A message is already sending to this conversation", isError: true))
            return
        }
        await send(message)
    }

    // MARK: Sending when it's time

    func startSendingScheduledMessages() {
        guard !inMemoryMode, scheduledSendTask == nil, !scheduledMessages.isEmpty else { return }
        scheduledSendTask = Task { [weak self] in
            // Without this, macOS may slow the timer of an app in the background by many minutes.
            let activity = ProcessInfo.processInfo.beginActivity(
                options: .userInitiatedAllowingIdleSystemSleep, reason: "Sending scheduled messages on time"
            )
            defer { ProcessInfo.processInfo.endActivity(activity) }
            while let next = self?.scheduledMessages.first?.sendAt {
                // Never sleeps long, so a Mac waking up or a changed clock is noticed quickly.
                let wait = min(15, max(0.5, next.timeIntervalSinceNow))
                try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
                await self?.sendDueMessages()
            }
            self?.scheduledSendTask = nil
        }
    }

    func sendDueMessages(now: Date = Date()) async {
        for message in scheduledMessages {
            switch SendLater.decision(sendAt: message.sendAt, now: now) {
            case .wait:
                continue
            case .send:
                await send(message)
            case .tooLate:
                await returnMissedMessage(message)
            }
        }
    }

    /// Stays on the schedule until it is queued or back as a draft, so a crash in between can't lose it.
    private func send(_ message: ScheduledMessage) async {
        // Only one message at a time goes to a conversation. This one waits on the schedule until the other is gone.
        if let threadId = message.threadId, isSending(threadId: threadId) { return }
        guard scheduledMessages.contains(where: { $0.id == message.id }),
              sendingScheduledIds.insert(message.id).inserted else { return }
        defer { sendingScheduledIds.remove(message.id) }
        switch message.content {
        case .reply(let threadId, let text, let replyAll):
            await sendReplyInBackground(text, threadId: threadId, replyAll: replyAll)
        case .compose(let draft):
            await sendComposeInBackground(draft, recipient: message.recipient)
        case .outlookChange:
            break
        }
        scheduledMessages.removeAll { $0.id == message.id }
        await saveDraftsNow()
    }

    private func returnMissedMessage(_ message: ScheduledMessage) async {
        guard !sendingScheduledIds.contains(message.id),
              let index = scheduledMessages.firstIndex(where: { $0.id == message.id }) else { return }
        scheduledMessages.remove(at: index)
        returnToDrafts(message.content)
        await saveDraftsNow()
        let reason = "Copycat wasn't running \(SendLater.label(for: message.sendAt))"
        showToast(ToastPayload(message: "Not sent to \(message.recipient): \(reason). It's back as a draft", isError: true))
        NotificationBridge.shared.postNotSent(
            to: message.recipient, reason: reason, text: message.text, threadId: message.threadId
        )
    }
}
