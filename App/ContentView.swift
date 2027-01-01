import SwiftUI
import MediaPlayer

private let mint = Color(red: 0.54, green: 0.95, blue: 0.70)
private let panel = Color(red: 0.10, green: 0.13, blue: 0.15)
private let ink = Color(red: 0.045, green: 0.065, blue: 0.08)

struct ContentView: View {
    @ObservedObject var audio: AudioController
    @State private var showInfo = false
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Image(systemName: "waveform.path")
                        .font(.system(size: 25, weight: .semibold)).foregroundStyle(mint)
                        .frame(width: 48, height: 48).background(panel, in: RoundedRectangle(cornerRadius: 15))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("LocalCom").font(.system(size: 27, weight: .bold, design: .rounded))
                        Text("Built by Mudil").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button { showInfo = true } label: {
                        Image(systemName: "info.circle").font(.title2).foregroundStyle(.secondary)
                    }.accessibilityLabel("Tentang LocalCom")
                }
                statusCard
                routeCard
                VStack(alignment: .leading, spacing: 12) {
                    Text("MODE AUDIO").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Picker("Mode audio", selection: $audio.mode) {
                        ForEach(LinkMode.allCases) { Text($0.rawValue).tag($0) }
                    }.pickerStyle(.segmented).disabled(audio.running || audio.busy)
                    Text(audio.mode == .split
                         ? "Mic kiri → earbud kanan · Mic kanan → earbud kiri"
                         : "Satu mikrofon → keluaran bersama. Bukan intercom dua arah.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                if audio.mode == .split {
                    gainCard(title: "Kiri", detail: "Pengendara / penumpang A", symbol: "l.circle.fill",
                             mic: $audio.micL, output: $audio.outL, mute: $audio.muteL, peak: audio.peakL)
                    gainCard(title: "Kanan", detail: "Pengendara / penumpang B", symbol: "r.circle.fill",
                             mic: $audio.micR, output: $audio.outR, mute: $audio.muteR, peak: audio.peakR)
                } else {
                    gainCard(title: "Shared monitor", detail: "Satu jalur audio", symbol: "waveform",
                             mic: $audio.micL, output: $audio.outL, mute: $audio.muteL, peak: audio.peakL)
                }
                Button("Reset gain") { audio.reset() }
                    .font(.subheadline.weight(.semibold)).foregroundStyle(mint)
                Text("Atur volume saat berhenti. Mulai dari volume rendah; hentikan sesi jika ada feedback atau suara terlalu keras.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding(20)
        }
        .background(ink.ignoresSafeArea())
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 8) {
                Button {
                    if audio.running { audio.stop() } else { audio.start() }
                } label: {
                    HStack(spacing: 10) {
                        if audio.busy { ProgressView().tint(.black) }
                        else { Image(systemName: audio.running ? "stop.fill" : "waveform") }
                        Text(audio.running ? "Akhiri sesi" : "Mulai sesi").fontWeight(.bold)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 17)
                    .foregroundStyle(audio.running ? .white : .black)
                    .background(audio.running ? Color.red.opacity(0.72) : mint, in: RoundedRectangle(cornerRadius: 19))
                }
                .disabled(audio.busy)
                Text("Audio lokal • Background audio saat sesi aktif")
                    .font(.caption2).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 20).padding(.vertical, 10)
            .background(.ultraThinMaterial)
        }
        .sheet(isPresented: $showInfo) {
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        Text("LocalCom").font(.largeTitle.bold())
                        Text("Built by Mudil · v0.1.0")
                            .foregroundStyle(.secondary)
                        Text("Split L/R").font(.headline)
                        Text("Memerlukan dua kanal mikrofon dan dua kanal output yang benar-benar terpisah. Jumlah kanal adalah indikasi, bukan bukti bahwa mic kiri dan kanan terpisah secara fisik.")
                        Text("Shared monitor").font(.headline)
                        Text("Mengulang mikrofon yang aktif ke kedua earbud jika rute mendukungnya. Pengguna mikrofon juga dapat mendengar suaranya sendiri. Hentikan jika timbul feedback.")
                        Text("Layar terkunci").font(.headline)
                        Text("Sesi audio aktif memakai background audio. Panggilan masuk, perubahan rute, pemutusan Bluetooth, atau force quit dapat menghentikannya.")
                        Text("Privasi").font(.headline)
                        Text("Audio diproses secara lokal, tidak disimpan, tidak diunggah. Tidak ada akun atau server.")
                    }.padding(24)
                }
                .navigationTitle("Tentang")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Tutup") { showInfo = false } } }
            }
        }
    }
    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack {
                Circle().fill(audio.running ? mint : .gray).frame(width: 9, height: 9)
                Text(audio.running ? "SESI AKTIF" : "SIAGA")
                    .font(.caption.weight(.bold)).foregroundStyle(audio.running ? mint : .secondary)
                Spacer()
                Image(systemName: audio.running ? "waveform.circle.fill" : "waveform.circle")
                    .foregroundStyle(mint).font(.title2)
            }
            Text(audio.running ? "Audio terhubung" : "Hubungkan headset")
                .font(.title2.bold())
            Text(audio.message).font(.subheadline).foregroundStyle(.secondary)
            if audio.running {
                HStack {
                    Label("Background audio", systemImage: "lock.shield")
                    Spacer()
                    Text("\(audio.dropped) frame dropped")
                }.font(.caption).foregroundStyle(.secondary)
            }
        }.padding(18).frame(maxWidth: .infinity, alignment: .leading)
            .background(panel, in: RoundedRectangle(cornerRadius: 20))
    }
    private var routeCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Perangkat audio").font(.headline)
                Spacer()
                RouteButton().frame(width: 36, height: 32)
                Button("Periksa") { audio.probe() }.font(.subheadline.weight(.semibold))
                    .foregroundStyle(mint).disabled(audio.running || audio.busy)
            }
            routeRow("Input", value: audio.route.input.isEmpty ? "Tidak tersedia" : audio.route.input, icon: "mic")
            routeRow("Output", value: audio.route.output.isEmpty ? "Tidak tersedia" : audio.route.output, icon: "headphones")
            Divider()
            HStack {
                metric("IN", "\(audio.route.inputs) ch")
                metric("OUT", "\(audio.route.outputs) ch")
                metric("I/O", audio.route.ioMs > 0 ? String(format: "%.1f ms", audio.route.ioMs) : "—")
            }
            Text(audio.route.splitPossible ? "2 × 2 kanal terdeteksi; verifikasi mikrofon L/R." : "Split memerlukan 2 input dan 2 output.")
                .font(.caption).foregroundStyle(audio.route.splitPossible ? mint : .secondary)
            Text("Data dari pemeriksaan terakhir; I/O bukan latensi Bluetooth total.")
                .font(.caption2).foregroundStyle(.secondary)
        }
        .padding(16).background(panel, in: RoundedRectangle(cornerRadius: 20))
    }
    private func routeRow(_ title: String, value: String, icon: String) -> some View {
        HStack {
            Image(systemName: icon).foregroundStyle(.secondary).frame(width: 24)
            Text(title).font(.subheadline).foregroundStyle(.secondary)
            Spacer()
            Text(value).font(.subheadline.weight(.medium)).multilineTextAlignment(.trailing)
        }
    }
    private func metric(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            Text(value).font(.system(.title3, design: .monospaced).weight(.semibold))
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    private func gainCard(title: String, detail: String, symbol: String, mic: Binding<Double>, output: Binding<Double>, mute: Binding<Bool>, peak: Float) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Image(systemName: symbol).font(.title2).foregroundStyle(mint)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.headline)
                    Text(detail).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button { mute.wrappedValue.toggle() } label: {
                    Image(systemName: mute.wrappedValue ? "mic.slash.fill" : "mic.fill")
                        .foregroundStyle(mute.wrappedValue ? .red : mint)
                        .frame(width: 44, height: 44)
                        .background(.white.opacity(0.06), in: Circle())
                }.accessibilityLabel(mute.wrappedValue ? "Nyalakan mikrofon \(title)" : "Bisukan mikrofon \(title)")
            }
            ProgressView(value: Double(min(1, max(0, peak)))).tint(mint)
                .accessibilityLabel("Level mikrofon \(title)")
            gainRow("Mic gain", value: mic)
            gainRow("Output gain", value: output)
        }.padding(16).background(panel, in: RoundedRectangle(cornerRadius: 20))
    }
    private func gainRow(_ label: String, value: Binding<Double>) -> some View {
        VStack(spacing: 3) {
            HStack {
                Text(label).font(.subheadline)
                Spacer()
                Text(String(format: "%+.0f dB", value.wrappedValue)).font(.system(.subheadline, design: .monospaced)).foregroundStyle(mint)
            }
            Slider(value: value, in: -24...12, step: 1).tint(mint).accessibilityLabel(label)
        }
    }
}

struct RouteButton: UIViewRepresentable {
    func makeUIView(context: Context) -> MPVolumeView {
        let view = MPVolumeView()
        view.showsVolumeSlider = false
        return view
    }
    func updateUIView(_ uiView: MPVolumeView, context: Context) {}
}
