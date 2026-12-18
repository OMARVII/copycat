import Foundation

/// Formats plain text into clean Microsoft Teams HTML with explicit `<p>&nbsp;</p>` paragraph spacers
/// and optional italic attribution footer.
public enum TeamsMessageFormatter {
    public static func formatHTML(_ plainText: String, footerText: String? = nil) -> String {
        let escaped = plainText
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")

        let paragraphs = escaped
            .components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .map { "<p>\($0.replacingOccurrences(of: "\n", with: "<br/>"))</p>" }

        var html = paragraphs.joined(separator: "<p>&nbsp;</p>")
        if let footerText, !footerText.isEmpty {
            let safeFooter = footerText
                .replacingOccurrences(of: "&", with: "&amp;")
                .replacingOccurrences(of: "<", with: "&lt;")
                .replacingOccurrences(of: ">", with: "&gt;")
            if !html.isEmpty { html += "<p>&nbsp;</p>" }
            html += "<p><em>\(safeFooter)</em></p>"
        }
        return html
    }
}

/// Manages work & opt-in personal connectors with strict scope isolation and honest connection state.
/// Personal connectors (WhatsApp, Gmail) stay uninstantiated (0 RAM / 0 tasks) until enabled, and NEVER seed fake messages.
public actor ConnectorRegistry {
    private let keychain: KeychainStore
    private let database: LocalDatabase
    private var states: [SourceKind: ConnectorHealth]

    public init(database: LocalDatabase, keychain: KeychainStore = KeychainStore()) {
        self.database = database
        self.keychain = keychain
        let hasWhatsApp = keychain.read(account: "connector.whatsapp") != nil
        let hasGmail = keychain.read(account: "connector.gmail") != nil
        self.states = [
            .orca: ConnectorHealth(source: .orca, enabled: true, state: .syncing, subtitle: "Checking local Orca runtime…", lastSyncedAt: nil, itemCount: 0),
            .teams: ConnectorHealth(source: .teams, enabled: false, state: .disconnected, subtitle: "Connect an M365 MCP server to sync & send Teams messages", lastSyncedAt: nil, itemCount: 0),
            .outlook: ConnectorHealth(source: .outlook, enabled: false, state: .disconnected, subtitle: "Connect an M365 MCP server to sync & reply to Outlook mail", lastSyncedAt: nil, itemCount: 0),
            .whatsapp: ConnectorHealth(
                source: .whatsapp,
                enabled: hasWhatsApp,
                state: hasWhatsApp ? .live : .disconnected,
                subtitle: hasWhatsApp ? "Personal plugin enabled · awaiting linked device bridge" : "Off by default · 0 MB RAM when disabled",
                lastSyncedAt: nil,
                itemCount: 0
            ),
            .gmail: ConnectorHealth(
                source: .gmail,
                enabled: hasGmail,
                state: hasGmail ? .live : .disconnected,
                subtitle: hasGmail ? "Personal plugin enabled · awaiting Google OAuth" : "Off by default · 0 MB RAM when disabled",
                lastSyncedAt: nil,
                itemCount: 0
            )
        ]
    }

    public func allHealth() -> [ConnectorHealth] {
        SourceKind.allCases.compactMap { states[$0] }
    }

    public func hasAnyPersonalConnectorEnabled() -> Bool {
        (states[.whatsapp]?.enabled ?? false) || (states[.gmail]?.enabled ?? false)
    }

    public func updateHealth(_ health: ConnectorHealth) {
        states[health.source] = health
    }

    public func connectPersonal(_ source: SourceKind, credentialHint: String = "enabled") async throws -> ConnectorHealth {
        precondition(source.scope == .personal, "Use work connector sync for core sources")
        try? keychain.save(secret: credentialHint, account: "connector.\(source.rawValue)")

        let subtitle = source == .whatsapp
            ? "Enabled in Personal scope · connect local WhatsApp bridge to sync"
            : "Enabled in Personal scope · connect Google OAuth to sync"

        let updated = ConnectorHealth(
            source: source,
            enabled: true,
            state: .live,
            subtitle: subtitle,
            lastSyncedAt: Date(),
            itemCount: 0
        )
        states[source] = updated
        return updated
    }

    public func disconnectPersonal(_ source: SourceKind, purgeCache: Bool = true) async throws -> ConnectorHealth {
        precondition(source.scope == .personal, "Only personal plugins can be purged via disconnectPersonal")
        keychain.delete(account: "connector.\(source.rawValue)")
        if purgeCache {
            try await database.purgeSource(source)
        }
        let updated = ConnectorHealth(
            source: source,
            enabled: false,
            state: .disconnected,
            subtitle: "Disconnected · Keychain & cache cleared",
            lastSyncedAt: nil,
            itemCount: 0
        )
        states[source] = updated
        return updated
    }
}
