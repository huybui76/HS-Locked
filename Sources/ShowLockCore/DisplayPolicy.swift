import Foundation

public struct DisplayIdentity: Codable, Hashable {
    public let id: UInt32
    public let uuid: String?
    public let name: String
    public let width: Int
    public let height: Int

    public init(id: UInt32, uuid: String?, name: String, width: Int, height: Int) {
        self.id = id
        self.uuid = uuid
        self.name = name
        self.width = width
        self.height = height
    }

    public var label: String { "\(name)  ·  \(width) × \(height) px  ·  ID \(id)" }

    public func matchesControl(_ current: Self) -> Bool {
        // Display IDs can be reassigned, even to an identical monitor.
        guard let uuid, !uuid.isEmpty else { return false }
        return uuid == current.uuid
    }

    public func couldBeProtected(_ current: Self) -> Bool {
        matchesControl(current) || id == current.id ||
            (name == current.name && width == current.width && height == current.height)
    }
}

public enum DisplayPolicy {
    public enum Refusal: LocalizedError, Equatable {
        case noControl, protectedDisplay, singleDisplay, mirrored, ambiguous

        public var errorDescription: String? {
            switch self {
            case .noControl: return "Chưa có màn hình điều khiển đã chọn đang kết nối."
            case .protectedDisplay: return "Màn hình điều khiển có thể là màn hình LED. Kiểm tra lại vai trò trong Cài đặt."
            case .singleDisplay: return "Chỉ có một màn hình. Hãy cho phép phủ một màn hình trong Cài đặt."
            case .mirrored: return "Đang phản chiếu màn hình. Hãy chuyển sang chế độ màn hình mở rộng."
            case .ambiguous: return "Không phân biệt được các màn hình điều khiển. Hãy kiểm tra lại kết nối."
            }
        }
    }

    public static func select(controls: [DisplayIdentity], protected: [DisplayIdentity],
                       current: [DisplayIdentity], singleConsent: Bool, mirrored: Bool) throws -> [DisplayIdentity] {
        guard !mirrored else { throw Refusal.mirrored }
        let matches = current.filter { screen in controls.contains { $0.matchesControl(screen) } }
        guard !matches.isEmpty else { throw Refusal.noControl }
        let uuids = matches.compactMap(\.uuid)
        guard Set(uuids).count == matches.count else { throw Refusal.ambiguous }
        guard !matches.contains(where: { screen in protected.contains { $0.couldBeProtected(screen) } })
        else { throw Refusal.protectedDisplay }
        guard current.count != 1 || singleConsent else { throw Refusal.singleDisplay }
        return matches
    }

    public static func remaining(covered: [DisplayIdentity], protected: [DisplayIdentity],
                          current: [DisplayIdentity], mirrored: Bool) throws -> [DisplayIdentity] {
        guard !mirrored else { throw Refusal.mirrored }
        return current.filter { screen in
            covered.contains { $0.id == screen.id && $0.matchesControl(screen) } &&
                current.filter { screen.matchesControl($0) }.count == 1 &&
                !protected.contains { $0.couldBeProtected(screen) }
        }
    }
}
