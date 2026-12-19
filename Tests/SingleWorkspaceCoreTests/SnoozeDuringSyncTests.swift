import Foundation
import Testing
@testable import SingleWorkspaceCore

@Suite("A snooze that ends during a sync still wakes the conversation")
struct SnoozeDuringSyncTests {
    private let received = Date().addingTimeInterval(-3600)

    private func thread(_ source: SourceKind, at date: Date) -> ThreadDetail {
        ThreadDetail(
            summary: InboxRowSummary(
                id: "\(source.rawValue)-1", source: source, scope: .work, bucket: .needsYou, replyState: .needsYourReply,
                priority: .medium, isUnread: true, senderName: "Maya Chen", title: "Budget", preview: "Can you approve this?",
                updatedAt: date
            ),
            whereLabel: "Maya Chen",
            messages: [MessageItem(id: "m1", threadId: "\(source.rawValue)-1", authorName: "Maya Chen", isFromUser: false,
                                   body: "Can you approve this?", timestamp: date)]
        )
    }

    @Test("It comes back to Needs reply, marked as woken", arguments: [SourceKind.outlook, .teams])
    func wakesAfterSync(source: SourceKind) async throws {
        let db = try LocalDatabase(path: ":memory:")
        let item = thread(source, at: received)
        try await db.upsertThreads([item])
        try await db.snoozeThread(threadId: item.id, until: Date().addingTimeInterval(-1))

        try await db.upsertThreads([item])

        #expect(try await db.wakeDueSnoozedThreads() == [item.id])
        let woken = try #require(await db.fetchThreadDetail(id: item.id)).summary
        #expect(woken.bucket == .needsYou)
        #expect(woken.whyBadge == "Snooze ended")
    }

    @Test("A new message during the snooze still brings it back at once")
    func newMessageEndsSnooze() async throws {
        let db = try LocalDatabase(path: ":memory:")
        let item = thread(.teams, at: received)
        try await db.upsertThreads([item])
        try await db.snoozeThread(threadId: item.id, until: Date().addingTimeInterval(3600))

        try await db.upsertThreads([thread(.teams, at: Date())])

        let after = try #require(await db.fetchThreadDetail(id: item.id)).summary
        #expect(after.bucket == .needsYou)
        #expect(after.snoozeUntil == nil)
    }
}
