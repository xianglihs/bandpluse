import SwiftUI
import UIKit

struct ConnectView: View {
    @EnvironmentObject private var band: BandController

    @State private var keyText = AuthKeyStore.shared.storedKeyText
    @State private var showKey = false
    @State private var copied = false

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                header
                deviceCard
                identityCard
                diagnosticCard
                probeCard
                Card {
                    VStack(alignment: .leading, spacing: 8) {
                        SectionTitle(text: "蓝牙日志")
                        LogConsole(logs: band.logs)
                    }
                }
            }
            .padding(16)
        }
        .background(Color(red: 0.05, green: 0.06, blue: 0.08).ignoresSafeArea())
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("连接手环")
                .font(.system(size: 26, weight: .heavy, design: .rounded))
            HStack(spacing: 14) {
                statusPill(title: band.state.text, ok: band.state == .ready)
                statusPill(title: band.authState.text, ok: band.authState == .authenticated)
                if let name = band.connectedName {
                    Text(name)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.45))
                }
            }
        }
    }

    private func statusPill(title: String, ok: Bool) -> some View {
        HStack(spacing: 6) {
            StatusDot(ok: ok)
            Text(title).font(.system(size: 11, weight: .semibold))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Capsule().fill(Color.white.opacity(0.06)))
        .foregroundStyle(.white.opacity(0.7))
    }

    private var deviceCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    SectionTitle(text: "设备")
                    Spacer()
                    Button(band.state == .scanning ? "停止扫描" : "扫描") {
                        if band.state == .scanning {
                            band.stopScan()
                        } else {
                            band.startScan()
                        }
                    }
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Color(red: 0.36, green: 0.86, blue: 0.72))
                }

                if band.devices.isEmpty {
                    Text("还没搜到。手环先在手机系统蓝牙里配对好，再关掉小米运动健康的连接，回到这里扫。")
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.4))
                } else {
                    ForEach(band.devices) { device in
                        Button {
                            band.connect(device)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(device.name).font(.system(size: 14, weight: .semibold))
                                    Text(String(device.id.uuidString.prefix(8)) + "…")
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundStyle(.white.opacity(0.35))
                                }
                                Spacer()
                                Text("\(device.rssi) dBm")
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(.white.opacity(0.4))
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(.white.opacity(0.3))
                            }
                            .padding(.vertical, 8)
                        }
                        .buttonStyle(.plain)
                        Divider().overlay(Color.white.opacity(0.06))
                    }
                }

                if band.connectedName != nil {
                    Button("断开连接") { band.disconnect() }
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color(red: 1.0, green: 0.5, blue: 0.45))
                }
            }
        }
    }

    private var identityCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(text: "认证密钥")
                Text("手环的私有指令要过一道 AES 认证，密钥是你自己账号的 16 字节。没有它，震动指令会被无视（这也是为什么很多开源 demo 只能连不能震）。")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.45))

                HStack(spacing: 8) {
                    Group {
                        if showKey {
                            TextField("32 位十六进制", text: $keyText)
                        } else {
                            SecureField("32 位十六进制", text: $keyText)
                        }
                    }
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .font(.system(size: 13, design: .monospaced))
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.06)))

                    Button {
                        showKey.toggle()
                    } label: {
                        Image(systemName: showKey ? "eye.slash" : "eye")
                            .foregroundStyle(.white.opacity(0.5))
                    }
                }

                HStack(spacing: 10) {
                    BigButton(title: "保存并认证", color: Color(red: 0.36, green: 0.86, blue: 0.72)) {
                        _ = band.saveKey(keyText)
                        band.authenticate()
                    }
                    BigButton(title: "重新认证", color: .white) {
                        band.authenticate()
                    }
                }
            }
        }
    }

    private var probeCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    SectionTitle(text: "震动指令试探")
                    Spacer()
                    if let working = band.workingCandidate {
                        Text("已锁定")
                            .font(.system(size: 10, weight: .bold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Color(red: 0.36, green: 0.86, blue: 0.72).opacity(0.2)))
                            .foregroundStyle(Color(red: 0.36, green: 0.86, blue: 0.72))
                    }
                }

                if let working = band.workingCandidate {
                    Text("\(working.channel.rawValue)\n\(working.payload.hexText)")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.6))
                } else {
                    Text("每台固件认的通道不一样，所以这里不猜——发一组，你看手环震没震，震了就锁死那一组。")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.45))
                }

                if !band.probePositionText.isEmpty {
                    Text(band.probePositionText)
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Color(red: 0.55, green: 0.85, blue: 1.0))
                }

                if let last = band.lastProbeCandidate {
                    Text("刚发：\(last.title) · \(last.detail)")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.4))
                }

                BigButton(title: "开始试探矩阵", subtitle: "\(CommandCatalog.candidates.count) 组", color: Color(red: 0.55, green: 0.72, blue: 1.0)) {
                    band.startProbe()
                }

                HStack(spacing: 10) {
                    BigButton(title: "震了 ✓", color: Color(red: 0.36, green: 0.86, blue: 0.72)) {
                        band.confirmProbe(didVibrate: true)
                    }
                    BigButton(title: "没反应", color: Color(red: 1.0, green: 0.62, blue: 0.4)) {
                        band.confirmProbe(didVibrate: false)
                    }
                }
                Button("跳过这个通道剩下的组合") { band.skipCurrentChannel() }
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.45))
            }
        }
    }

    private var diagnosticCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(text: "设备体检")
                Text("服务 \(band.serviceCount) 个 · 特征值 \(band.characteristicCount) 个 · 候选认证通道 \(band.authCandidateCount) 条")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.55))

                if !band.authChannelName.isEmpty {
                    Text("认证通道：\(band.authChannelName)")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Color(red: 0.36, green: 0.86, blue: 0.72))
                }

                Text("这台手环到底给了哪些通道，全靠下面日志。连上之后点「复制全部日志」，把内容发我，我按真实结构改。")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.45))

                HStack(spacing: 10) {
                    BigButton(title: copied ? "已复制 ✓" : "复制全部日志",
                              color: Color(red: 0.55, green: 0.72, blue: 1.0)) {
                        UIPasteboard.general.string = band.buildReport()
                        copied = true
                        band.log("日志已复制，粘贴发出去就行")
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { copied = false }
                    }
                    BigButton(title: "重读服务", color: .white) {
                        band.refreshServices()
                    }
                }
            }
        }
    }
}
