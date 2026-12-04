import Foundation
import CoreBluetooth
import Combine

enum LinkState: Equatable {
    case idle
    case bluetoothOff
    case unauthorized
    case scanning
    case disconnected
    case connecting
    case discovering
    case ready

    var text: String {
        switch self {
        case .idle: return "等蓝牙就绪"
        case .bluetoothOff: return "蓝牙没开"
        case .unauthorized: return "没有蓝牙权限"
        case .scanning: return "搜索中…"
        case .disconnected: return "未连接"
        case .connecting: return "连接中…"
        case .discovering: return "读取服务…"
        case .ready: return "已连接"
        }
    }
}

enum AuthStateType: Equatable {
    case unknown
    case noKey
    case handshaking
    case authenticated
    case failed

    var text: String {
        switch self {
        case .unknown: return "未认证"
        case .noKey: return "缺认证密钥"
        case .handshaking: return "认证中…"
        case .authenticated: return "认证通过"
        case .failed: return "认证失败"
        }
    }
}

struct BandDevice: Identifiable, Hashable {
    let id: UUID
    let name: String
    let rssi: Int
}

struct LogLine: Identifiable, Hashable {
    let id = UUID()
    let time: String
    let text: String
    let incoming: Bool
}

final class BandController: NSObject, ObservableObject {
    static let shared = BandController()

    @Published var state: LinkState = .idle
    @Published var devices: [BandDevice] = []
    @Published var logs: [LogLine] = []
    @Published var connectedName: String?
    @Published var authState: AuthStateType = .unknown
    @Published var writableChannelNames: [String] = []
    @Published var workingCandidate: VibrationCandidate? = AuthKeyStore.shared.workingCandidate
    @Published var probePositionText: String = ""
    @Published var lastProbeCandidate: VibrationCandidate?
    @Published var isPlaying = false
    @Published var nowPlayingName: String?

    private var central: CBCentralManager!
    private var peripherals: [UUID: CBPeripheral] = [:]
    private var characteristics: [CBUUID: CBCharacteristic] = [:]
    private var writeCharacteristicByService: [CBUUID: CBCharacteristic] = [:]
    private var connectedPeripheral: CBPeripheral?

    private var probeQueue: [VibrationCandidate] = []
    private var probeCursor = 0
    private var waitingProbe = false

    private let playerQueue = DispatchQueue(label: "bandpulse.player")
    private var playerTimer: DispatchSourceTimer?
    private var playStart = Date.distantPast
    private var playingSequence: BeatSequence?

    private override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: .main)
    }

    // MARK: - 对外动作

    func startScan() {
        guard central.state == .poweredOn else {
            log("蓝牙还没就绪，先确认系统蓝牙开着、并且授权了这台 App")
            return
        }
        devices = []
        state = .scanning
        central.scanForPeripherals(withServices: nil,
                                   options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
        log("开始扫描，手环要处在「已配对但没被手机连着」的状态更容易被搜到")
    }

    func stopScan() {
        central.stopScan()
        if connectedPeripheral == nil { state = .disconnected }
    }

    func connect(_ device: BandDevice) {
        guard let peripheral = peripherals[device.id] else { return }
        central.stopScan()
        state = .connecting
        central.connect(peripheral, options: nil)
        log("正在连 \(device.name)")
    }

    func disconnect() {
        if let peripheral = connectedPeripheral {
            central.cancelPeripheralConnection(peripheral)
        }
    }

    func saveKey(_ text: String) -> Bool {
        let ok = AuthKeyStore.shared.saveKeyText(text)
        log(ok ? "密钥已保存（16 字节）" : "密钥格式不对，得是 16 字节的十六进制")
        if ok, connectedPeripheral != nil { authenticate() }
        return ok
    }

    func authenticate() {
        guard let key = AuthKeyStore.shared.authKey else {
            authState = .noKey
            log("没有认证密钥，私有指令会被手环拒绝")
            return
        }
        guard let auth = characteristics[BandUUID.auth], let peripheral = connectedPeripheral else {
            authState = .failed
            log("这台设备上没有认证通道，可能不是手环，或者固件把服务藏了")
            return
        }
        authState = .handshaking
        let packet = Data([0x01, 0x08]) + key
        write(packet, to: auth, on: peripheral)
        log("发认证请求：\(packet.hexText)")
    }

    // MARK: - 指令试探

    func startProbe() {
        guard connectedPeripheral != nil else {
            log("先连上手环再试探")
            return
        }
        probeQueue = CommandCatalog.candidates
        probeCursor = 0
        waitingProbe = false
        log("开始试指令矩阵，一共 \(probeQueue.count) 组；每发一组，手环震了就点「震了」")
        advanceProbe(auto: false)
    }

    /// 用户确认上一组震没震
    func confirmProbe(didVibrate: Bool) {
        guard waitingProbe else { return }
        waitingProbe = false
        if didVibrate, let hit = lastProbeCandidate {
            workingCandidate = hit
            AuthKeyStore.shared.workingCandidateID = hit.id
            probePositionText = "已锁定：\(hit.channel.rawValue)"
            log("✅ 锁定可用指令：\(hit.channel.rawValue) → \(hit.payload.hexText)")
            probeQueue = []
            probeCursor = 0
            return
        }
        advanceProbe(auto: true)
    }

    func skipCurrentChannel() {
        guard probeCursor < probeQueue.count else { return }
        let channel = probeQueue[probeCursor].channel
        while probeCursor < probeQueue.count && probeQueue[probeCursor].channel == channel {
            probeCursor += 1
        }
        waitingProbe = false
        advanceProbe(auto: false)
    }

    private func advanceProbe(auto: Bool) {
        while probeCursor < probeQueue.count {
            let candidate = probeQueue[probeCursor]
            probeCursor += 1
            guard let target = resolve(candidate.channel), let peripheral = connectedPeripheral else { continue }
            lastProbeCandidate = candidate
            probePositionText = "第 \(probeCursor)/\(probeQueue.count) 组 · \(candidate.channel.rawValue)"
            log("\(auto ? "下一组" : "试探") \(candidate.channel.rawValue) → \(candidate.payload.hexText)")
            write(candidate.payload, to: target, on: peripheral)
            waitingProbe = true
            return
        }
        waitingProbe = false
        if workingCandidate == nil {
            probePositionText = "全部试完，没有一组震"
            log("矩阵试完了，这台固件一条都没认。去「指令」页手打十六进制继续试")
        }
    }

    // MARK: - 播放

    func play(_ sequence: BeatSequence) {
        let base = workingCandidate ?? recommendedCandidate()
        guard let candidate = base else {
            log("还没有可用通道。先去连接页试探出一组能震的指令")
            return
        }
        stopPlayback()
        playingSequence = sequence
        isPlaying = true
        nowPlayingName = sequence.name
        playStart = Date()
        let pulses = sequence.pulses.sorted { $0.at < $1.at }
        var cursor = 0

        let timer = DispatchSource.makeTimerSource(queue: playerQueue)
        timer.schedule(deadline: .now(), repeating: .milliseconds(5), leeway: .milliseconds(1))
        timer.setEventHandler { [weak self] in
            guard let self else { return }
            let elapsed = Date().timeIntervalSince(self.playStart) * 1000
            while cursor < pulses.count && pulses[cursor].at <= elapsed {
                let pulse = pulses[cursor]
                cursor += 1
                DispatchQueue.main.async {
                    self.fire(pulse, base: candidate)
                }
            }
            if cursor >= pulses.count {
                DispatchQueue.main.async { self.finishPlayback() }
            }
        }
        playerTimer = timer
        timer.resume()
        log("开始播放《\(sequence.name)》：\(pulses.count) 下")
    }

    func stopPlayback() {
        playerTimer?.cancel()
        playerTimer = nil
        if isPlaying { log("播放停止") }
        isPlaying = false
        nowPlayingName = nil
        playingSequence = nil
    }

    private func finishPlayback() {
        playerTimer?.cancel()
        playerTimer = nil
        isPlaying = false
        nowPlayingName = nil
        playingSequence = nil
        log("播完了")
    }

    /// 节拍器/跟着敲用：立刻震一下
    func tap(strength: Double) {
        fire(Pulse(at: 0, length: 90, strength: strength), base: workingCandidate ?? recommendedCandidate())
    }

    private func fire(_ pulse: Pulse, base: VibrationCandidate?) {
        guard let base, let peripheral = connectedPeripheral,
              let target = resolve(base.channel) else { return }
        let payload = payloadFor(pulse, base: base)
        write(payload, to: target, on: peripheral)
    }

    /// 不同时长的音符尽量换成对应长度的指令，而不是一直发同一个短震
    private func payloadFor(_ pulse: Pulse, base: VibrationCandidate) -> Data {
        let wanted: String
        if pulse.length >= 1200 { wanted = "告警 + 时长" }
        else if pulse.length >= 400 { wanted = "标准告警 长" }
        else { wanted = "标准告警 短" }
        return CommandCatalog.candidates.first {
            $0.channel == base.channel && $0.title == wanted
        }?.payload ?? base.payload
    }

    private func recommendedCandidate() -> VibrationCandidate? {
        AuthKeyStore.shared.workingCandidate ?? CommandCatalog.candidates.first
    }

    // MARK: - 手打指令

    func availableChannelNames() -> [String] {
        writableChannelNames
    }

    func sendManual(hex: String, channelName: String) -> Bool {
        guard let peripheral = connectedPeripheral else {
            log("没连接，发不出去")
            return false
        }
        guard let data = Hex.data(hex), !data.isEmpty else {
            log("这串十六进制看不懂：\(hex)")
            return false
        }
        guard let uuid = UUID(uuidString: normalizedUUID(channelName)),
              let target = characteristics[CBUUID(string: uuid.uuidString)] else {
            log("找不到这个通道：\(channelName)")
            return false
        }
        write(data, to: target, on: peripheral)
        log("手发 \(channelName.prefix(8)) → \(data.hexText)")
        return true
    }

    private func normalizedUUID(_ name: String) -> String {
        // 界面里显示的是完整 UUID
        name.trimmingCharacters(in: .whitespaces)
    }

    // MARK: - 底层读写

    private func resolve(_ channel: VibrationCandidate.Channel) -> CBCharacteristic? {
        switch channel {
        case .alert02: return characteristics[BandUUID.alert02]
        case .alert05: return characteristics[BandUUID.alert05]
        case .chunked16: return characteristics[BandUUID.chunkedWrite]
        case .fee0Write: return writeCharacteristicByService[BandUUID.serviceFEE0]
        case .fee1Write: return writeCharacteristicByService[BandUUID.serviceFEE1]
        }
    }

    private func write(_ data: Data, to characteristic: CBCharacteristic, on peripheral: CBPeripheral) {
        guard data.count <= 20 else {
            // 超过 20 字节按 BLE 默认 MTU 会失败，分红包
            var offset = 0
            while offset < data.count {
                let end = min(offset + 20, data.count)
                let chunk = data.subdata(in: offset..<end)
                let type: CBCharacteristicWriteType = characteristic.properties.contains(.write) ? .withResponse : .withoutResponse
                peripheral.writeValue(chunk, for: characteristic, type: type)
                offset = end
            }
            return
        }
        let type: CBCharacteristicWriteType = characteristic.properties.contains(.write) ? .withResponse : .withoutResponse
        peripheral.writeValue(data, for: characteristic, type: type)
    }

    func log(_ text: String) {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        let line = LogLine(time: formatter.string(from: Date()), text: text, incoming: false)
        DispatchQueue.main.async {
            self.logs.append(line)
            if self.logs.count > 400 { self.logs.removeFirst(self.logs.count - 400) }
        }
    }

    private func logIncoming(_ text: String) {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        let line = LogLine(time: formatter.string(from: Date()), text: text, incoming: true)
        DispatchQueue.main.async {
            self.logs.append(line)
            if self.logs.count > 400 { self.logs.removeFirst(self.logs.count - 400) }
        }
    }
}

// MARK: - CBCentralManagerDelegate

extension BandController: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            state = .disconnected
            log("蓝牙就绪")
        case .poweredOff:
            state = .bluetoothOff
            log("系统蓝牙关着，先打开")
        case .unauthorized:
            state = .unauthorized
            log("系统里没有给这台 App 蓝牙权限")
        default:
            state = .bluetoothOff
        }
    }

    func centralManager(_ central: CBCentralManager,
                        didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any],
                        rssi RSSI: NSNumber) {
        let name = peripheral.name
            ?? (advertisementData[CBAdvertisementDataLocalNameKey] as? String)
            ?? ""
        let services = (advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID]) ?? []
        let looksLikeBand = name.lowercased().contains("band")
            || name.lowercased().contains("mi ")
            || name.lowercased().contains("xiaomi")
            || name.lowercased().contains("redmi")
            || services.contains(BandUUID.serviceFEE0)
            || services.contains(BandUUID.serviceFEE1)
        guard looksLikeBand || peripheral.state == .connected else { return }

        peripherals[peripheral.identifier] = peripheral
        let device = BandDevice(id: peripheral.identifier,
                                name: name.isEmpty ? "未命名设备" : name,
                                rssi: RSSI.intValue)
        DispatchQueue.main.async {
            if let index = self.devices.firstIndex(where: { $0.id == device.id }) {
                self.devices[index] = device
            } else {
                self.devices.append(device)
            }
            self.devices.sort { $0.rssi > $1.rssi }
        }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        connectedPeripheral = peripheral
        connectedName = peripheral.name ?? "手环"
        state = .discovering
        peripheral.delegate = self
        peripheral.discoverServices(nil)
        log("连上了，开始读服务")
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        state = .disconnected
        log("没连上：\(error?.localizedDescription ?? "未知原因")")
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        connectedPeripheral = nil
        connectedName = nil
        characteristics = [:]
        writeCharacteristicByService = [:]
        writableChannelNames = []
        authState = .unknown
        state = .disconnected
        stopPlayback()
        log("连接断开了\(error == nil ? "" : "：\(error!.localizedDescription)")")
    }
}

// MARK: - CBPeripheralDelegate

extension BandController: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        if let error {
            log("读服务失败：\(error.localizedDescription)")
            return
        }
        guard let services = peripheral.services else { return }
        log("发现 \(services.count) 个服务")
        for service in services {
            peripheral.discoverCharacteristics(nil, for: service)
        }
    }

    func peripheral(_ peripheral: CBPeripheral,
                    didDiscoverCharacteristicsFor service: CBService,
                    error: Error?) {
        guard let found = service.characteristics else { return }
        var names: [String] = writableChannelNames
        for characteristic in found {
            characteristics[characteristic.uuid] = characteristic
            let writable = characteristic.properties.contains(.write)
                || characteristic.properties.contains(.writeWithoutResponse)
            if writable {
                if writeCharacteristicByService[service.uuid] == nil {
                    writeCharacteristicByService[service.uuid] = characteristic
                }
                if !names.contains(characteristic.uuid.uuidString) {
                    names.append(characteristic.uuid.uuidString)
                }
            }
            if characteristic.properties.contains(.notify)
                || characteristic.properties.contains(.indicate) {
                peripheral.setNotifyValue(true, for: characteristic)
            }
        }
        writableChannelNames = names.sorted()

        if service.uuid == BandUUID.serviceFEE0 || service.uuid == BandUUID.serviceFEE1 {
            log("\(service.uuid.uuidString.prefix(8)) 下有 \(found.count) 个特征值")
        }

        if characteristics[BandUUID.auth] != nil, authState != .authenticated, AuthKeyStore.shared.authKey != nil {
            authenticate()
        } else if AuthKeyStore.shared.authKey == nil {
            authState = .noKey
        }
        if connectedPeripheral != nil { state = .ready }
    }

    func peripheral(_ peripheral: CBPeripheral,
                    didUpdateValueFor characteristic: CBCharacteristic,
                    error: Error?) {
        guard let data = characteristic.value, !data.isEmpty else { return }
        logIncoming("\(characteristic.uuid.uuidString.prefix(8)) ← \(data.hexText)")
        if characteristic.uuid == BandUUID.auth {
            handleAuthResponse(data, peripheral: peripheral)
        }
    }
}

// MARK: - 认证握手

extension BandController {
    private func handleAuthResponse(_ data: Data, peripheral: CBPeripheral) {
        guard data.count >= 3, data[0] == 0x10, data[1] == 0x01 else {
            authState = .failed
            log("认证回了看不懂的包：\(data.hexText)")
            return
        }
        if data[2] == 0x01 {
            if data.count >= 19 {
                // 手环给了 16 字节挑战值，加密后回给它
                let challenge = data.subdata(in: 3..<19)
                guard let key = AuthKeyStore.shared.authKey,
                      let encrypted = AESECB.encrypt(challenge, key: key) else {
                    authState = .failed
                    log("加密挑战值失败")
                    return
                }
                var packet = Data([0x03, 0x08])
                packet.append(encrypted)
                guard let auth = characteristics[BandUUID.auth] else { return }
                write(packet, to: auth, on: peripheral)
                log("回认证应答：\(packet.hexText)")
            } else {
                authState = .authenticated
                log("🔓 认证通过，私有指令通道开了")
            }
        } else {
            authState = .failed
            log("认证被拒（\(data.hexText)），密钥多半不对")
        }
    }
}
