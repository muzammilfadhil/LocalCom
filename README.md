# LocalCom — Built by Mudil
**v0.1.0 · iPhone · iOS 16+ · SwiftUI + AVAudioEngine + C11 DSP**

LocalCom adalah proyek audio lokal untuk mencoba penggunaan satu pasang TWS sebagai intercom antara dua orang. Tidak membutuhkan server, internet, login atau penyimpanan rekaman.

## Penting: batasan perangkat
Satu TWS Bluetooth biasa biasanya muncul sebagai **satu input mikrofon**, meskipun tiap earbud memiliki mikrofon secara fisik. iOS memilih jalur Bluetooth HFP sebagai satu pasangan input/output. LocalCom tidak bisa membuka mikrofon fisik kedua yang disembunyikan firmware/OS.

- **Split L/R:** hanya tersedia pada rute dengan tepat 2 kanal input dan 2 kanal output. Memetakan input kiri ke output kanan, dan input kanan ke output kiri. Jumlah kanal saja **tidak** menjamin dua mikrofon fisik independen. Perlu uji isolasi kanal dan output. Ini merupakan mode eksperimental untuk perangkat yang kompatibel.
- **Shared monitor:** mengulang kanal input aktif ke keluaran bersama. Pengguna mikrofon mendengar suaranya sendiri; **bukan** intercom dua arah. Mode ini dipilih secara manual, tidak menggantikan Split secara diam-diam.
- Perangkat USB audio stereo kompatibel mungkin dapat diuji; data routing aktual tetap ditentukan iOS.
- Dua ponsel dengan masing-masing headset atau intercom khusus adalah pendekatan alternatif untuk TWS biasa. Belum diimplementasikan.

## Fitur
- Diagnostik rute, jumlah kanal input/output, sample rate internal, dan durasi I/O aktual.
- Gain digital mic dan output untuk kiri/kanan (−24 hingga +12 dB), mute setiap mic, level meter, reset.
- Low-latency DSP dalam C11 melalui callback AVAudioEngine, buffer ring tetap dan atomik (tanpa alokasi pada callback DSP).
- Target preferred hardware I/O buffer **10 ms**, input tap meminta 256 frame; iOS dan Bluetooth dapat menentukan nilai aktual yang berbeda.
- Ring audio membatasi backlog kira-kira 45 ms; frame lama dibuang jika backlog melebihi ambang. Ini dapat menimbulkan gap tetapi menghindari penumpukan delay. Angka ini bukan jaminan end-to-end delay.
- Output hard limiter pada 0.7 skala digital; bukan proteksi pendengaran absolut. Gain output default −12 dB.
- Background audio dengan UIBackgroundModes=audio dan AVAudioSession.playAndRecord.
- Stop pada interupsi, perubahan rute, atau reset media services. Tidak auto-restart.
- Gain dan pilihan mode disimpan secara lokal; tidak ada penyimpanan voice/audio.
- Tampilan dark mode, logo dan branding original.

## Memulai
1. Hubungkan TWS melalui Settings > Bluetooth.
2. Buka LocalCom dan ketuk **Periksa**. Beri izin mikrofon.
3. Pastikan input dan output adalah perangkat yang diinginkan. Pilih Split hanya jika 2×2 kanal terdeteksi.
4. Mulai sesi dengan volume iPhone dan output gain rendah.
5. Dalam keadaan diam/tidak berkendara, uji satu mic dan earbud pada satu waktu. Gunakan mute untuk memverifikasi cross-routing serta meter tiap kanal.
6. Jika hanya 1 input, aplikasi akan menolak Split. Shared Monitor hanya untuk uji monitor satu mikrofon.
7. Setelah tes selesai, ketuk Akhiri sesi.

Jangan mengubah pengaturan saat mengemudi. Hindari suara terlalu keras dan pastikan tetap dapat mendengar lingkungan. Jangan gunakan monitor jika timbul feedback. Semua peserta perlu mengetahui mikrofon aktif.

## Build dengan Xcode (macOS)
1. Buka `LocalCom.xcodeproj`.
2. Pilih target LocalCom → Signing & Capabilities → Automatically manage signing → pilih Team yang sah. Bundle ID default `me.mudil.localcom`; ganti bila konflik.
3. Sambungkan iPhone, pilih sebagai run destination dan Run. Pengujian Bluetooth/background harus pada iPhone fisik.
4. Untuk IPA bertanda tangan, pilih Generic iOS Device → Product > Archive → Distribute App → Debugging atau Release Testing sesuai akun/provisioning. Export IPA dan install pada device yang memenuhi syarat.
5. Jika diperlukan, sesuaikan deployment target; minimum proyek saat ini iOS 16.

### Build unsigned IPA
Pada Mac dengan Xcode:
```bash
./build-unsigned-ipa.sh
```
Hasil: `dist/LocalCom-unsigned.ipa`. IPA unsigned **tidak langsung dapat di-install**; perlu penandatanganan dan provisioning yang valid.

### Build dari Windows tanpa Mac lokal
1. Extract ZIP; buat repository GitHub sendiri.
2. Upload semua isi project termasuk folder tersembunyi `.github`.
3. GitHub Actions → **LocalCom unsigned IPA** → Run workflow (atau push branch main).
4. Jika build lulus, download artifact `LocalCom-unsigned-ipa`.
5. Sign dan install memakai metode distribusi yang sah atau gunakan macOS/Xcode untuk signed export.

Workflow menggunakan runner macOS; akses runner, kuota, toolchain, dan izin Actions mengikuti akun GitHub. Workflow disediakan, **belum dijalankan dalam lingkungan penyusunan paket ini**.

## Background audio
- Mulai sesi di foreground sebelum mengunci layar.
- Selama audio session aktif, iOS mendukung background playback/recording.
- Telepon masuk, interupsi, perubahan perangkat, force quit, atau kebijakan iOS dapat menghentikan sesi.
- Tidak menggunakan silent audio palsu, PushKit, atau CallKit untuk mempertahankan proses. Tidak meminta izin VoIP yang tidak diperlukan.
- Uji ketika layar terkunci minimal 10 menit. Uji saat aplikasi lain berjalan dan saat Bluetooth terputus.

## Verifikasi latensi dan hardware
- Rute HFP dapat memiliki delay codec, firmware, transport, buffer iOS, dan pemrosesan tambahan.
- Nilai I/O di UI adalah durasi buffer I/O sistem, **bukan pengukuran delay end-to-end**.
- Ukur delay dengan merekam sumber impuls dan bunyi earbud pada perekam eksternal yang sama, kemudian hitung selisih waktu. Tes kedua arah secara terpisah dan hindari volume berlebih.
- Tes SPLIT: tutup/mute sumber lain, bicara di mic kiri, pastikan meter kiri bergerak secara independen dan output hanya di earbud kanan; ulangi sebaliknya.
- Tes perubahan audio route saat sesi aktif, disconnect, interupsi panggilan, screen lock, reset gain, dan recovery manual.
- Jika delay TWS terlalu tinggi, aplikasi tidak dapat menjamin atau memaksa codec Bluetooth/parameter firmware.

## Pengujian yang sudah dilakukan
Core DSP C11 diuji di Linux:
```bash
cc -std=c11 -Wall -Wextra -Werror Audio/MudAudio.c Tests/test_audio.c -lm -o /tmp/localcom-test
/tmp/localcom-test
```
Lulus: cross-routing stereo, mute independen, gain, monitor satu kanal, output limiter, level meter, underflow, pembatasan backlog, ring wrap. Info.plist, asset JSON, scheme XML dan syntax shell telah diperiksa.

**Belum diuji:** kompilasi Swift/iOS, unsigned/signed IPA asli, latency end-to-end, background lock dengan iPhone/TWS fisik, identitas mic kiri-kanan. Lingkungan pembuatan adalah Linux tanpa Xcode/iOS SDK. Jangan menganggap proyek sudah production-ready sebelum pengujian tersebut.

## Referensi Apple
- https://developer.apple.com/documentation/avfaudio/avaudiosession/categoryoptions-swift.struct/allowbluetooth
- https://developer.apple.com/documentation/avfaudio/avaudiosessionportdescription
- https://developer.apple.com/documentation/avfaudio/avaudiosession/category-swift.struct/playandrecord
- https://developer.apple.com/documentation/xcode/distributing-apps-to-your-development-devices

## Author
Muzammil Fadhil (Mudil) · https://github.com/muzammilfadhil
"# LocalCom" 
