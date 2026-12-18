import AppKit
import SingleWorkspaceCore
import SwiftUI

@main
struct SingleWorkspaceApp: App {
    @State private var controller = WorkspaceController()

    init() {
        FontLoader.registerBundledFonts()
        SnapshotVerifier.runIfRequested()
    }

    var body: some Scene {
        WindowGroup("Copycat") {
            RootShellView(controller: controller)
                .frame(minWidth: 900, minHeight: 580)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1180, height: 740)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Command Palette…") {
                    controller.togglePalette()
                }
                .keyboardShortcut("k", modifiers: .command)
            }
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") {
                    controller.showOnboarding = false
                    controller.destination = .settings
                }
                .keyboardShortcut(",", modifiers: .command)
            }
            CommandMenu("Copycat") {
                Button("All Inbox") {
                    controller.selectInboxRoot()
                }
                .keyboardShortcut("1", modifiers: .command)

                Button("Teams") {
                    controller.selectTeamsView()
                }
                .keyboardShortcut("2", modifiers: .command)

                Button("Outlook") {
                    controller.selectOutlookView()
                }
                .keyboardShortcut("3", modifiers: .command)

                Button("Agents") {
                    controller.showOnboarding = false
                    controller.destination = .agents
                }
                .keyboardShortcut("4", modifiers: .command)

                Button("Connections") {
                    controller.showOnboarding = false
                    controller.destination = .connections
                }
                .keyboardShortcut("5", modifiers: .command)

                Divider()

                Button("New Label…") {
                    controller.sidebarCollapsed = false
                    controller.foldersSectionExpanded = true
                    controller.isCreatingFolderInline = true
                    controller.newFolderNameInput = ""
                }
                .keyboardShortcut("n", modifiers: [.command, .shift])

                Button("Switch Agent View (By Project / Unified Flow)") {
                    controller.showOnboarding = false
                    controller.destination = .agents
                    controller.toggleOrcaViewMode()
                }
                .keyboardShortcut("o", modifiers: [.command, .shift])

                Button("Toggle Light / Dark Theme") {
                    controller.toggleTheme()
                }
                .keyboardShortcut("d", modifiers: [.command, .shift])

                Button("Sync Workspace") {
                    Task { await controller.syncAllNow() }
                }
                .keyboardShortcut("r", modifiers: [.command, .shift])

                Divider()

                Button("Keyboard Shortcuts") {
                    controller.showShortcutsOverlay.toggle()
                }

                Button("Open Setup Guide…") {
                    controller.reopenOnboarding()
                }
            }
        }

        MenuBarExtra {
            Text("Needs reply: \(controller.needsYouCount)")
            Text("Active agents: \(controller.activeOrcaAttentionCount)")
            Divider()
            Button("Open Copycat") {
                NSApp.activate(ignoringOtherApps: true)
                NSApp.windows.first(where: { $0.canBecomeMain })?.makeKeyAndOrderFront(nil)
            }
            Button("Sync Now") {
                Task { await controller.syncAllNow() }
            }
            Divider()
            Button("Quit Copycat") {
                NSApplication.shared.terminate(nil)
            }
            .keyboardShortcut("q", modifiers: .command)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "cat.fill")
                if controller.needsYouCount > 0 {
                    Text("\(controller.needsYouCount)")
                        .monospacedDigit()
                }
            }
        }
    }
}
