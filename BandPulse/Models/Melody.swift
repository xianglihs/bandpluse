import Foundation
import Combine

/// 一个"震一下"：从曲子开始算起的第几毫秒震，震多久，多强
struct Pulse: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    /// 距离序列开始的毫秒数
    var at: Double
    /// 持续毫秒
    var length: Double
    /// 0.0 ~ 1.0，强度（能映射到具体指令强度就用，不能就只区分长短）
    var strength: Double
}

/// 一首震动谱
struct BeatSequence: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var name: String
    var bpm: Double
    var pulses: [Pulse]
    var createdAt: Date = Date()

    var duration: Double {
        pulses.reduce(0.0) { max($0, $1.at + $1.length) }
    }

    var pulseCount: Int { pulses.count }

    func normalized() -> BeatSequence {
        var copy = self
        copy.pulses = pulses.sorted { $0.at < $1.at }
        return copy
    }
}

// MARK: - 网格（做曲用）

/// 4 条轨道 × N 个格子的网格谱，直接对应界面上的点格子
struct GridScore: Codable, Hashable {
    var bpm: Double
    var steps: Int
    var lanes: Int
    /// rows[lane][step] == true 表示这一格要震
    var rows: [[Bool]]

    init(bpm: Double = 100, steps: Int = 16, lanes: Int = 4) {
        self.bpm = bpm
        self.steps = steps
        self.lanes = lanes
        self.rows = Array(repeating: Array(repeating: false, count: steps), count: lanes)
    }

    /// 每格的毫秒数：按 16 分音符切
    var stepMillis: Double { 60_000.0 / bpm / 4.0 }

    func strength(lane: Int) -> Double {
        guard lanes > 1 else { return 1.0 }
        return 1.0 - Double(lane) / Double(lanes) * 0.75
    }

    func toSequence(name: String) -> BeatSequence {
        var pulses: [Pulse] = []
        for lane in 0..<lanes {
            guard lane < rows.count else { continue }
            for step in 0..<rows[lane].count where rows[lane][step] {
                // 同一格上的连击只算一次
                if pulses.contains(where: { abs($0.at - Double(step) * stepMillis) < 1 }) { continue }
                pulses.append(Pulse(at: Double(step) * stepMillis,
                                    length: min(180.0, stepMillis * 0.8),
                                    strength: strength(lane: lane)))
            }
        }
        return BeatSequence(name: name, bpm: bpm, pulses: pulses.sorted { $0.at < $1.at })
    }
}

// MARK: - 内置谱

extension BeatSequence {
    static let builtins: [BeatSequence] = [
        BeatSequence(name: "心跳", bpm: 72, pulses: [
            Pulse(at: 0, length: 90, strength: 0.9),
            Pulse(at: 220, length: 60, strength: 0.6)
        ]),
        BeatSequence(name: "四四摇滚", bpm: 120, pulses: [
            Pulse(at: 0, length: 60, strength: 1.0),
            Pulse(at: 500, length: 45, strength: 0.6),
            Pulse(at: 750, length: 45, strength: 0.75),
            Pulse(at: 1000, length: 60, strength: 0.9),
            Pulse(at: 1500, length: 45, strength: 0.6),
            Pulse(at: 1750, length: 45, strength: 0.75)
        ]),
        BeatSequence(name: "三连音", bpm: 90, pulses: [
            Pulse(at: 0, length: 40, strength: 0.8),
            Pulse(at: 222, length: 40, strength: 0.8),
            Pulse(at: 444, length: 40, strength: 0.8),
            Pulse(at: 667, length: 40, strength: 1.0)
        ]),
        BeatSequence(name: "警报", bpm: 140, pulses: (0..<8).map {
            Pulse(at: Double($0) * 160, length: 120, strength: $0 % 2 == 0 ? 1.0 : 0.5)
        }),
        BeatSequence(name: "行军", bpm: 110, pulses: (0..<12).map {
            Pulse(at: Double($0) * 545, length: 70, strength: $0 % 4 == 0 ? 1.0 : 0.55)
        }),
        BeatSequence(name: "SOS", bpm: 60, pulses: [
            // · · · — — — · · ·
            Pulse(at: 0, length: 60, strength: 0.9),
            Pulse(at: 250, length: 60, strength: 0.9),
            Pulse(at: 500, length: 60, strength: 0.9),
            Pulse(at: 1000, length: 200, strength: 1.0),
            Pulse(at: 1400, length: 200, strength: 1.0),
            Pulse(at: 1800, length: 200, strength: 1.0),
            Pulse(at: 2300, length: 60, strength: 0.9),
            Pulse(at: 2550, length: 60, strength: 0.9),
            Pulse(at: 2800, length: 60, strength: 0.9)
        ]),
        BeatSequence(name: "长震一下", bpm: 60, pulses: [
            Pulse(at: 0, length: 2000, strength: 1.0)
        ]),
        BeatSequence(name: "鼓点滚奏", bpm: 160, pulses: (0..<16).map {
            Pulse(at: Double($0) * 94, length: 50, strength: Double(16 - $0) / 16.0 * 0.8 + 0.2)
        })
    ]
}

// MARK: - 曲库（本地保存 + JSON 导入导出）

final class LibraryStore: ObservableObject {
    @Published var customs: [BeatSequence] = []

    private var fileURL: URL {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return dir.appendingPathComponent("BandPulse-Library.json")
    }

    init() { load() }

    func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        customs = (try? JSONDecoder().decode([BeatSequence].self, from: data)) ?? []
    }

    func save() {
        guard let data = try? JSONEncoder().encode(customs) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }

    func add(_ seq: BeatSequence) {
        customs.append(seq.normalized())
        save()
    }

    func remove(at offsets: IndexSet) {
        customs.remove(atOffsets: offsets)
        save()
    }

    func exportJSON() -> String {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? enc.encode(customs),
              let text = String(data: data, encoding: .utf8) else { return "[]" }
        return text
    }

    func importJSON(_ text: String) -> Int {
        guard let data = text.data(using: .utf8),
              let list = try? JSONDecoder().decode([BeatSequence].self, from: data) else { return 0 }
        customs.append(contentsOf: list.map { $0.normalized() })
        save()
        return list.count
    }
}
