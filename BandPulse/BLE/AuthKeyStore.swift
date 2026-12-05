import Foundation
import CommonCrypto

/// 认证密钥（16 字节）的保存点。
/// 小米手环的认证密钥要从 Mi Fitness / Zepp Life 的账号数据里导出，
/// 这台 App 只负责用它完成 BLE 三握手，不上传、不联网。
final class AuthKeyStore {
    static let shared = AuthKeyStore()
    private let keyDefaults = "BandPulse.authKey.hex"
    private let workingDefaults = "BandPulse.workingCandidate"

    var authKey: Data? {
        get {
            guard let hex = UserDefaults.standard.string(forKey: keyDefaults) else { return nil }
            let data = Hex.data(hex)
            return (data?.count == 16) ? data : nil
        }
        set {
            if let newValue {
                UserDefaults.standard.set(newValue.hexText, forKey: keyDefaults)
            } else {
                UserDefaults.standard.removeObject(forKey: keyDefaults)
            }
        }
    }

    var storedKeyText: String {
        UserDefaults.standard.string(forKey: keyDefaults) ?? ""
    }

    func saveKeyText(_ text: String) -> Bool {
        guard let data = Hex.data(text), data.count == 16 else { return false }
        authKey = data
        return true
    }

    /// 上次认证通过的那条通道，下次连上优先用它
    var authChannelID: String? {
        get { UserDefaults.standard.string(forKey: "BandPulse.authChannel") }
        set {
            if let newValue {
                UserDefaults.standard.set(newValue, forKey: "BandPulse.authChannel")
            } else {
                UserDefaults.standard.removeObject(forKey: "BandPulse.authChannel")
            }
        }
    }

    /// 上次试出来真能震的那条候选
    var workingCandidateID: String? {
        get { UserDefaults.standard.string(forKey: workingDefaults) }
        set { UserDefaults.standard.set(newValue, forKey: workingDefaults) }
    }

    var workingCandidate: VibrationCandidate? {
        guard let id = workingCandidateID else { return nil }
        return CommandCatalog.candidates.first { $0.id == id }
    }
}

enum AESECB {
    /// 手环握手用的是 AES-128-ECB，无填充
    static func encrypt(_ data: Data, key: Data) -> Data? {
        guard key.count == 16, !data.isEmpty else { return nil }
        let outLength = data.count + kCCBlockSizeAES128
        var out = Data(count: outLength)
        var moved = 0
        let status = out.withUnsafeMutableBytes { outBytes -> Int32 in
            guard let outBase = outBytes.bindMemory(to: UInt8.self).baseAddress else { return -1 }
            return data.withUnsafeBytes { inBytes -> Int32 in
                guard let inBase = inBytes.bindMemory(to: UInt8.self).baseAddress else { return -1 }
                return key.withUnsafeBytes { keyBytes -> Int32 in
                    guard let keyBase = keyBytes.bindMemory(to: UInt8.self).baseAddress else { return -1 }
                    return CCCrypt(CCOperation(kCCEncrypt),
                                   CCAlgorithm(kCCAlgorithmAES),
                                   CCOptions(kCCOptionECBMode),
                                   keyBase, key.count,
                                   nil,
                                   inBase, data.count,
                                   outBase, outLength,
                                   &moved)
                }
            }
        }
        guard status == Int32(kCCSuccess) else { return nil }
        out.removeSubrange(moved..<out.count)
        return out
    }
}
