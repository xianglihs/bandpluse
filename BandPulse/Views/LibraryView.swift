import SwiftUI

struct LibraryView: View {
    @EnvironmentObject private var band: BandController
    @EnvironmentObject private var library: LibraryStore

    @State private var showTransfer = false
    @State private var transferText = ""
    @State private var transferMessage = ""

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(BeatSequence.builtins) { sequence in
                        row(sequence: sequence, custom: false)
                    }
                } header: {
                    Text("内置节奏")
                }

                Section {
                    if library.customs.isEmpty {
                        Text("还没有自己存的谱。去「谱面」点格子，点「存曲库」。")
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.4))
                    } else {
                        ForEach(library.customs) { sequence in
                            row(sequence: sequence, custom: true)
                        }
                        .onDelete { offsets in
                            library.remove(at: offsets)
                        }
                    }
                } header: {
                    Text("我的谱")
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color(red: 0.05, green: 0.06, blue: 0.08))
            .listStyle(.insetGrouped)
            .navigationTitle("曲库")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        transferText = library.exportJSON()
                        transferMessage = ""
                        showTransfer = true
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                    }
                }
            }
            .sheet(isPresented: $showTransfer) {
                transferSheet
            }
        }
        .tint(Color(red: 0.36, green: 0.86, blue: 0.72))
    }

    private func row(sequence: BeatSequence, custom: Bool) -> some View {
        Button {
            band.play(sequence)
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    Circle().fill(Color(red: 0.36, green: 0.86, blue: 0.72).opacity(0.15))
                        .frame(width: 34, height: 34)
                    Image(systemName: band.nowPlayingName == sequence.name ? "stop.fill" : "play.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Color(red: 0.36, green: 0.86, blue: 0.72))
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(sequence.name)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                    Text("\(Int(sequence.bpm)) BPM · \(sequence.pulseCount) 下 · \(String(format: "%.1f s", sequence.duration / 1000))")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.4))
                }
                Spacer()
            }
            .padding(.vertical, 4)
        }
        .buttonStyle(.plain)
    }

    private var transferSheet: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                Text("下面这段 JSON 可以复制走，也可以粘别人的谱进来导入。")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.5))
                TextEditor(text: $transferText)
                    .font(.system(size: 11, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.06)))

                if !transferMessage.isEmpty {
                    Text(transferMessage)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color(red: 0.36, green: 0.86, blue: 0.72))
                }

                BigButton(title: "导入这段 JSON", color: Color(red: 0.55, green: 0.72, blue: 1.0)) {
                    let count = library.importJSON(transferText)
                    transferMessage = count > 0 ? "导入成功，共 \(count) 首" : "这段解析不出来，检查一下格式"
                }
                Spacer()
            }
            .padding(16)
            .background(Color(red: 0.05, green: 0.06, blue: 0.08).ignoresSafeArea())
            .navigationTitle("导入 / 导出")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("关") { showTransfer = false }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
