import Foundation
import LocalAuthentication
import CryptoKit

final class LockManager: ObservableObject {
    @Published var isUnlocked = false
    private let pinKey = "vault_pin_hash"

    var hasPIN: Bool { UserDefaults.standard.string(forKey: pinKey) != nil }

    func setPIN(_ pin: String) {
        UserDefaults.standard.set(hash(pin), forKey: pinKey)
        isUnlocked = true
    }

    func checkPIN(_ pin: String) -> Bool {
        guard let saved = UserDefaults.standard.string(forKey: pinKey) else { return false }
        let ok = saved == hash(pin)
        if ok { isUnlocked = true }
        return ok
    }

    func unlockWithFaceID() {
        let ctx = LAContext()
        var err: NSError?
        guard ctx.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &err) else { return }
        ctx.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics,
                           localizedReason: "打开保险箱") { success, _ in
            DispatchQueue.main.async { if success { self.isUnlocked = true } }
        }
    }

    func lockNow() { isUnlocked = false }

    private func hash(_ pin: String) -> String {
        let salt = "baobao-vault-v1"
        let digest = SHA256.hash(data: Data((salt + pin).utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}
