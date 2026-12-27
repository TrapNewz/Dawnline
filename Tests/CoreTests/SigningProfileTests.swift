import Foundation
import Testing
@testable import DawnlineCore

@Suite struct SigningProfileTests {
    /// Inside of a signature, as in the real file.
    private func file(_ rights: String) -> Data {
        Data([0x30, 0x82, 0xFF, 0x00, 0x3C]) + Data("""
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0"><dict><key>Name</key><string>Any</string><key>Entitlements</key><dict>\(rights)</dict></dict></plist>
        """.utf8) + Data([0x00, 0xA0, 0x82, 0xFE])
    }

    @Test func whatItAllows() throws {
        let both = try #require(SigningProfile(file("<key>com.apple.security.application-groups</key><array><string>group.one</string></array><key>keychain-access-groups</key><array><string>ABC123.*</string><string>com.apple.token</string></array>")))
        #expect(both.groups == ["group.one"] && both.keychainNames == ["ABC123.*", "ABC123.app.dawnline.shared"])
        let exact = try #require(SigningProfile(file("<key>keychain-access-groups</key><array><string>ABC123.app.shared</string></array>")))
        #expect(exact.groups.isEmpty && exact.keychainNames == ["ABC123.app.shared"])
        let nothing = try #require(SigningProfile(file("")))
        #expect(nothing.groups.isEmpty && nothing.keychainNames.isEmpty)
    }

    @Test func somethingElse() {
        #expect(SigningProfile(Data()) == nil && SigningProfile(Data("no list".utf8)) == nil)
        #expect(SigningProfile(Data("<?xml version=\"1.0\"?><plist><dict>".utf8)) == nil, "cut off")
    }
}
