import SwiftUI

/// 节拍模式：不间断地按拍子震，用来卡动作/鼓点
struct BeatSyncView: View {
    @EnvironmentObject private var band: BandController

    @State private var bpm: Double = 100
    @State private var isRunning = false
    @State private var beatIndex = 0
    @State private var timer: Timer?
    @State private var tapTimes: [Date] = []
    @State private var tapFlash = false
    @State private var pattern: BeatPattern = .fourFour

    enum BeatPattern: String, CaseIterable, Identifiable {
        case single = "每拍一下"
        case fourFour = "强弱弱弱"
        case threeFour = "强弱弱"
        case triple = "三连音"
        case doubleTime = "双踩"

        var id: String { rawValue }

        var lengths: [Double] {
            switch self {
            case .single: return [1]
            case .fourFour: return [1, 0.6, 0.6, 0.6]
            case .threeFour: return [1, 0.55, 0.55]
            case .triple: return [0.85, 0.85, 0.85]
            case .doubleTime: return [1, 0.5]
            }
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                header
                tapPad
                bpmPanel
                patternPanel
                runPanel
                if band.workingCandidate == nil {
                    Card {
                        HStack(spacing: 10) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(.orange)
                            Text("还没锁定可用震动指令，先去「连接」页连上手环、试探一组。现在点只会写日志。")
                                .font(.system(size: 12))
                                .foregroundStyle(.white.opacity(0.7))
                        }
                    }
                }
            }
            .padding(16)
        }
        .background(Color(red: 0.05, green: 0.06, blue: 0.08).ignoresSafeArea())
        .onDisappear { stop() }
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("节拍震动")
                    .font(.system(size: 26, weight: .heavy, design: .rounded))
                Text("手环跟着拍子震，卡动作、练鼓、走路提速都行")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.5))
            }
            Spacer()
            HStack(spacing: 5) {
                StatusDot(ok: band.workingCandidate != nil)
                Text(band.workingCandidate == nil ? "未校准" : "已校准")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.6))
            }
        }
    }

    private var tapPad: some View {
        Button {
            registerTap()
        } label: {
            VStack(spacing: 10) {
                Image(systemName: "hand.tap.fill")
                    .font(.system(size: 34, weight: .bold))
                Text("跟着敲")
                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                Text("连敲四下，自动测出你的 BPM")
                    .font(.system(size: 11))
                    .opacity(0.7)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 40)
            .background(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(LinearGradient(colors: [
                        Color(red: 0.16, green: 0.42, blue: 0.38),
                        Color(red: 0.08, green: 0.18, blue: 0.20)
                    ], startPoint: .topLeading, endPoint: .bottomTrailing))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(Color(red: 0.36, green: 0.86, blue: 0.72).opacity(tapFlash ? 0.9 : 0.25), lineWidth: 1.5)
            )
            .scaleEffect(tapFlash ? 0.97 : 1.0)
            .foregroundStyle(.white)
        }
        .buttonStyle(.plain)
        .animation(.easeOut(duration: 0.12), value: tapFlash)
    }

    private var bpmPanel: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    Text("\(Int(bpm))")
                        .font(.system(size: 44, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                    Text("BPM")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.45))
                    Spacer()
                    Text(String(format: "%.0f ms/拍", 60000 / bpm))
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.4))
                }
                Slider(value: $bpm, in: 40...240, step: 1) { _ in
                    if isRunning { restart() }
                }
                HStack(spacing: 10) {
                    ForEach([60, 90, 120, 150, 180], id: \.self) { preset in
                        Button("\(preset)") {
                            bpm = Double(preset)
                            if isRunning { restart() }
                        }
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Color.white.opacity(bpm == Double(preset) ? 0.18 : 0.06)))
                        .foregroundStyle(.white.opacity(0.8))
                    }
                }
            }
        }
    }

    private var patternPanel: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(text: "节奏型")
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 8)], spacing: 8) {
                    ForEach(BeatPattern.allCases) { item in
                        Button {
                            pattern = item
                            beatIndex = 0
                            if isRunning { restart() }
                        } label: {
                            Text(item.rawValue)
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(
                                    RoundedRectangle(cornerRadius: 10)
                                        .fill(pattern == item
                                              ? Color(red: 0.36, green: 0.86, blue: 0.72).opacity(0.22)
                                              : Color.white.opacity(0.05))
                                )
                                .foregroundStyle(pattern == item
                                                 ? Color(red: 0.36, green: 0.86, blue: 0.72)
                                                 : Color.white.opacity(0.7))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var runPanel: some View {
        HStack(spacing: 12) {
            BigButton(title: isRunning ? "停下" : "开始震",
                      subtitle: isRunning ? "第 \(beatIndex + 1) 拍" : "按 \(Int(bpm)) BPM",
                      color: isRunning ? Color(red: 1.0, green: 0.45, blue: 0.4) : Color(red: 0.36, green: 0.86, blue: 0.72)) {
                if isRunning { stop() } else { start() }
            }
            BigButton(title: "单震一下", color: .white, enabled: band.workingCandidate != nil) {
                band.tap(strength: 1.0)
            }
        }
    }

    // MARK: - 逻辑

    private func registerTap() {
        let now = Date()
        tapTimes.append(now)
        if tapTimes.count > 6 { tapTimes.removeFirst() }
        tapFlash = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { tapFlash = false }
        band.tap(strength: 1.0)

        if tapTimes.count >= 3 {
            var intervals: [Double] = []
            for i in 1..<tapTimes.count {
                let delta = tapTimes[i].timeIntervalSince(tapTimes[i - 1]) * 1000
                if delta > 200 && delta < 2000 { intervals.append(delta) }
            }
            if let avg = intervals.isEmpty ? nil : intervals.reduce(0, +) / Double(intervals.count) {
                bpm = min(240, max(40, (60000 / avg).rounded()))
            }
        }
    }

    private func start() {
        isRunning = true
        beatIndex = 0
        fireBeat()
        restart()
    }

    private func restart() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 60.0 / bpm, repeats: true) { _ in
            fireBeat()
        }
        RunLoop.main.add(timer!, forMode: .common)
    }

    private func fireBeat() {
        let lengths = pattern.lengths
        let strength = lengths[beatIndex % lengths.count]
        band.tap(strength: strength)
        beatIndex += 1
    }

    private func stop() {
        timer?.invalidate()
        timer = nil
        isRunning = false
        beatIndex = 0
    }
}
