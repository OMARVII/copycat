import Foundation
import Testing
@testable import SingleWorkspaceCore

@Suite("Many messages at once become one alert")
struct AlertSummaryTests {
    private func row(_ sender: String, minutesAgo: Double, source: SourceKind = .outlook, project: String? = nil) -> InboxRowSummary {
        InboxRowSummary(
            id: "\(sender)-\(minutesAgo)", source: source, scope: .work, bucket: .needsYou,
            replyState: .needsYourReply, priority: .high, isUnread: true, senderName: sender,
            projectName: project, title: "Release plan", preview: "Can you take a look?",
            updatedAt: Date(timeIntervalSince1970: 1_800_000_000 - minutesAgo * 60)
        )
    }

    @Test("Three messages still get their own alerts")
    func fewStaySeparate() {
        #expect(AlertSummary(for: []) == nil)
        #expect(AlertSummary(for: ["Maya Chen", "Sam Patel", "Alex Rivera"].map { row($0, minutesAgo: 1) }) == nil)
    }

    @Test("A summary names the newest senders first, each once")
    func namesNewestFirst() {
        let summary = AlertSummary(for: [
            row("Sam Patel", minutesAgo: 9), row("Maya Chen", minutesAgo: 1),
            row("Maya Chen", minutesAgo: 2), row("Jordan Lee", minutesAgo: 5)
        ])
        #expect(summary?.title == "4 items need you")
        #expect(summary?.body == "Maya Chen, Jordan Lee, Sam Patel")
    }

    @Test("More than three senders end with \"and others\", and agents go by project")
    func shortensLongLists() {
        let summary = AlertSummary(for: [
            row("Claude", minutesAgo: 1, source: .orca, project: "copycat"), row("Maya Chen", minutesAgo: 2),
            row("Sam Patel", minutesAgo: 3), row("Priya Nair", minutesAgo: 4)
        ])
        #expect(summary?.body == "copycat, Maya Chen, Sam Patel and others")
    }
}
