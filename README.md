# Penghitung Rakaat Sholat (Real-Time Camera)

Aplikasi Android (Flutter) untuk menghitung rakaat sholat secara real-time menggunakan kamera full-body dan **Google ML Kit Pose Detection** (pre-trained model, tanpa perlu training manual).

## Fitur
- Pilih jenis sholat: Subuh (2), Dzuhur (4), Ashar (4), Maghrib (3), Isya (4).
- Toggle suara (Text-to-Speech) aktif / nonaktif untuk menyebutkan angka rakaat.
- Tekan **PLAY & MULAI SHOLAT** -> kamera aktif, letakkan HP untuk menangkap posisi *full body*.
- Tampilan angka rakaat besar secara real-time di layar.

## Cara Build APK
1. Install [Flutter SDK](https://docs.flutter.dev/get-started/install/windows) dan Android Studio (Android SDK).
2. Jalankan di terminal pada folder proyek ini:
   ```bash
   flutter create .
   flutter pub get
   flutter build apk --release
   ```
3. File APK akan dihasilkan di:
   `build/app/outputs/flutter-apk/app-release.apk`
