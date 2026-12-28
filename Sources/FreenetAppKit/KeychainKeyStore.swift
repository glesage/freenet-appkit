import Foundation
import Security

/// Keeps the node's secrets key in the iOS Keychain, on this device only: it
/// is never synced, and a backup restored on another phone does not have it.
/// It can be read once the phone has been unlocked after a restart, so the
/// node can also start while the screen is locked.
///
/// Get one from `NodeDirectories.keyStore`, so every data directory has its
/// own key.
public final class KeychainKeyStore: SecretKeyStore {
    private let service: String

    init(folder: String) {
        service = "org.freenet.appkit.node-key.\(folder)"
    }

    private func query(_ name: String) -> [CFString: Any] {
        [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: name,
            kSecAttrSynchronizable: false,
        ]
    }

    public func load(name: String) throws -> Data? {
        var query = query(name)
        query[kSecReturnData] = true
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        // Only a missing item is "no key". A locked phone is an error: the
        // node must not make a new key then.
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let key = item as? Data else {
            throw Self.failure("read", status)
        }
        return key
    }

    public func save(name: String, key: Data) throws {
        let values: [CFString: Any] = [
            kSecValueData: key,
            kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        // Fails when there is already a key, which must never be replaced.
        let status = SecItemAdd(query(name).merging(values) { $1 } as CFDictionary, nil)
        guard status == errSecSuccess else { throw Self.failure("write", status) }
    }

    private static func failure(_ action: String, _ status: OSStatus) -> SecretKeyStoreError {
        let text = SecCopyErrorMessageString(status, nil) as String? ?? "unknown error"
        return .Failed(reason: "Keychain \(action) failed: \(text) (\(status))")
    }
}
