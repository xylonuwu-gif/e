import Foundation
import CryptoKit
import LocalAuthentication

/// Handles the gallery password and Face ID unlock.
final class Vault: ObservableObject {
    @Published var isUnlocked = false
    @Published private(set) var hasPassword: Bool

    private var authenticating = false
    private let hashKey = "vaultHash"
    private let saltKey = "vaultSalt"
    private var defaults: UserDefaults { UserDefaults.standard }

    init() {
        hasPassword = UserDefaults.standard.data(forKey: "vaultHash") != nil
    }

    // MARK: Password

    func setPassword(_ password: String) {
        let salt = SymmetricKey(size: .bits128).withUnsafeBytes { Data($0) }
        defaults.set(salt, forKey: saltKey)
        defaults.set(Self.hash(password, salt: salt), forKey: hashKey)
        hasPassword = true
        isUnlocked = true
    }

    @discardableResult
    func unlock(with password: String) -> Bool {
        guard let salt = defaults.data(forKey: saltKey),
              let stored = defaults.data(forKey: hashKey) else { return false }
        if Self.hash(password, salt: salt) == stored {
            isUnlocked = true
            return true
        }
        return false
    }

    func lock() {
        isUnlocked = false
    }

    func reset() {
        defaults.removeObject(forKey: saltKey)
        defaults.removeObject(forKey: hashKey)
        hasPassword = false
        isUnlocked = false
    }

    private static func hash(_ password: String, salt: Data) -> Data {
        var digest = Data(SHA256.hash(data: salt + Data(password.utf8)))
        for _ in 0..<20000 {
            digest = Data(SHA256.hash(data: digest + salt))
        }
        return digest
    }

    // MARK: Face ID

    func authenticateIfNeeded() {
        guard hasPassword, !isUnlocked, !authenticating else { return }
        authenticating = true
        Task { @MainActor in
            let ok = await Vault.faceID()
            self.authenticating = false
            if ok { self.isUnlocked = true }
        }
    }

    private static func faceID() async -> Bool {
        let context = LAContext()
        context.localizedFallbackTitle = "Use password"
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else {
            return false
        }
        do {
            return try await context.evaluatePolicy(
                .deviceOwnerAuthenticationWithBiometrics,
                localizedReason: "Unlock your gallery")
        } catch {
            return false
        }
    }
}
