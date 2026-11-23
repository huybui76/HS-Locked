import CoreGraphics
import Foundation

public struct HotKey: Codable, Equatable {
    public let keyCode: UInt32
    public let modifiers: UInt32
    public let label: String

    public init(keyCode: UInt32, modifiers: UInt32, label: String) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.label = label
    }

    public static let standard = Self(keyCode: 37, modifiers: 6400, label: "⌃⌥⌘L")
}

public struct OverlayAppearance: Codable, Equatable {
    public enum Background: Int, Codable {
        case hsLogo, custom, hidden
    }

    public enum ImageSize: Int, Codable, CaseIterable {
        case small = 144
        case medium = 240
        case large = 360
        case extraLarge = 480

        public func fitted(original: CGSize, within space: CGSize) -> CGSize {
            guard original.width > 0, original.height > 0 else { return CGSize(width: 0, height: 0) }
            let scale = min(CGFloat(rawValue) / max(original.width, original.height),
                            space.width / original.width, space.height / original.height)
            return CGSize(width: original.width * scale, height: original.height * scale)
        }
    }

    public static let fontSizes = Array(stride(from: 12, through: 72, by: 2))

    public var lineTwo = ""
    public var firstFontSize = 28
    public var secondFontSize = 18
    public var background = Background.hsLogo
    public var imageSize = ImageSize.medium

    public init() {}

    fileprivate var isValid: Bool {
        lineTwo.count <= 500 && Self.fontSizes.contains(firstFontSize) && Self.fontSizes.contains(secondFontSize)
    }
}

public struct Settings: Codable, Equatable {
    public static let defaultMessage = "Máy đang chạy show, xin đừng chạm."

    public var controls: [DisplayIdentity] = []
    public var protectedDisplays: [DisplayIdentity] = []
    public var allowSingleDisplay = false
    public var blur = false
    public var dim: Double = 0.85
    public var useBiometrics = false
    public var message: String = Self.defaultMessage
    public var hotKey = HotKey.standard
    public var appearance: OverlayAppearance?
    public var overlayAppearance: OverlayAppearance { appearance ?? OverlayAppearance() }

    public init() {}

    public func validate() throws {
        guard (0.25...0.95).contains(dim), !message.isEmpty, message.count <= 500,
              overlayAppearance.isValid else {
            throw SettingsStore.Failure.invalid
        }
    }
}

public struct SettingsStore {
    public enum Failure: LocalizedError {
        case invalid
        public var errorDescription: String? { "Cấu hình HS Locked không hợp lệ. Hãy lưu lại trong Cài đặt." }
    }

    let defaults: UserDefaults
    private let key = "settings.v1"

    public init(defaults: UserDefaults) { self.defaults = defaults }

    public func load() throws -> Settings {
        guard let data = defaults.data(forKey: key) else {
            if defaults.object(forKey: key) != nil { throw Failure.invalid }
            return Settings()
        }
        let settings: Settings
        do {
            settings = try PropertyListDecoder().decode(Settings.self, from: data)
        } catch {
            throw Failure.invalid
        }
        try settings.validate()
        return settings
    }

    public func save(_ settings: Settings) throws {
        try settings.validate()
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        defaults.set(try encoder.encode(settings), forKey: key)
    }
}
