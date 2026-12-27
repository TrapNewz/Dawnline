import Foundation

/// What the certificate allows that this copy of the app was signed with. The file comes with every app that is not from the App Store.
/// Dawnline and its widgets can only share something where both are allowed to, and only this file says what that place is called.
public struct SigningProfile: Equatable, Sendable {
    /// Folders for all apps of one maker, such as "group.example".
    public var groups: [String] = []
    /// The same for the keychain. It can end with a star, for all names that begin like that.
    public var keychain: [String] = []

    /// The file is a signed envelope with a property list in it as plain text.
    public init?(_ file: Data) {
        guard let start = file.range(of: Data("<?xml".utf8)), let end = file.range(of: Data("</plist>".utf8), in: start.lowerBound..<file.endIndex),
              let list = try? PropertyListSerialization.propertyList(from: file[start.lowerBound..<end.upperBound], format: nil) as? [String: Any],
              let rights = list["Entitlements"] as? [String: Any] else { return nil }
        groups = rights["com.apple.security.application-groups"] as? [String] ?? []
        keychain = rights["keychain-access-groups"] as? [String] ?? []
    }

    /// Names in the keychain to try, for both sides the same ones. Some signers copy the star as it is, others allow every name it stands for.
    public var keychainNames: [String] {
        keychain.filter { !$0.hasPrefix("com.apple.") }.flatMap { $0.hasSuffix(".*") ? [$0, $0.dropLast() + "app.dawnline.shared"] : [$0] }
    }
}
