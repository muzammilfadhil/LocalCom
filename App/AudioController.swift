import AVFoundation
import Combine
import Foundation

enum LinkMode: String, CaseIterable, Identifiable {
    case split = "Split L/R"
    case monitor = "Shared monitor"
    var id: String { rawValue }
}
struct RouteInfo {
    var input = "Belum diperiksa"
    var output = "Belum diperiksa"
    var inputs = 0
    var outputs = 0
    var sampleRate = 0.0
    var ioMs = 0.0
    var headphones = false
    var splitPossible: Bool { headphones && inputs == 2 && outputs == 2 }
}
private final class AudioBufferOwner {
    let ptr: OpaquePointer
    init?(sampleRate: Double) {
        guard let ptr = mud_create(UInt32(sampleRate * 0.045)) else { return nil }
        self.ptr = ptr
    }
    deinit { mud_destroy(ptr) }
}
private enum LinkError: LocalizedError {
    case noHeadphones, noMic, noSplit, format, memory, routeChanged
    var errorDescription: String? {
        switch self {
        case .noHeadphones: return "Sambungkan headset Bluetooth atau kabel. Speaker iPhone tidak digunakan."
        case .noMic: return "Tidak ada mikrofon aktif."
        case .noSplit: return "Perangkat tidak menyediakan dua kanal input dan dua kanal output. Split L/R tidak bisa dijalankan."
        case .format: return "Format audio perangkat belum didukung."
        case .memory: return "Buffer audio tidak dapat dibuat."
        case .routeChanged: return "Rute audio berubah saat menyiapkan sesi. Coba kembali."
        }
    }
}

final class AudioController: ObservableObject {
    @Published private(set) var route = RouteInfo()
    @Published private(set) var running = false
    @Published private(set) var busy = false
    @Published private(set) var message = "Sambungkan TWS, lalu periksa kemampuan perangkat."
    @Published private(set) var peakL: Float = 0
    @Published private(set) var peakR: Float = 0
    @Published private(set) var dropped: UInt32 = 0
    @Published var mode: LinkMode = .split { didSet { persist() } }
    @Published var micL = 0.0 { didSet { applySettings() } }
    @Published var micR = 0.0 { didSet { applySettings() } }
    @Published var outL = -12.0 { didSet { applySettings() } }
    @Published var outR = -12.0 { didSet { applySettings() } }
    @Published var muteL = false { didSet { applySettings() } }
    @Published var muteR = false { didSet { applySettings() } }

    private let session = AVAudioSession.sharedInstance()
    private var engine: AVAudioEngine?
    private var source: AVAudioSourceNode?
    private var owner: AudioBufferOwner?
    private var hasTap = false
    private var observers: [NSObjectProtocol] = []
    private var timer: Timer?
    private var activeSignature = ""
    private var activeMode: LinkMode?
    private var isLoading = true
    private let defaults = UserDefaults.standard

    init() {
        if let saved = defaults.string(forKey: "mode"), let value = LinkMode(rawValue: saved) { mode = value }
        micL = defaults.object(forKey: "micL") as? Double ?? 0
        micR = defaults.object(forKey: "micR") as? Double ?? 0
        outL = defaults.object(forKey: "outL") as? Double ?? -12
        outR = defaults.object(forKey: "outR") as? Double ?? -12
        isLoading = false
        let nc = NotificationCenter.default
        observers.append(nc.addObserver(forName: AVAudioSession.routeChangeNotification, object: session, queue: .main) { [weak self] note in
            self?.routeChanged(note)
        })
        observers.append(nc.addObserver(forName: AVAudioSession.interruptionNotification, object: session, queue: .main) { [weak self] note in
            guard let type = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  type == AVAudioSession.InterruptionType.began.rawValue else { return }
            self?.stop(reason: "Audio diinterupsi sistem. Mulai lagi setelah selesai.")
        })
        observers.append(nc.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: session, queue: .main) { [weak self] _ in
            self?.stop(reason: "Layanan audio iOS direset. Silakan mulai kembali.")
        })
        observers.append(nc.addObserver(forName: .AVAudioEngineConfigurationChange, object: nil, queue: .main) { [weak self] note in
            guard let self = self, let engine = self.engine, let changed = note.object as? AVAudioEngine, changed === engine, self.running else { return }
            self.stop(reason: "Konfigurasi audio berubah. Periksa sambungan dan mulai kembali.")
        })
    }
    deinit {
        timer?.invalidate()
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        engine?.stop()
        if hasTap { engine?.inputNode.removeTap(onBus: 0) }
    }

    private func persist() {
        guard !isLoading else { return }
        defaults.set(mode.rawValue, forKey: "mode")
        defaults.set(micL, forKey: "micL"); defaults.set(micR, forKey: "micR")
        defaults.set(outL, forKey: "outL"); defaults.set(outR, forKey: "outR")
    }
    private func applySettings() {
        persist()
        guard let owner = owner else { return }
        mud_configure(owner.ptr, Float(micL), Float(micR), Float(outL), Float(outR), muteL, muteR, activeMode == .split)
    }
    func reset() {
        micL = 0; micR = 0; outL = -12; outR = -12
        muteL = false; muteR = false
    }
    private func signature() -> String {
        let r = session.currentRoute
        return (r.inputs + r.outputs).map { "\($0.uid):\($0.portType.rawValue):\($0.channels?.count ?? 0)" }.joined(separator: "|")
            + ":\(session.inputNumberOfChannels):\(session.outputNumberOfChannels):\(session.sampleRate)"
    }
    private func refresh() {
        let r = session.currentRoute
        let safe = !r.outputs.isEmpty && r.outputs.allSatisfy {
            [.bluetoothHFP, .bluetoothA2DP, .bluetoothLE, .headphones, .usbAudio, .lineOut].contains($0.portType)
        }
        route = RouteInfo(input: r.inputs.map(\.portName).joined(separator: ", "),
                          output: r.outputs.map(\.portName).joined(separator: ", "),
                          inputs: session.inputNumberOfChannels,
                          outputs: session.outputNumberOfChannels,
                          sampleRate: session.sampleRate, ioMs: session.ioBufferDuration*1000,
                          headphones: safe)
    }
    private func configureSession() throws {
        try session.setCategory(.playAndRecord, mode: .default, options: [.allowBluetooth])
        try session.setPreferredIOBufferDuration(0.01)
        try session.setActive(true)
        if let headset = session.availableInputs?.first(where: { $0.portType == .bluetoothHFP || $0.portType == .headsetMic }) {
            try session.setPreferredInput(headset)
        }
        // Request stereo only where the route reports native support; iOS may refuse.
        if session.maximumInputNumberOfChannels >= 2 { try? session.setPreferredInputNumberOfChannels(2) }
        if session.maximumOutputNumberOfChannels >= 2 { try? session.setPreferredOutputNumberOfChannels(2) }
        refresh()
    }
    private func withPermission(_ action: @escaping (AudioController) -> Void) {
        guard !busy, !running else { return }
        busy = true
        session.requestRecordPermission { [weak self] allowed in
            DispatchQueue.main.async {
                guard let self = self else { return }
                guard allowed else {
                    self.busy = false
                    self.message = "Izin mikrofon ditolak. Aktifkan di Settings > LocalCom."
                    return
                }
                action(self)
            }
        }
    }
    func probe() {
        withPermission { controller in
            defer { controller.busy = false; try? controller.session.setActive(false, options: .notifyOthersOnDeactivation) }
            do {
                try controller.configureSession()
                controller.message = controller.route.splitPossible
                    ? "Dua kanal tersedia. Uji identitas kedua mikrofon sebelum digunakan."
                    : "Split tidak tersedia pada rute ini. Shared monitor hanya mengulang satu mikrofon."
            } catch { controller.message = error.localizedDescription }
        }
    }
    func start() {
        withPermission { controller in
            defer { controller.busy = false }
            do { try controller.startAudio() }
            catch { controller.stop(reason: error.localizedDescription) }
        }
    }
    private func startAudio() throws {
        try configureSession()
        guard route.headphones else { throw LinkError.noHeadphones }
        guard route.inputs > 0 else { throw LinkError.noMic }
        let split = mode == .split
        if split && !route.splitPossible { throw LinkError.noSplit }
        let initialRoute = signature()
        let e = AVAudioEngine()
        engine = e
        let input = e.inputNode
        let format = input.outputFormat(forBus: 0)
        let outFormat = e.outputNode.inputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0,
              format.commonFormat == .pcmFormatFloat32, !format.isInterleaved,
              outFormat.channelCount > 0 else { throw LinkError.format }
        if split && (format.channelCount != 2 || outFormat.channelCount != 2) { throw LinkError.noSplit }
        let channelCount: AVAudioChannelCount = split ? 2 : 1
        guard let renderFormat = AVAudioFormat(standardFormatWithSampleRate: format.sampleRate, channels: channelCount) else { throw LinkError.format }
        guard let buffer = AudioBufferOwner(sampleRate: format.sampleRate) else { throw LinkError.memory }
        owner = buffer
        activeMode = mode
        applySettings()
        let node = AVAudioSourceNode(format: renderFormat) { _, _, frameCount, audioBufferList in
            let buffers = UnsafeMutableAudioBufferListPointer(audioBufferList)
            guard buffers.count >= 1, let data = buffers[0].mData else { return -50 }
            let l = data.assumingMemoryBound(to: Float.self)
            let r = buffers.count > 1 ? buffers[1].mData?.assumingMemoryBound(to: Float.self) : nil
            mud_render(buffer.ptr, l, r, frameCount)
            return 0
        }
        source = node
        e.attach(node)
        e.connect(node, to: e.mainMixerNode, format: renderFormat)
        input.installTap(onBus: 0, bufferSize: 256, format: format) { audio, _ in
            guard let channels = audio.floatChannelData else { return }
            let right: UnsafePointer<Float>? = audio.format.channelCount >= 2 ? UnsafePointer(channels[1]) : nil
            mud_push(buffer.ptr, UnsafePointer(channels[0]), right, audio.frameLength)
        }
        hasTap = true
        e.prepare()
        try e.start()
        refresh()
        guard route.headphones, signature() == initialRoute else { throw LinkError.routeChanged }
        activeSignature = signature()
        running = true
        message = split ? "Split L/R aktif. Pastikan kanal fisik sesuai melalui uji mikrofon." : "Shared monitor aktif. Ini bukan intercom dua arah."
        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            guard let self = self, let owner = self.owner else { return }
            self.peakL = mud_peak(owner.ptr, 0); self.peakR = mud_peak(owner.ptr, 1)
            self.dropped = mud_dropped(owner.ptr)
        }
    }
    func stop(reason: String = "Sesi berhenti. Mikrofon tidak aktif.") {
        running = false
        timer?.invalidate(); timer = nil
        engine?.stop()
        if hasTap { engine?.inputNode.removeTap(onBus: 0); hasTap = false }
        if let source = source { engine?.detach(source) }
        engine = nil; source = nil; owner = nil; activeMode = nil
        activeSignature = ""
        peakL = 0; peakR = 0; dropped = 0
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
        message = reason
    }
    private func routeChanged(_ note: Notification) {
        guard running else { return }
        if signature() != activeSignature {
            stop(reason: "Rute audio berubah. Sesi dihentikan untuk mencegah suara keluar dari speaker.")
        }
    }
}
