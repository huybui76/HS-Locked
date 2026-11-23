import CommonCrypto
import CShowLockCrypto
import Foundation
import Security

public struct PasswordHash: Codable, Equatable {
    static let iterations: UInt32 = 600_000
    static let byteCount = 32

    let salt: Data
    let digest: Data
    let rounds: UInt32
    private let numericPIN: Bool?

    public var usesPIN: Bool { numericPIN == true }

    init(salt: Data, digest: Data, rounds: UInt32, numericPIN: Bool? = nil) {
        self.salt = salt
        self.digest = digest
        self.rounds = rounds
        self.numericPIN = numericPIN
    }

    enum Failure: LocalizedError {
        case random, derivation, invalidRecord, invalidPIN
        var errorDescription: String? {
            switch self {
            case .random: return "Không tạo được salt ngẫu nhiên."
            case .derivation: return "Không tính được mã băm mật khẩu."
            case .invalidRecord: return "Mục xác thực HS Locked trong Keychain bị lỗi."
            case .invalidPIN: return "Mã PIN phải có ít nhất 4 chữ số từ 0 đến 9, tối đa 1024 chữ số."
            }
        }
    }

    public static func isValidPIN(_ pin: String) -> Bool {
        let digits = pin.utf8
        return (4...1024).contains(digits.count) && digits.allSatisfy { (48...57).contains($0) }
    }

    public static func makePIN(_ pin: String) throws -> Self {
        guard isValidPIN(pin) else { throw Failure.invalidPIN }
        return try make(pin, numericPIN: true)
    }

    static func make(_ password: String, numericPIN: Bool? = nil) throws -> Self {
        var salt = Data(count: byteCount)
        let status = salt.withUnsafeMutableBytes { buffer in
            SecRandomCopyBytes(kSecRandomDefault, buffer.count, buffer.baseAddress!)
        }
        guard status == errSecSuccess else { throw Failure.random }
        return try Self(salt: salt, digest: derive(password, salt: salt, rounds: iterations),
                        rounds: iterations, numericPIN: numericPIN)
    }

    public func validate() throws {
        guard salt.count == Self.byteCount, digest.count == Self.byteCount,
              (Self.iterations...2_000_000).contains(rounds) else {
            throw Failure.invalidRecord
        }
    }

    public func matches(_ password: String) throws -> Bool {
        try validate()
        if usesPIN, !Self.isValidPIN(password) { return false }
        return try Self.constantTimeEqual(digest, Self.derive(password, salt: salt, rounds: rounds))
    }

    static func derive(_ password: String, salt: Data, rounds: UInt32) throws -> Data {
        let passwordBytes = password.precomposedStringWithCanonicalMapping.utf8CString
        var output = Data(count: byteCount)
        let result = output.withUnsafeMutableBytes { output in
            salt.withUnsafeBytes { salt in
                passwordBytes.withUnsafeBufferPointer { bytes in
                    CCKeyDerivationPBKDF(
                        CCPBKDFAlgorithm(kCCPBKDF2),
                        bytes.baseAddress, bytes.count - 1,
                        salt.bindMemory(to: UInt8.self).baseAddress, salt.count,
                        CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                        rounds, output.bindMemory(to: UInt8.self).baseAddress, output.count
                    )
                }
            }
        }
        guard result == kCCSuccess else { throw Failure.derivation }
        return output
    }

    static func constantTimeEqual(_ left: Data, _ right: Data) -> Bool {
        guard left.count == right.count else { return false }
        return left.withUnsafeBytes { a in
            right.withUnsafeBytes { b in
                sl_equal(a.bindMemory(to: UInt8.self).baseAddress,
                         b.bindMemory(to: UInt8.self).baseAddress, a.count)
            }
        }
    }
}
