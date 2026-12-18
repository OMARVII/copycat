import SingleWorkspaceCore
import SwiftUI

// MARK: - Connections View (Auto-Detected Local MCP + OAuth 2.1 + Live Orca + Opt-In Personal Plugins)

struct ConnectionsView: View {
    @Bindable var controller: WorkspaceController
    @Environment(\.dream) private var p

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Connections")
                    .font(DreamFont.sans(16, weight: .medium))
                    .foregroundStyle(p.text)
                Spacer()
                Button("Sync All") {
                    Task { await controller.syncAllNow() }
                }
                .font(DreamFont.sans(12, weight: .medium))
                .foregroundStyle(p.dim)
                .padding(.horizontal, 10)
                .frame(height: 27)
                .background(p.wash)
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                .buttonStyle(.plain)
            }
            .frame(height: 52)
            .padding(.horizontal, 20)
            .overlay(alignment: .bottom) { Rectangle().fill(p.line).frame(height: 1) }

            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    // 1. Teams & Outlook via local or custom MCP server (OAuth 2.1)
                    VStack(alignment: .leading, spacing: 10) {
                        sectionHeader(
                            "TEAMS & OUTLOOK (MCP · OAUTH 2.1)",
                            subtitle: "Auto-detects MCP servers configured in Claude Code, Cursor, Codex, or Antigravity — or paste any Streamable HTTP MCP URL."
                        )

                        VStack(alignment: .leading, spacing: 14) {
                            HStack(spacing: 14) {
                                HStack(spacing: -4) {
                                    SourceTile(source: .teams, size: 26)
                                    SourceTile(source: .outlook, size: 26)
                                }
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 8) {
                                        Text("Teams & Outlook")
                                            .font(DreamFont.sans(14, weight: .medium))
                                            .foregroundStyle(p.text)
                                        Circle()
                                            .fill(controller.m365Auth.signedIn ? p.success : p.faint.opacity(0.45))
                                            .frame(width: 6, height: 6)
                                        Text(controller.m365Auth.signedIn ? "Connected" : "Not signed in")
                                            .font(DreamFont.sans(12))
                                            .foregroundStyle(controller.m365Auth.signedIn ? p.success : p.faint)
                                    }
                                    Text(controller.m365Auth.message)
                                        .font(DreamFont.sans(12.5))
                                        .foregroundStyle(p.dim)
                                }
                                Spacer()

                                if controller.m365Auth.signedIn {
                                    Button("Sync") {
                                        Task { await controller.syncM365(silent: false) }
                                    }
                                    .font(DreamFont.sans(12, weight: .medium))
                                    .foregroundStyle(p.text)
                                    .padding(.horizontal, 11)
                                    .frame(height: 28)
                                    .background(p.wash)
                                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                                    .buttonStyle(.plain)

                                    Button("Sign out") {
                                        Task { await controller.signOutM365() }
                                    }
                                    .font(DreamFont.sans(12))
                                    .foregroundStyle(p.danger)
                                    .padding(.horizontal, 10)
                                    .frame(height: 28)
                                    .background(p.dangerSoft)
                                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                                    .buttonStyle(.plain)
                                }
                            }

                            if !controller.discoveredMCPServers.isEmpty {
                                HStack(spacing: 6) {
                                    Text("Detected:")
                                        .font(DreamFont.sans(11.5))
                                        .foregroundStyle(p.faint)
                                    ForEach(controller.discoveredMCPServers.prefix(4)) { server in
                                        let active = controller.mcpServerURLInput == server.url
                                        Button {
                                            Task { await controller.selectDiscoveredMCPServer(server) }
                                        } label: {
                                            HStack(spacing: 5) {
                                                if active {
                                                    Circle().fill(p.accent).frame(width: 5, height: 5)
                                                }
                                                Text(server.name)
                                                    .font(DreamFont.mono(11, weight: active ? .medium : .regular))
                                                    .foregroundStyle(active ? p.text : p.dim)
                                            }
                                            .padding(.horizontal, 8)
                                            .frame(height: 22)
                                            .background(active ? p.washStrong : p.wash)
                                            .clipShape(Capsule())
                                        }
                                        .buttonStyle(.plain)
                                        .help("\(server.url) (\(server.detectedFrom))")
                                    }
                                    Spacer()
                                }
                            }

                            HStack(spacing: 8) {
                                TextField("https://your-mcp-server.example.com/mcp", text: $controller.mcpServerURLInput)
                                    .textFieldStyle(.plain)
                                    .font(DreamFont.mono(12))
                                    .foregroundStyle(p.text)
                                    .padding(.horizontal, 11)
                                    .frame(height: 32)
                                    .background(p.appSurface)
                                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(p.line, lineWidth: 1))

                                if !controller.m365Auth.signedIn {
                                    Button {
                                        Task { await controller.signInM365() }
                                    } label: {
                                        Text(controller.isSigningInM365
                                             ? "Signing in…"
                                             : (controller.m365Auth.configuredURL.isEmpty ? "Sign in" : "Sign in with \(controller.m365Auth.serverName)"))
                                            .font(DreamFont.sans(12, weight: .medium))
                                            .foregroundStyle(p.primaryButtonFg)
                                            .padding(.horizontal, 12)
                                            .frame(height: 32)
                                            .background(p.primaryButtonBg)
                                            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                                    }
                                    .buttonStyle(.plain)
                                    .fixedSize(horizontal: true, vertical: false)
                                    .disabled(controller.isSigningInM365)
                                } else {
                                    Button("Save URL") {
                                        Task {
                                            if await controller.saveMCPEndpointURL(controller.mcpServerURLInput) {
                                                controller.showToast(ToastPayload(message: "Saved MCP server URL"))
                                            }
                                        }
                                    }
                                    .font(DreamFont.sans(12, weight: .medium))
                                    .foregroundStyle(p.dim)
                                    .padding(.horizontal, 11)
                                    .frame(height: 32)
                                    .background(p.wash)
                                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .padding(16)
                        .background(p.appBg)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(p.line, lineWidth: 1))
                    }

                    // 2. Local Orca Runtime
                    VStack(alignment: .leading, spacing: 10) {
                        sectionHeader("ORCA AGENTS", subtitle: "Connects directly to your local Orca runtime and mirrors your project grouping.")

                        HStack(spacing: 14) {
                            SourceTile(source: .orca, harness: .antigravity, size: 28)
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 8) {
                                    Text("Orca Local Runtime")
                                        .font(DreamFont.sans(14, weight: .medium))
                                        .foregroundStyle(p.text)
                                    Circle()
                                        .fill(controller.orcaRuntimeConnected ? p.success : p.faint.opacity(0.45))
                                        .frame(width: 6, height: 6)
                                    Text(controller.orcaRuntimeConnected ? "Connected" : "Offline")
                                        .font(DreamFont.sans(12))
                                        .foregroundStyle(controller.orcaRuntimeConnected ? p.success : p.faint)
                                }
                                Text(controller.orcaStatusNote)
                                    .font(DreamFont.sans(12.5))
                                    .foregroundStyle(p.dim)
                            }
                            Spacer()
                            Button("Refresh") {
                                Task { await controller.syncOrcaLive(silent: false) }
                            }
                            .font(DreamFont.sans(12, weight: .medium))
                            .foregroundStyle(p.text)
                            .padding(.horizontal, 11)
                            .frame(height: 28)
                            .background(p.wash)
                            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                            .buttonStyle(.plain)
                        }
                        .padding(16)
                        .background(p.appBg)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(p.line, lineWidth: 1))
                    }

                    // 3. Opt-In Personal Plug-Ins
                    VStack(alignment: .leading, spacing: 10) {
                        sectionHeader("PERSONAL PLUG-INS (OPT-IN)", subtitle: "Off by default (0 MB RAM when disabled). Isolated in Personal scope, disconnectable in one click.")
                        let personalConns = controller.connectors.filter { $0.source.scope == .personal }
                        VStack(spacing: 0) {
                            ForEach(Array(personalConns.enumerated()), id: \.element.id) { idx, conn in
                                HStack(spacing: 14) {
                                    SourceTile(source: conn.source, size: 26)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(conn.source.fullConnectorName)
                                            .font(DreamFont.sans(13.5, weight: .medium))
                                            .foregroundStyle(p.text)
                                        Text(conn.subtitle)
                                            .font(DreamFont.sans(12))
                                            .foregroundStyle(p.faint)
                                    }
                                    Spacer()
                                    Button {
                                        Task { await controller.togglePersonalConnector(conn.source) }
                                    } label: {
                                        Text(conn.enabled ? "Disconnect" : "Enable")
                                            .font(DreamFont.sans(12, weight: .medium))
                                            .foregroundStyle(conn.enabled ? p.danger : p.text)
                                            .padding(.horizontal, 11)
                                            .frame(height: 27)
                                            .background(conn.enabled ? p.dangerSoft : p.wash)
                                            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 13)
                                .overlay(alignment: .bottom) {
                                    if idx < personalConns.count - 1 {
                                        Rectangle().fill(p.lineSubtle).frame(height: 1).padding(.horizontal, 16)
                                    }
                                }
                            }
                        }
                        .background(p.appBg)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(p.line, lineWidth: 1))
                    }
                }
                .frame(maxWidth: 700, alignment: .leading)
                .padding(.horizontal, 36)
                .padding(.vertical, 24)
                .frame(maxWidth: .infinity)
            }
        }
        .background(p.appBg)
    }

    private func sectionHeader(_ title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(DreamFont.mono(10, weight: .medium))
                .tracking(0.8)
                .foregroundStyle(p.faint)
            Text(subtitle)
                .font(DreamFont.sans(12.5))
                .foregroundStyle(p.dim)
        }
    }
}

// MARK: - Calm Settings View

struct SettingsView: View {
    @Bindable var controller: WorkspaceController
    @Environment(\.dream) private var p

    @State private var newRuleNote: String = ""
    @State private var newRuleKeyword: String = ""
    @State private var newRuleBucket: InboxBucket = .needsYou

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Settings")
                    .font(DreamFont.sans(16, weight: .medium))
                    .foregroundStyle(p.text)
                Spacer()
                Button("Setup Guide") {
                    controller.reopenOnboarding()
                }
                .font(DreamFont.sans(12))
                .foregroundStyle(p.dim)
                .padding(.horizontal, 10)
                .frame(height: 26)
                .background(p.wash)
                .clipShape(RoundedRectangle(cornerRadius: 6.5, style: .continuous))
                .buttonStyle(.plain)
            }
            .frame(height: 52)
            .padding(.horizontal, 20)
            .overlay(alignment: .bottom) { Rectangle().fill(p.line).frame(height: 1) }

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    // Appearance
                    HStack {
                        Text("Appearance")
                            .font(DreamFont.sans(13.5, weight: .medium))
                            .foregroundStyle(p.text)
                        Spacer()
                        HStack(spacing: 4) {
                            ForEach(ThemeMode.allCases) { mode in
                                Button(mode.label) {
                                    controller.themeMode = mode
                                }
                                .font(DreamFont.sans(12, weight: controller.themeMode == mode ? .medium : .regular))
                                .foregroundStyle(controller.themeMode == mode ? p.text : p.dim)
                                .padding(.horizontal, 12)
                                .frame(height: 26)
                                .background(controller.themeMode == mode ? p.washStrong : Color.clear)
                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(14)
                    .background(p.appBg)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(p.line, lineWidth: 1))

                    // Triage rules
                    VStack(alignment: .leading, spacing: 10) {
                        Text("TRIAGE RULES")
                            .font(DreamFont.mono(10, weight: .medium))
                            .tracking(0.8)
                            .foregroundStyle(p.faint)

                        HStack(spacing: 8) {
                            TextField("Note (e.g. Keep security alerts in Needs reply)", text: $newRuleNote)
                                .textFieldStyle(.plain)
                                .font(DreamFont.sans(13))
                                .padding(.horizontal, 10)
                                .frame(height: 31)
                                .background(p.appSurface)
                                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(p.line, lineWidth: 1))

                            TextField("Keyword", text: $newRuleKeyword)
                                .textFieldStyle(.plain)
                                .font(DreamFont.mono(12))
                                .padding(.horizontal, 10)
                                .frame(width: 120, height: 31)
                                .background(p.appSurface)
                                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(p.line, lineWidth: 1))

                            Picker("", selection: $newRuleBucket) {
                                Text("Needs reply").tag(InboxBucket.needsYou)
                                Text("Muted").tag(InboxBucket.hidden)
                            }
                            .labelsHidden()
                            .frame(width: 112)

                            Button("Add") {
                                Task {
                                    await controller.addTriageRule(note: newRuleNote, keyword: newRuleKeyword, bucket: newRuleBucket)
                                    newRuleNote = ""
                                    newRuleKeyword = ""
                                }
                            }
                            .font(DreamFont.sans(12, weight: .medium))
                            .foregroundStyle(p.primaryButtonFg)
                            .padding(.horizontal, 12)
                            .frame(height: 31)
                            .background(p.primaryButtonBg)
                            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                            .buttonStyle(.plain)
                        }

                        if !controller.triageRules.isEmpty {
                            VStack(spacing: 0) {
                                ForEach(controller.triageRules) { rule in
                                    HStack(spacing: 10) {
                                        Circle()
                                            .fill(rule.targetBucket == .needsYou ? p.accent : p.faint)
                                            .frame(width: 5.5, height: 5.5)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(rule.note)
                                                .font(DreamFont.sans(13))
                                                .foregroundStyle(p.text)
                                            Text("\"\(rule.matchKeyword)\" → \(rule.targetBucket.label)")
                                                .font(DreamFont.sans(11.5))
                                                .foregroundStyle(p.faint)
                                        }
                                        Spacer()
                                        Button {
                                            Task { await controller.deleteTriageRule(id: rule.id) }
                                        } label: {
                                            Image(systemName: "xmark")
                                                .font(.system(size: 10, weight: .semibold))
                                                .foregroundStyle(p.faint)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 10)
                                    .overlay(alignment: .bottom) { Rectangle().fill(p.lineSubtle).frame(height: 1) }
                                }
                            }
                            .background(p.appBg)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(p.line, lineWidth: 1))
                        }
                    }

                    // Learned Gmail-style Auto-Label Rules
                    if !controller.folderRules.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("AUTO-LABEL RULES")
                                .font(DreamFont.mono(10, weight: .medium))
                                .tracking(0.8)
                                .foregroundStyle(p.faint)

                            VStack(spacing: 0) {
                                ForEach(Array(controller.folderRules.enumerated()), id: \.element.id) { idx, rule in
                                    HStack(spacing: 10) {
                                        Circle()
                                            .fill(controller.folder(for: rule.folderId)?.swatchColor(in: p) ?? p.accent)
                                            .frame(width: 6, height: 6)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text("Auto-label \(rule.displayLabel)")
                                                .font(DreamFont.sans(13))
                                                .foregroundStyle(p.text)
                                            Text("→ \(controller.folderName(for: rule.folderId) ?? "Label")")
                                                .font(DreamFont.sans(11.5))
                                                .foregroundStyle(p.faint)
                                        }
                                        Spacer()
                                        Button {
                                            Task { await controller.deleteFolderRule(id: rule.id) }
                                        } label: {
                                            Image(systemName: "xmark")
                                                .font(.system(size: 10, weight: .semibold))
                                                .foregroundStyle(p.faint)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 10)
                                    .overlay(alignment: .bottom) {
                                        if idx < controller.folderRules.count - 1 {
                                            Rectangle().fill(p.lineSubtle).frame(height: 1)
                                        }
                                    }
                                }
                            }
                            .background(p.appBg)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(p.line, lineWidth: 1))
                        }
                    }

                    // Quiet Local Storage & Diagnostics
                    VStack(alignment: .leading, spacing: 10) {
                        Text("LOCAL STORAGE & MEMORY")
                            .font(DreamFont.mono(10, weight: .medium))
                            .tracking(0.8)
                            .foregroundStyle(p.faint)

                        HStack(spacing: 12) {
                            metricCard(title: "Physical RAM", value: String(format: "%.1f MB", controller.memoryFootprintMB))
                            metricCard(title: "Local Index", value: "\(controller.dbStats.totalThreads) threads")
                            metricCard(title: "SQLite Size", value: "\(max(1, (controller.dbStats.dbFileBytes + controller.dbStats.walFileBytes) / 1024)) KB")
                        }

                        HStack(spacing: 8) {
                            Button("Refresh") {
                                controller.refreshTelemetry()
                            }
                            .font(DreamFont.sans(12))
                            .foregroundStyle(p.dim)
                            .padding(.horizontal, 10)
                            .frame(height: 26)
                            .background(p.wash)
                            .clipShape(RoundedRectangle(cornerRadius: 6.5, style: .continuous))
                            .buttonStyle(.plain)

                            Button("Compact Database") {
                                Task { await controller.trimMemoryAndCheckpoint() }
                            }
                            .font(DreamFont.sans(12))
                            .foregroundStyle(p.dim)
                            .padding(.horizontal, 10)
                            .frame(height: 26)
                            .background(p.wash)
                            .clipShape(RoundedRectangle(cornerRadius: 6.5, style: .continuous))
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(maxWidth: 700, alignment: .leading)
                .padding(.horizontal, 36)
                .padding(.vertical, 24)
                .frame(maxWidth: .infinity)
            }
        }
        .background(p.appBg)
        .onAppear { controller.refreshTelemetry() }
    }

    private func metricCard(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(DreamFont.sans(11.5))
                .foregroundStyle(p.faint)
            Text(value)
                .font(DreamFont.sans(17, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(p.text)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(p.appBg)
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(p.line, lineWidth: 1))
    }
}
