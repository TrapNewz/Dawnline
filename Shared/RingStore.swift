import DawnlineCore
import Foundation
import Security

/// Where Dawnline leaves what its widgets show. They are two programs, and iOS only lets them share a place that both were signed for.
/// Which one that is depends on how the app was installed, so it looks for itself: a common folder first, then the keychain. It writes to all that work.
/// Nothing in here leaves the iPhone.
enum RingStore {
    private struct Letter: Codable {
        var sent: Date
        var rings: Rings
    }

    private static let news = "dawnline-rings", receipt = "dawnline-rings-seen"

    /// The widgets are a part of the app, and some signers only put the file into the app itself.
    private static let profile: SigningProfile? = {
        let own = Bundle.main.bundleURL, app = own.pathExtension == "appex" ? own.deletingLastPathComponent().deletingLastPathComponent() : own
        return [own, app].lazy.compactMap { try? Data(contentsOf: $0.appending(path: "embedded.mobileprovision")) }.compactMap(SigningProfile.init).first
    }()

    private static let folders: [URL] = (["group.app.dawnline"] + (profile?.groups ?? [])).compactMap { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0) }

    static func write(_ rings: Rings) {
        guard let data = try? JSONEncoder().encode(Letter(sent: .now, rings: rings)) else { return }
        put(data, as: news)
    }

    /// The newest one, wherever it lies.
    static func read() -> Rings? {
        all(news).compactMap { try? JSONDecoder().decode(Letter.self, from: $0) }.max { $0.sent < $1.sent }?.rings
    }

    /// Written by the widgets, so that the app knows they found something.
    static func confirm() { put(Data("seen".utf8), as: receipt) }
    static var isConfirmed: Bool { !all(receipt).isEmpty }

    // MARK: The places

    private static func put(_ data: Data, as name: String) {
        for folder in folders { try? data.write(to: folder.appending(path: name), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]) }
        for group in profile?.keychainNames ?? [] {
            var item = query(name)
            item[kSecAttrAccessGroup as String] = group
            if SecItemUpdate(item as CFDictionary, [kSecValueData as String: data] as CFDictionary) == errSecItemNotFound {
                item[kSecValueData as String] = data
                // The widgets are also drawn while the iPhone is locked. It stays on this iPhone, and in no backup.
                item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
                SecItemAdd(item as CFDictionary, nil)
            }
        }
    }

    private static func all(_ name: String) -> [Data] {
        let files = folders.compactMap { try? Data(contentsOf: $0.appending(path: name)) }
        // Without the name of a group iOS looks in all this program may see.
        var item = query(name), found: CFTypeRef?
        item[kSecReturnData as String] = true
        item[kSecMatchLimit as String] = kSecMatchLimitAll
        guard SecItemCopyMatching(item as CFDictionary, &found) == errSecSuccess else { return files }
        return files + (found as? [Data] ?? [])
    }

    private static func query(_ name: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "app.dawnline.widgets", kSecAttrAccount as String: name]
    }
}
