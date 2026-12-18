import AppKit
import SingleWorkspaceCore
import SwiftUI

/// Native AppKit NSEvent monitor powering crisp keyboard-first triage across Inbox and Agents.
/// Respects active text inputs so typing never triggers single-key triage shortcuts.
@MainActor
final class KeyboardRouter {
    private var monitor: Any?
    private weak var controller: WorkspaceController?

    func install(controller: WorkspaceController) {
        self.controller = controller
        guard monitor == nil else { return }

        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, let controller = self.controller else { return event }
            return self.handle(event: event, controller: controller) ? nil : event
        }
    }

    func uninstall() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
    }

    private func isEditingText() -> Bool {
        guard let responder = NSApp.keyWindow?.firstResponder else { return false }
        return responder is NSTextView || responder is NSTextField
    }

    private func handle(event: NSEvent, controller: WorkspaceController) -> Bool {
        let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
        let chars = event.charactersIgnoringModifiers?.lowercased() ?? ""

        // Global Command shortcuts (work even inside text editors)
        if flags == .command && chars == "k" {
            controller.togglePalette()
            return true
        }
        if flags == [.command, .shift] && chars == "o" {
            controller.showOnboarding = false
            controller.destination = .agents
            controller.toggleOrcaViewMode()
            return true
        }
        if flags == [.command, .shift] && chars == "d" {
            controller.toggleTheme()
            return true
        }
        if flags == .command && event.keyCode == 36 { // ⌘↵ Send
            if controller.destination == .agents && controller.orcaViewMode == .unifiedFlow {
                if let targetId = controller.unifiedReplyTargetId ?? controller.filteredOrcaSessions.first?.id,
                   !controller.unifiedComposerText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Task { await controller.sendAgentReply(threadId: targetId, text: controller.unifiedComposerText) }
                    return true
                }
            }
            if let thread = controller.activeThread {
                if thread.summary.source == .orca {
                    if !controller.agentReplyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Task { await controller.sendAgentReply(threadId: thread.id, text: controller.agentReplyText) }
                        return true
                    }
                } else if !controller.draftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Task { await controller.sendHumanReply() }
                    return true
                }
            }
        }

        // Escape closes overlays, quick label picker, cancels sign-in, onboarding, or exits thread
        if event.keyCode == 53 {
            if controller.isOAuthModalVisible {
                controller.cancelSignInM365()
                return true
            }
            if controller.quickLabelTargetRow != nil {
                controller.closeQuickLabelPicker()
                return true
            }
            if controller.showShortcutsOverlay {
                controller.showShortcutsOverlay = false
                return true
            }
            if controller.isPaletteOpen {
                controller.closePalette()
                return true
            }
            if controller.isCreatingFolderInline {
                controller.isCreatingFolderInline = false
                controller.newFolderNameInput = ""
                return true
            }
            if controller.showOnboarding {
                controller.completeOnboarding()
                return true
            }
            if controller.composerExpanded {
                controller.composerExpanded = false
                NSApp.keyWindow?.makeFirstResponder(nil)
                return true
            }
            if controller.destination == .inbox && controller.openThreadId != nil {
                controller.closeThread()
                return true
            }
            return false
        }

        // Arrow navigation inside open Command Palette
        if controller.isPaletteOpen {
            if event.keyCode == 125 {
                controller.paletteSelectionIndex += 1
                return true
            }
            if event.keyCode == 126 {
                controller.paletteSelectionIndex = max(0, controller.paletteSelectionIndex - 1)
                return true
            }
            return false
        }

        // `?` toggles Keyboard Shortcuts overlay (Shift + `/`)
        if !isEditingText() && (event.characters == "?") {
            controller.showShortcutsOverlay.toggle()
            return true
        }

        // Do not intercept plain typing inside TextField / TextEditor
        if isEditingText() || !flags.isEmpty {
            return false
        }

        // Plain-key triage shortcuts
        switch chars {
        case "j":
            Task { await controller.stepThread(delta: 1) }
            return true
        case "k":
            Task { await controller.stepThread(delta: -1) }
            return true
        case "e":
            Task { await controller.markDone() }
            return true
        case "l":
            Task { await controller.snoozeLater() }
            return true
        case "f":
            controller.openQuickLabelPicker()
            return true
        case "s":
            Task { await controller.toggleStar() }
            return true
        case "z":
            Task { await controller.undoLastAction() }
            return true
        case "r":
            if controller.activeThread != nil {
                controller.composerExpanded = true
                controller.showKeyHUD("R", "Reply")
                return true
            }
            return false
        default:
            break
        }

        // Arrow / Return navigation
        switch event.keyCode {
        case 125:
            Task { await controller.stepThread(delta: 1) }
            return true
        case 126:
            Task { await controller.stepThread(delta: -1) }
            return true
        case 36:
            if controller.destination == .inbox && controller.openThreadId == nil,
               let row = controller.rows[safe: controller.selectedRowIndex] {
                Task { await controller.openThread(id: row.id) }
                return true
            }
            if controller.isSplitChannelDestination && controller.activeThread != nil {
                controller.composerExpanded = true
                return true
            }
            return false
        default:
            return false
        }
    }
}
