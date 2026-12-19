import Foundation
import Testing
@testable import SingleWorkspaceCore

@Suite("Creating an Orca worktree gets enough time")
struct WorktreeLaunchTests {
    /// A stand-in for the Orca CLI that answers after `delay` seconds.
    private func makeCLI(delay: Double) throws -> String {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("orca-\(UUID().uuidString)")
        try "#!/bin/sh\nsleep \(delay)\necho '{\"ok\":true}'\n".write(to: url, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        return url.path
    }

    @Test("A slow launch succeeds even when it outlasts the query timeout")
    func slowLaunchSucceeds() async throws {
        let cli = try makeCLI(delay: 0.6)
        defer { try? FileManager.default.removeItem(atPath: cli) }
        let bridge = OrcaBridge(commandTimeoutSeconds: 0.2, worktreeTimeoutSeconds: 20, cliPath: cli)
        let result = await bridge.createWorktreeAgent(repoId: "repo", name: "fix login", agent: .claude, prompt: "").result
        #expect(result.delivered)
    }

    @Test("A launch that times out says to check Orca first")
    func timeoutIsExplained() async throws {
        let cli = try makeCLI(delay: 5)
        defer { try? FileManager.default.removeItem(atPath: cli) }
        let bridge = OrcaBridge(worktreeTimeoutSeconds: 0.2, cliPath: cli)
        let result = await bridge.createWorktreeAgent(repoId: "repo", name: "fix login", agent: .claude, prompt: "").result
        #expect(!result.delivered)
        #expect(result.message.contains("Check Orca"))
    }
}
