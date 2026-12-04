import SwiftUI

/// 点格子做曲：横着是时间，竖着是四条轨道（越上面震得越狠）
struct SequenceEditorView: View {
    @EnvironmentObject private var band: BandController
    @EnvironmentObject private var library: LibraryStore

    @State private var score = GridScore(bpm: 100, steps: 16, lanes: 4)
    @State private var name = "未命名谱面"
    @State private var saved = false

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                header
                grid
                controls
                playBar
            }
            .padding(16)
        }
        .background(Color(red: 0.05, green: 0.06, blue: 0.08).ignoresSafeArea())
        .onDisappear { band.stopPlayback() }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("谱面")
                .font(.system(size: 26, weight: .heavy, design: .rounded))
            Text("点亮格子 = 那个时刻震一下；轨道越靠上越重")
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.5))
            TextField("谱面名字", text: $name)
                .textFieldStyle(.plain)
                .font(.system(size: 14, weight: .semibold))
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.06)))
        }
    }

    private var grid: some View {
        VStack(spacing: 6) {
            ForEach(0..<score.lanes, id: \.self) { lane in
                HStack(spacing: 4) {
                    Text("\(score.lanes - lane)")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.25))
                        .frame(width: 12)
                    ForEach(0..<score.steps, id: \.self) { step in
                        let on = score.rows[lane][step]
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(on
                                  ? Color(red: 0.36, green: 0.86, blue: 0.72).opacity(0.85)
                                  : Color.white.opacity(step % 4 == 0 ? 0.13 : 0.06))
                            .frame(height: 30)
                            .overlay(
                                RoundedRectangle(cornerRadius: 5)
                                    .stroke(Color.white.opacity(step % 4 == 0 ? 0.14 : 0.04), lineWidth: 1)
                            )
                            .onTapGesture {
                                score.rows[lane][step].toggle()
                                saved = false
                                band.tap(strength: on ? 0.3 : score.strength(lane: lane))
                            }
                    }
                }
            }
            HStack(spacing: 4) {
                Spacer().frame(width: 12)
                ForEach(0..<score.steps, id: \.self) { step in
                    Text(step % 4 == 0 ? "\(step / 4 + 1)" : "·")
                        .font(.system(size: 8, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.25))
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color.white.opacity(0.04)))
    }

    private var controls: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    SectionTitle(text: "BPM")
                    Spacer()
                    Text("\(Int(score.bpm))")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .monospacedDigit()
                }
                Slider(value: $score.bpm, in: 40...240, step: 1)
                HStack(spacing: 10) {
                    Stepper("格数 \(score.steps)", value: $score.steps, in: 8...32, step: 4)
                        .font(.system(size: 12))
                        .onChange(of: score.steps) { _, newValue in
                            score = GridScore(bpm: score.bpm, steps: newValue, lanes: score.lanes)
                        }
                    Spacer()
                    Button("清空") {
                        score.rows = Array(repeating: Array(repeating: false, count: score.steps), count: score.lanes)
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.6))
                }
            }
        }
    }

    private var playBar: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                BigButton(title: band.isPlaying ? "停止" : "按谱震动",
                          subtitle: "\(score.toSequence(name: name).pulseCount) 下 · \(String(format: "%.1f s", score.toSequence(name: name).duration / 1000))",
                          color: band.isPlaying ? Color(red: 1.0, green: 0.45, blue: 0.4) : Color(red: 0.36, green: 0.86, blue: 0.72),
                          enabled: true) {
                    if band.isPlaying {
                        band.stopPlayback()
                    } else {
                        band.play(score.toSequence(name: name))
                    }
                }
                BigButton(title: saved ? "已存" : "存曲库", color: .white, enabled: !saved) {
                    library.add(score.toSequence(name: name))
                    saved = true
                }
            }
            if band.workingCandidate == nil {
                Text("提示：先去「连接」页锁定一组能震的指令，否则播放只有日志。")
                    .font(.system(size: 11))
                    .foregroundStyle(.orange.opacity(0.85))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}
