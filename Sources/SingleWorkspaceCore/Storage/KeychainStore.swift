import Darwin
import Foundation
import Security

/// Native macOS Keychain store (Keychain-first) with an atomic, lock-synchronized POSIX `0600`
/// fallback ONLY if macOS Keychain rejects an ad-hoc unsigned local development binary.
public struct KeychainStore: Sendable {
    private static let fileLock = NSLock()

    private let service: String
    private let fallbackURL: URL?

    public init(service: String = "ai.singleworkspace.credentials", allowFileFallback: Bool = true) {
        self.service = service
        if allowFileFallback,
           let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            let folder = appSupport.appendingPathComponent("SingleWorkspace", isDirectory: true)
            let safeName = service.replacingOccurrences(of: "/", with: "_")
            self.fallbackURL = folder.appendingPathComponent(".\(safeName).vault")
        } else {
            self.fallbackURL = nil
        }
    }

    public func save(secret: String, account: String) throws {
        let data = Data(secret.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]

        // Prefer in-place SecItemUpdate first so macOS Keychain ACLs ("Always Allow") survive hourly token refreshes
        // and we never drop the existing credential if the update fails.
        let updateStatus = SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if updateStatus == errSecSuccess {
            removeFallback(account: account)
            return
        }

        let status: OSStatus
        if updateStatus == errSecItemNotFound {
            var attributes = query
            attributes[kSecValueData as String] = data
            status = SecItemAdd(attributes as CFDictionary, nil)
        } else {
            status = updateStatus
        }
        if status == errSecSuccess {
            removeFallback(account: account)
            return
        }

        // Only fall back when Keychain is unavailable (e.g. ad-hoc unsigned CLI test environments)
        if saveFallback(secret: secret, account: account) {
            return
        }
        throw KeychainError.osStatus(status)
    }

    public func read(account: String) -> String? {
        // Always prefer macOS Keychain first
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecSuccess, let data = result as? Data, let value = String(data: data, encoding: .utf8) {
            return value
        }
        return readFallback(account: account)
    }

    public func delete(account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
        removeFallback(account: account)
    }

    // MARK: - Lock-Synchronized Atomic POSIX 0600 Fallback (Never Exposed as 0644)

    private func loadFallbackMapLocked() -> [String: String] {
        guard let url = fallbackURL,
              let data = try? Data(contentsOf: url),
              let map = try? JSONDecoder().decode([String: String].self, from: data) else {
            return [:]
        }
        return map
    }

    private func writeFallbackMapLocked(_ map: [String: String]) -> Bool {
        guard let url = fallbackURL else { return false }
        let dir = url.deletingLastPathComponent()
        do {
            try FileManager.default.createDirectory(
                at: dir,
                withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700]
            )
            if map.isEmpty {
                try? FileManager.default.removeItem(at: url)
                return true
            }
            let data = try JSONEncoder().encode(map)
            let tmpPath = dir.appendingPathComponent(".tmp-\(UUID().uuidString)").path
            let fd = Darwin.open(tmpPath, O_WRONLY | O_CREAT | O_EXCL, S_IRUSR | S_IWUSR) // 0600 from birth
            guard fd >= 0 else { return false }

            let written: Bool = data.withUnsafeBytes { rawBuf in
                guard let base = rawBuf.baseAddress else { return true }
                var total = 0
                while total < rawBuf.count {
                    let n = Darwin.write(fd, base.advanced(by: total), rawBuf.count - total)
                    if n <= 0 { return false }
                    total += n
                }
                return true
            }
            _ = Darwin.fsync(fd)
            _ = Darwin.close(fd)

            guard written else {
                Darwin.unlink(tmpPath)
                return false
            }
            if Darwin.rename(tmpPath, url.path) != 0 {
                Darwin.unlink(tmpPath)
                return false
            }
            return true
        } catch {
            return false
        }
    }

    private func saveFallback(secret: String, account: String) -> Bool {
        Self.fileLock.lock()
        defer { Self.fileLock.unlock() }
        var map = loadFallbackMapLocked()
        map[account] = secret
        return writeFallbackMapLocked(map)
    }

    private func readFallback(account: String) -> String? {
        Self.fileLock.lock()
        defer { Self.fileLock.unlock() }
        return loadFallbackMapLocked()[account]
    }

    private func removeFallback(account: String) {
        Self.fileLock.lock()
        defer { Self.fileLock.unlock() }
        var map = loadFallbackMapLocked()
        guard map.removeValue(forKey: account) != nil else { return }
        _ = writeFallbackMapLocked(map)
    }
}

public enum KeychainError: Error, LocalizedError, Sendable {
    case osStatus(OSStatus)

    public var errorDescription: String? {
        switch self {
        case .osStatus(let code):
            "Keychain operation failed with OSStatus \(code)"
        }
    }
}
