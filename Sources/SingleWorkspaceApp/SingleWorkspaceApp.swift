import AppKit
import SingleWorkspaceCore
import SwiftUI

@MainActor
final class CopycatAppDelegate: NSObject, NSApplicationDelegate {
    static var openMainWindowHandler: (@MainActor () -> Void)?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        // Fallback safety net if SwiftUI scene deferred main window behind MenuBarExtra
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            if !NSApp.windows.contains(where: { $0.canBecomeMain && $0.isVisible }) {
                Self.openMainWindowHandler?()
            }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            if let existing = NSApp.windows.first(where: { $0.canBecomeMain }) {
                existing.makeKeyAndOrderFront(nil)
            } else {
                Self.openMainWindowHandler?()
            }
        }
        NSApp.activate(ignoringOtherApps: true)
        return true
    }
}

private struct MenuBarLabelView: View {
    @Bindable var controller: WorkspaceController
    @Environment(\.openWindow) private var openWindow
    @State private var didEnsureLaunchWindow = false

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "cat.fill")
            if controller.needsYouCount > 0 {
                Text("\(controller.needsYouCount)")
                    .monospacedDigit()
            }
        }
        .task {
            CopycatAppDelegate.openMainWindowHandler = {
                openWindow(id: "main")
                NSApp.activate(ignoringOtherApps: true)
            }
            guard !didEnsureLaunchWindow else { return }
            didEnsureLaunchWindow = true
            if !NSApp.windows.contains(where: { $0.canBecomeMain && $0.isVisible }) {
                openWindow(id: "main")
                NSApp.activate(ignoringOtherApps: true)
            }
        }
    }
}

@main
struct SingleWorkspaceApp: App {
    @NSApplicationDelegateAdaptor(CopycatAppDelegate.self) private var appDelegate
    @State private var controller = WorkspaceController()

    init() {
        FontLoader.registerBundledFonts()
        SnapshotVerifier.runIfRequested()
    }

    var body: some Scene {
        Window("Copycat", id: "main") {
            RootShellView(controller: controller)
                .frame(minWidth: 900, minHeight: 580)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1180, height: 740)
        .defaultLaunchBehavior(.presented)
        .restorationBehavior(.disabled)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Message…") {
                    controller.openCompose()
                }
                .keyboardShortcut("n", modifiers: .command)

                Button("Command Palette…") {
                    controller.togglePalette()
                }
                .keyboardShortcut("k", modifiers: .command)
            }
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") {
                    controller.dismissAllOverlays()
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
                    controller.dismissAllOverlays()
                    controller.showOnboarding = false
                    controller.destination = .agents
                }
                .keyboardShortcut("4", modifiers: .command)

                Button("Connections") {
                    controller.dismissAllOverlays()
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

                Button("New Orca Worktree Agent…") {
                    controller.openNewAgentModal()
                }
                .keyboardShortcut("t", modifiers: [.command, .shift])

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
            MenuBarPopoverView(controller: controller)
        } label: {
            MenuBarLabelView(controller: controller)
        }
        .menuBarExtraStyle(.window)
    }
}
