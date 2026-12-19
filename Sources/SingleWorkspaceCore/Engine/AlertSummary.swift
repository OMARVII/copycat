import Foundation

/// One alert that stands in for many that arrived together.
public struct AlertSummary: Equatable, Sendable {
    public let title: String
    public let body: String

    /// Nil when there are few enough rows to alert for each one.
    public init?(for rows: [InboxRowSummary]) {
        guard rows.count > 3 else { return nil }
        var names: [String] = []
        for row in rows.sorted(by: { $0.updatedAt > $1.updatedAt }) {
            let name = row.source == .orca ? (row.projectName ?? "Orca") : row.senderName
            if !names.contains(name) { names.append(name) }
        }
        title = "\(rows.count) items need you"
        body = names.prefix(3).joined(separator: ", ") + (names.count > 3 ? " and others" : "")
    }
}
