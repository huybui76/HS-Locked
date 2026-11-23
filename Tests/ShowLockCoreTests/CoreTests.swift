import CoreGraphics
import Foundation
import Testing
@testable import ShowLockCore

@Suite struct CoreTests {
    @Test func testPBKDF2SHA256KnownVector() throws {
        let result = try PasswordHash.derive("password", salt: Data("salt".utf8), rounds: 2)
        let hex = result.map { String(format: "%02x", $0) }.joined()
        #expect(hex == "ae4d0c95af6b46d32d0adff928f06dd02a303f8ef3c251dfd6e2d85a95474c43")
    }

    @Test func testPasswordVerificationAndRandomSalt() throws {
        let first = try PasswordHash.make("mật khẩu sân khấu")
        let second = try PasswordHash.make("mật khẩu sân khấu")
        #expect(first.salt != second.salt)
        #expect(first.salt.count == 32)
        #expect(first.digest.count == 32)
        #expect(first.rounds == 600_000)
        #expect(try first.matches("mật khẩu sân khấu"))
        #expect(try first.matches("mật khẩu sân khấu".decomposedStringWithCanonicalMapping))
        #expect(try !first.matches("mật khẩu sân khấu!"))
        #expect(PasswordHash.constantTimeEqual(Data([0, 1, 2]), Data([0, 1, 2])))
        #expect(!PasswordHash.constantTimeEqual(Data([0, 1, 2]), Data([1, 1, 2])))
        #expect(!PasswordHash.constantTimeEqual(Data([0, 1, 2]), Data([0, 1, 3])))
        #expect(!PasswordHash.constantTimeEqual(Data([0]), Data([0, 0])))
    }

    @Test func testOnlyFourOrMoreASCIIDigitsAreAllowedForNewPINs() throws {
        for invalid in ["", "123", "1234a", "1234 ", "１２３４", "١٢٣٤", String(repeating: "1", count: 1025)] {
            #expect(throws: (any Error).self) { try PasswordHash.makePIN(invalid) }
        }
        let pin = try PasswordHash.makePIN("0123")
        #expect(pin.usesPIN)
        #expect(try pin.matches("0123"))
        #expect(try !pin.matches("123"))
        #expect(PasswordHash.isValidPIN("012345"))
        #expect(PasswordHash.isValidPIN(String(repeating: "1", count: 1024)))
        let data = try PropertyListEncoder().encode(pin)
        let restored = try PropertyListDecoder().decode(PasswordHash.self, from: data)
        #expect(restored == pin)
    }

    @Test func testLegacyPasswordCanStillAuthorizeAPINChange() throws {
        struct LegacyRecord: Codable {
            let salt: Data
            let digest: Data
            let rounds: UInt32
        }
        let old = try PasswordHash.make("mật khẩu cũ")
        let data = try PropertyListEncoder().encode(LegacyRecord(salt: old.salt, digest: old.digest, rounds: old.rounds))
        let restored = try PropertyListDecoder().decode(PasswordHash.self, from: data)
        #expect(!restored.usesPIN)
        #expect(try restored.matches("mật khẩu cũ"))
    }

    @Test func testCorruptPasswordRecordRejectedBeforeHashing() {
        let record = PasswordHash(salt: Data(repeating: 0, count: 32),
                                  digest: Data(repeating: 0, count: 32), rounds: 500_000)
        #expect(throws: (any Error).self) { try record.validate() }
    }

    @Test func testFiveFailuresStartThirtySecondDelayAndResetBatch() {
        var attempts = AttemptPolicy()
        for _ in 0..<4 { attempts.recordFailure(at: 100) }
        #expect(attempts.remaining(at: 100) == 0)
        attempts.recordFailure(at: 100)
        #expect(attempts.remaining(at: 100) == 30)
        #expect(attempts.remaining(at: 129.1) == 1)
        #expect(attempts.remaining(at: 130) == 0)
        for _ in 0..<4 { attempts.recordFailure(at: 131) }
        #expect(attempts.remaining(at: 131) == 0)
        attempts.recordFailure(at: 131)
        #expect(attempts.remaining(at: 131) == 30)
    }

    private let control = DisplayIdentity(id: 1, uuid: "control", name: "LCD", width: 3024, height: 1964)
    private let led = DisplayIdentity(id: 2, uuid: "led", name: "LED", width: 1920, height: 1080)
    private let spare = DisplayIdentity(id: 3, uuid: "spare", name: "Monitor", width: 1920, height: 1080)

    @Test func testDisplayRequiresControlAndSingleDisplayConsent() throws {
        #expect(throws: (any Error).self) { try DisplayPolicy.select(controls: [], protected: [led], current: [control, led],
                                                       singleConsent: false, mirrored: false) }
        #expect(throws: (any Error).self) { try DisplayPolicy.select(controls: [control], protected: [led], current: [led],
                                                       singleConsent: true, mirrored: false) }
        #expect(throws: (any Error).self) { try DisplayPolicy.select(controls: [control], protected: [led], current: [control],
                                                       singleConsent: false, mirrored: false) }
        #expect(try DisplayPolicy.select(controls: [control], protected: [led], current: [control],
                                         singleConsent: true, mirrored: false) == [control])
    }

    @Test func testDisplayResolvesStableUUIDAndRejectsReusedID() throws {
        let moved = DisplayIdentity(id: 5, uuid: "control", name: "LCD", width: 1920, height: 1080)
        let replacement = DisplayIdentity(id: 1, uuid: "other", name: "LCD", width: 3024, height: 1964)
        #expect(try DisplayPolicy.select(controls: [control], protected: [led],
                                         current: [replacement, led, moved],
                                         singleConsent: false, mirrored: false) == [moved])
        #expect(throws: (any Error).self) { try DisplayPolicy.select(controls: [control], protected: [led],
                                                       current: [replacement, led], singleConsent: false, mirrored: false) }
    }

    @Test func testDisplayRejectsProtectedAndMirroredScreens() {
        #expect(throws: DisplayPolicy.Refusal.protectedDisplay) { try DisplayPolicy.select(controls: [control, led], protected: [led],
                                                       current: [control, led], singleConsent: false, mirrored: false) }
        #expect(throws: (any Error).self) { try DisplayPolicy.select(controls: [control], protected: [led],
                                                       current: [control, led], singleConsent: false, mirrored: true) }
        let ambiguous = DisplayIdentity(id: 4, uuid: "other", name: led.name, width: led.width, height: led.height)
        #expect(throws: DisplayPolicy.Refusal.protectedDisplay) { try DisplayPolicy.select(controls: [ambiguous], protected: [led],
                                                       current: [control, ambiguous], singleConsent: false, mirrored: false) }
    }

    @Test func testHotplugDoesNotAddScreensOrUseReidentifiedHandle() throws {
        #expect(try DisplayPolicy.remaining(covered: [control], protected: [led],
                                            current: [control, led, spare], mirrored: false) == [control])
        #expect(try DisplayPolicy.remaining(covered: [control], protected: [led],
                                            current: [control], mirrored: false) == [control])
        let returning = DisplayIdentity(id: 6, uuid: "control", name: "LCD", width: 3024, height: 1964)
        #expect(try DisplayPolicy.remaining(covered: [control], protected: [led],
                                            current: [returning, led], mirrored: false) == [])
        #expect(try DisplayPolicy.remaining(covered: [control], protected: [led],
                                            current: [led, spare], mirrored: false) == [])
    }

    @Test func testPortraitArtworkUsesLongestEdgeAndFitsDisplay() {
        let portrait = CGSize(width: 200, height: 600)
        let space = CGSize(width: 560, height: 378)
        let small = OverlayAppearance.ImageSize.small.fitted(original: portrait, within: space)
        let medium = OverlayAppearance.ImageSize.medium.fitted(original: portrait, within: space)
        let extraLarge = OverlayAppearance.ImageSize.extraLarge.fitted(original: portrait, within: space)
        #expect(small.width == 48 && small.height == 144)
        #expect(medium.width == 80 && medium.height == 240)
        #expect(extraLarge.width == 126 && extraLarge.height == 378)
    }

    @Test func testAppearanceDefaultsForExistingSettingsAndRoundTrips() throws {
        let previous = Settings()
        let encoder = PropertyListEncoder()
        let decoder = PropertyListDecoder()
        let saved = try decoder.decode(Settings.self, from: encoder.encode(previous))
        #expect(saved.overlayAppearance.background == .hsLogo)
        #expect(saved.overlayAppearance.imageSize == .medium)
        #expect(saved.overlayAppearance.lineTwo.isEmpty)
        var customized = saved
        var appearance = customized.overlayAppearance
        appearance.lineTwo = "Liên hệ điều khiển"
        appearance.firstFontSize = 44
        appearance.secondFontSize = 16
        appearance.background = .custom
        appearance.imageSize = .large
        customized.appearance = appearance
        try customized.validate()
        #expect(try decoder.decode(Settings.self, from: encoder.encode(customized)) == customized)

        appearance.secondFontSize = 0
        customized.appearance = appearance
        #expect(throws: SettingsStore.Failure.self) { try customized.validate() }
    }

    @Test func testConfigurationRoundTripAndDefaults() throws {
        let suite = "ShowLock.tests." + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SettingsStore(defaults: defaults)
        let defaultSettings = try store.load()
        #expect(!defaultSettings.allowSingleDisplay)
        #expect(!defaultSettings.useBiometrics)
        #expect(!defaultSettings.blur)
        #expect(defaultSettings.dim == 0.85)
        #expect(defaultSettings.controls.isEmpty)
        var settings = defaultSettings
        settings.controls = [control]
        settings.protectedDisplays = [led]
        settings.allowSingleDisplay = true
        settings.blur = true
        settings.dim = 0.51
        settings.message = "Đang chạy show"
        settings.hotKey = HotKey(keyCode: 12, modifiers: 768, label: "⌘⇧Q")
        settings.useBiometrics = true
        try store.save(settings)
        #expect(try SettingsStore(defaults: defaults).load() == settings)
    }
}
