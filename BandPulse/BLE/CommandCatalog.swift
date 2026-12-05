import Foundation
import CoreBluetooth

/// 手环上我们关心的几个标准 UUID
enum BandUUID {
    static let serviceFEE0 = CBUUID(string: "0000FEE0-0000-1000-8000-00805F9B34FB")
    static let serviceFEE1 = CBUUID(string: "0000FEE1-0000-1000-8000-00805F9B34FB")
    static let serviceFE95 = CBUUID(string: "0000FE95-0000-1000-8000-00805F9B34FB")
    static let serviceIAS = CBUUID(string: "00001802-0000-1000-8000-00805F9B34FB")

    /// 经典认证特征值（老固件）
    static let auth = CBUUID(string: "00000009-0000-3512-2118-0009AF100700")
    /// 常见的几个可写通道
    static let chunkedWrite = CBUUID(string: "00000016-0000-3512-2118-0009AF100700")
    static let alert05 = CBUUID(string: "00000005-0000-3512-2118-0009AF100700")
    static let alert02 = CBUUID(string: "00000002-0000-3512-2118-0009AF100700")
    /// 标准 Immediate Alert 服务的告警等级特征值（不需要认证）
    static let alertLevel = CBUUID(string: "00002A06-0000-1000-8000-00805F9B34FB")

    /// 5 秒一次的心跳，避免连接被手环自动断开
    static let keepAlive = Data([0x13, 0x01, 0x00])
}

/// 一个候选震动指令 = 往哪个通道写哪串字节
struct VibrationCandidate: Identifiable, Hashable {
    let id: String
    let channel: Channel
    let payload: Data
    let title: String
    let detail: String

    enum Channel: String, CaseIterable, Codable {
        case ias = "标准告警 1802"
        case alert02 = "00000002 通道"
        case alert05 = "00000005 通道"
        case chunked16 = "00000016 通道"
        case fee0Write = "FEE0 第一个可写通道"
        case fee1Write = "FEE1 第一个可写通道"

        var uuid: CBUUID? {
            switch self {
            case .ias: return BandUUID.alertLevel
            case .alert02: return BandUUID.alert02
            case .alert05: return BandUUID.alert05
            case .chunked16: return BandUUID.chunkedWrite
            default: return nil
            }
        }
    }
}

enum CommandCatalog {
    /// 试探矩阵：同一串字节会在多个通道上各试一遍，哪一套真震了就记住
    static let candidates: [VibrationCandidate] = {
        var out: [VibrationCandidate] = [
            VibrationCandidate(id: "ias-02",
                               channel: .ias,
                               payload: Data([0x02]),
                               title: "标准告警 强",
                               detail: "1802 标准服务，不用认证，写 0x02"),
            VibrationCandidate(id: "ias-01",
                               channel: .ias,
                               payload: Data([0x01]),
                               title: "标准告警 弱",
                               detail: "1802 标准服务，不用认证，写 0x01")
        ]

        let payloads: [(String, Data, String)] = [
            ("标准告警 短", Data([0x13, 0x00]), "老固件最常见的短震"),
            ("标准告警 长", Data([0x13, 0x01]), "1 秒左右的长震"),
            ("告警 + 时长", Data([0x13, 0x02, 0x01, 0x00]), "带参版本，部分固件只认这个"),
            ("告警带强度", Data([0x13, 0x02, 0x02, 0x02, 0x01, 0x00]), "强度 + 次数"),
            ("触觉通道 单次", Data([0x1B, 0x01, 0x01, 0x02, 0x01, 0x00]), "Zepp OS 的 haptic 帧"),
            ("触觉通道 双击", Data([0x1B, 0x01, 0x01, 0x02, 0x02, 0x00]), "连续两下"),
            ("消息通知", Data([0x08, 0x01, 0x00]), "走通知震动"),
            ("来电类震动", Data([0x04, 0x01, 0x00]), "部分机型能震"),
            ("停止震动", Data([0x13, 0x00, 0x00]), "用来掐断上一个还在震的指令")
        ]
        let channels: [VibrationCandidate.Channel] = [
            .alert05, .fee0Write, .alert02, .chunked16, .fee1Write
        ]
        for channel in channels {
            for (title, payload, detail) in payloads {
                out.append(VibrationCandidate(
                    id: "\(channel.rawValue)-\(payload.hexText)",
                    channel: channel,
                    payload: payload,
                    title: title,
                    detail: detail
                ))
            }
        }
        return out
    }()
}
