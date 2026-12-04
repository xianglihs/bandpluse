import SwiftUI

/// 手打十六进制：固件万一不认默认矩阵，这里能一条条试
struct ConsoleView: View {
    @EnvironmentObject private var band: BandController

    @State private var hexInput = "13 00"
    @State private var selectedChannel = ""

    private let quickPayloads: [(String, String)] = [
        ("13 00", "短震"),
        ("13 01", "长震"),
        ("1B 01 01 02 01 00", "haptic"),
        ("08 01 00", "通知"),
        ("13 02 01 00", "带时长"),
        ("04 01 00", "来电类")
    ]

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("指令调试台")
                        .font(.system(size: 26, weight: .heavy, design: .rounded))
                    Text("默认矩阵试不出来时，在这里直接往任意可写通道发字节，收发全记录。")
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.5))
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Card {
                    VStack(alignment: .leading, spacing: 10) {
                        SectionTitle(text: "通道")
                        if band.writableChannelNames.isEmpty {
                            Text("连上手环后这里会列出所有可写特征值。")
                                .font(.system(size: 12))
                                .foregroundStyle(.white.opacity(0.4))
                        } else {
                            Picker("通道", selection: $selectedChannel) {
                                ForEach(band.writableChannelNames, id: \.self) { name in
                                    Text(String(name.prefix(12)) + "…").tag(name)
                                }
                            }
                            .pickerStyle(.menu)
                            .onAppear {
                                if selectedChannel.isEmpty, let first = band.writableChannelNames.first {
                                    selectedChannel = first
                                }
                            }
                        }
                    }
                }

                Card {
                    VStack(alignment: .leading, spacing: 10) {
                        SectionTitle(text: "十六进制")
                        TextField("比如 13 00", text: $hexInput)
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                            .font(.system(size: 15, design: .monospaced))
                            .padding(12)
                            .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.06)))

                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 8)], spacing: 8) {
                            ForEach(quickPayloads.indices, id: \.self) { index in
                            let item = quickPayloads[index]
                                Button {
                                    hexInput = item.0
                                } label: {
                                    VStack(spacing: 2) {
                                        Text(item.1).font(.system(size: 11, weight: .semibold))
                                        Text(item.0).font(.system(size: 9, design: .monospaced)).opacity(0.5)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .background(RoundedRectangle(cornerRadius: 9).fill(Color.white.opacity(0.06)))
                                }
                                .buttonStyle(.plain)
                                .foregroundStyle(.white.opacity(0.8))
                            }
                        }

                        BigButton(title: "发送", subtitle: "写进当前选中的通道",
                                  color: Color(red: 0.36, green: 0.86, blue: 0.72),
                                  enabled: !selectedChannel.isEmpty) {
                            _ = band.sendManual(hex: hexInput, channelName: selectedChannel)
                        }
                    }
                }

                Card {
                    VStack(alignment: .leading, spacing: 8) {
                        SectionTitle(text: "收发记录")
                        LogConsole(logs: band.logs)
                    }
                }
            }
            .padding(16)
        }
        .background(Color(red: 0.05, green: 0.06, blue: 0.08).ignoresSafeArea())
    }
}
