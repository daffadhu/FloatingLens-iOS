# FloatingLensCBT (iOS)

Browser CBT iOS (`WKWebView`) dengan custom `User-Agent` (`dp2jktsukses`) dan **Floating Lens** bawaan di dalam app — berjalan di iPhone non-jailbreak tanpa memicu `visibilitychange` / `blur`.

## Fitur
- **CBT WebView**: Default membuka `http://cbt.dp2jkt.com` dengan `User-Agent: dp2jktsukses` + anti-blur JS (`document.hidden = false`, blokir event `visibilitychange`/`blur`/`pagehide`).
- **Floating Bubble**: Geser bebas (auto-snap ke pinggir layar).
  - **Tap 1x**: Ambil snapshot layar CBT → crop area soal → langsung scan ke Google Lens.
  - **Tahan (Long-press)**: Buka menu cepat (Reload, Back, Pengaturan URL/UA, Sembunyikan Bubble).
  - **Triple-tap pojok kanan atas**: Munculkan kembali bubble jika disembunyikan.
- **Google Lens 3-Layer Uploader**: `lens.google.com/v3/upload` → `lens.google.com/upload` → fallback `tmpfiles.org` + `uploadbyurl`.
- **Isolated Session**: Hasil Lens tampil di jendela floating terpisah (`WKWebsiteDataStore.nonPersistent()`) agar cookie dan User-Agent tidak bocor ke sesi CBT.

## Cara Build `.ipa` (Tanpa Mac)
1. Push folder ini ke repository GitHub baru (branch `main`).
2. Buka tab **Actions** → workflow `Build iOS IPA (FloatingLensCBT)` jalan otomatis di `macos-latest`.
3. Download `FloatingLensCBT.ipa` dari **Artifacts** atau **Releases**.
4. Install ke iPhone pakai **AltStore**, **SideStore**, **Sideloadly**, atau **TrollStore**.
