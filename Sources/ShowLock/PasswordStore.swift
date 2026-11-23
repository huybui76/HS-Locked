import Foundation
import Security
import ShowLockCore

struct PasswordStore {
    enum Failure: LocalizedError {
        case missing, needsPIN, oldPassword, confirmation, authorization, keychain(OSStatus)

        var errorDescription: String? {
            switch self {
            case .missing: return "Hãy đặt mã PIN trong Cài đặt trước khi khóa."
            case .needsPIN: return "Hãy dùng mật khẩu hiện tại để đặt mã PIN trong Cài đặt trước khi khóa."
            case .oldPassword: return "Mật khẩu hoặc mã PIN hiện tại không đúng."
            case .confirmation: return "Hai lần nhập mã PIN mới không khớp."
            case .authorization: return "Keychain cần cấp quyền cho bản HS Locked này. Hãy mở Cài đặt khi chưa chạy show."
            case .keychain(let status): return "Không truy cập được mục mật khẩu trong Keychain (\(status))."
            }
        }
    }

    private let service: String
    private let account = "unlock-password"
    private var item: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }

    init(service: String = (Bundle.main.bundleIdentifier ?? "vn.showlock.ShowLock") + ".password") {
        self.service = service
    }

    // The login Keychain works with ad-hoc signing. Its ACL can ask for approval
    // after a rebuild. Only Settings may show that prompt, never the lock action.
    func read(interactive: Bool = true) throws -> PasswordHash? {
        if interactive { return try readRecord() }
        var previous = DarwinBoolean(true)
        var status = SecKeychainGetUserInteractionAllowed(&previous)
        guard status == errSecSuccess else { throw Failure.keychain(status) }
        status = SecKeychainSetUserInteractionAllowed(false)
        guard status == errSecSuccess else { throw Failure.keychain(status) }
        defer { SecKeychainSetUserInteractionAllowed(previous.boolValue) }
        return try readRecord()
    }

    private func readRecord() throws -> PasswordHash? {
        var query = item
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var value: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &value)
        if status == errSecItemNotFound { return nil }
        if status == errSecInteractionNotAllowed || status == errSecAuthFailed { throw Failure.authorization }
        guard status == errSecSuccess, let data = value as? Data else { throw Failure.keychain(status) }
        let record = try PropertyListDecoder().decode(PasswordHash.self, from: data)
        try record.validate()
        return record
    }

    func change(old: String, new: String, confirmation: String) throws {
        guard new == confirmation else { throw Failure.confirmation }
        let existing = try read()
        if let existing, try !existing.matches(old) { throw Failure.oldPassword }
        let data = try PropertyListEncoder().encode(PasswordHash.makePIN(new))
        let updates = [kSecValueData as String: data]
        let status: OSStatus
        if existing != nil {
            status = SecItemUpdate(item as CFDictionary, updates as CFDictionary)
        } else {
            status = SecItemAdd(item.merging(updates) { _, new in new } as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw Failure.keychain(status) }
    }
}
