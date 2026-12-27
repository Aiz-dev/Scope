import Foundation
import Security
import CommonCrypto

enum ScopeLock {
    // Keep the original Keychain account stable across login ID changes.
    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: (Bundle.main.bundleIdentifier ?? "Scope") + ".scope-lock.v1",
         kSecAttrAccount as String: "Scope"]
    }

    static func record() throws -> Data? {
        var request = query
        request[kSecReturnData as String] = true
        var value: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &value)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw LockError.keychain(status) }
        guard let data = value as? Data, data.count == 48 else { throw LockError.invalidRecord }
        return data
    }

    enum LockError: Error {
        case unavailable
        case stateChanged
        case invalidRecord
        case keychain(OSStatus)
    }

    // An unreadable record must never look like a new installation.
    struct LoginState {
        private(set) var available = false
        private(set) var setup = false
        private(set) var error = ""

        func canEdit(checking: Bool) -> Bool {
            available && !checking
        }

        func canSubmit(checking: Bool, hasID: Bool, hasPassword: Bool) -> Bool {
            canEdit(checking: checking) && hasID && hasPassword
        }

        mutating func recheck(clearing password: inout String) {
            password = ""
            do {
                setup = try ScopeLock.record() == nil
                available = true
                self.error = ""
            } catch {
                block(error)
            }
        }

        mutating func block(_ failure: Error) {
            setup = false
            available = false
            switch failure {
            case LockError.keychain(let status):
                let instruction: String
                switch status {
                case errSecMissingEntitlement:
                    instruction = "Scope の署名とキーチェーンのアクセス権を確認してください。"
                case errSecInteractionNotAllowed:
                    instruction = "端末のロックを解除してからキーチェーンを再確認してください。"
                case errSecDuplicateItem:
                    instruction = "設定済みの認証情報があります。キーチェーンを再確認してください。"
                case errSecNotAvailable:
                    instruction = "キーチェーンを利用できません。しばらくしてから再確認してください。"
                default:
                    instruction = "キーチェーンを利用できません。再確認しても続く場合はエラー番号を確認してください。"
                }
                error = "\(instruction)（\(status)）"
            case LockError.stateChanged:
                error = "認証情報の状態が変わりました。キーチェーンを再確認してから入力してください。"
            case LockError.invalidRecord:
                error = "保存された認証情報を読み取れません。上書きせずに停止しました。"
            default:
                error = "認証の準備を完了できませんでした。再確認してください。"
            }
        }
    }

    private static func verifier(_ password: String, salt: [UInt8]) throws -> [UInt8] {
        let bytes = Array(password.utf8)
        var output = [UInt8](repeating: 0, count: 32)
        let status = bytes.withUnsafeBytes { raw in
            CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), raw.bindMemory(to: Int8.self).baseAddress, bytes.count,
                                 salt, salt.count, CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), 600_000, &output, 32)
        }
        guard status == kCCSuccess else { throw LockError.unavailable }
        return output
    }

    static func authenticate(id: String, password: String, setup: Bool) throws -> Bool {
        guard id == "Scope", !password.isEmpty else { return false }
        if let data = try record() {
            guard !setup else { throw LockError.stateChanged }
            let actual = try verifier(password, salt: Array(data.prefix(16)))
            return zip(actual, data.suffix(32)).reduce(UInt8(0)) { $0 | ($1.0 ^ $1.1) } == 0
        }
        guard setup else { throw LockError.stateChanged }
        var salt = [UInt8](repeating: 0, count: 16)
        guard SecRandomCopyBytes(kSecRandomDefault, salt.count, &salt) == errSecSuccess else { throw LockError.unavailable }
        var item = query
        item[kSecValueData as String] = Data(salt + (try verifier(password, salt: salt)))
        item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let status = SecItemAdd(item as CFDictionary, nil)
        guard status == errSecSuccess else { throw LockError.keychain(status) }
        return true
    }
}
