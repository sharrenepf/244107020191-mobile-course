# Risk Register — Campus Notify

Dokumen ini mencatat **risiko sisa (residual risks)** setelah mitigasi pada Minggu 15 serta keputusan penerimaan risiko (*risk acceptance*) beserta alasan eksplisit dan rencana peninjauannya.

---

## 1. Daftar Risiko Sisa & Keputusan

| ID Risiko | Terkait Temuan | Deskripsi Risiko Sisa | Tingkat Risiko Sisa | Keputusan | Alasan Eksplisit | Pemilik & Tindak Lanjut |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **RSK-01** | SEC-010 | **Tidak menerapkan TLS Certificate Pinning** pada `Dio` (`api_client.dart`), sehingga aplikasi bergantung pada validasi CA sistem OS. | **Sedang** | **Accepted (Diterima untuk saat ini)** | Backend saat ini masih berupa placeholder (`https://example-campus-api.test`) dan bukan server produksi milik sendiri yang sertifikatnya dikelola langsung. Menerapkan pinning sekarang berisiko tinggi menyebabkan aplikasi gagal konek (*denial of service*) saat sertifikat/CA dirotasi. Kontrol kompensasi: `usesCleartextTraffic="false"`, `network_security_config` (system CA only), dan validasi skema `https`. | Evaluasi ulang saat backend produksi milik sendiri tersedia (sertakan *backup SPKI pin* + rencana rotasi). |
| **RSK-02** | SEC-009 | **Autentikasi & data pengumuman masih mock lokal** (`AuthRepositoryImpl` & `AnnouncementRepositoryImpl`), serta `hasSession()` hanya memeriksa keberadaan token. | **Tinggi (bila dirilis)** / **Rendah (lingkup lab)** | **Accepted sementara (Lingkup Praktikum)** | Ruang lingkup praktikum berfokus pada hardening aplikasi klien `campus_notify` yang tersedia tanpa server backend produksi. Mengganti mock dengan backend eksternal berada di luar lingkup perubahan minimal praktikum. | Wajib diganti dengan backend auth nyata (verifikasi token server-side) sebelum distribusi publik. |
| **RSK-03** | SEC-009 | **`buildTypes.release` masih menggunakan `signingConfigs.getByName("debug")`** di `android/app/build.gradle.kts`. | **Tinggi (bila dirilis)** | **Accepted sementara (Lingkup Dev/Lab)** | Belum tersedia release keystore produksi pada workspace praktikum. Membuat/mengganti signing config dengan keystore nyata dilakukan saat tahap rilis. `.gitignore` sudah diperbarui untuk memblokir `*.jks`, `*.keystore`, dan `key.properties`. | Buat release keystore privat + `android/key.properties` dan build dengan `--obfuscate --split-debug-info` sebelum rilis. |
| **RSK-04** | SEC-007 | **`google-services.json` (`AIzaSy***AZI`) sudah ter-commit di riwayat Git** dari praktikum minggu sebelumnya (`06`–`14`). | **Sedang** | **Mitigate Externally / Monitored** | `api_key` pada `google-services.json` adalah identifier klien Android Firebase, namun tetap berisiko disalahgunakan bila tidak dibatasi. Menghapus file dari commit terbaru tidak menghapus riwayat Git lama. | Terapkan Application Restriction (package `com.example.campus_notify` + SHA-1) & API Restriction di Google Cloud Console atau lakukan rotasi key. |
| **RSK-05** | SEC-010 | **Versi beberapa paket tertinggal** (`flutter_local_notifications: 19.0.0`, `firebase_core: 4.15.0`, `firebase_messaging: 16.7.0`). | **Rendah–Sedang** | **Accepted / Monitored** | Upgrade major massal (`flutter_local_notifications` v19 → v23, `firebase_core` v4 → v5) berisiko memicu breaking changes pada API inisialisasi notifikasi yang sudah stabil untuk praktikum. | Pantau changelog keamanan melalui `flutter pub outdated` dan jadwalkan upgrade bertahap dengan regresi test penuh. |
| **RSK-06** | SEC-008 | **Deep link `routeFromMessage` & rute `/debug`** (sebelumnya menerima rute bebas). | **Rendah** | **Mitigated (Dimitigasi di Langkah 9)** | `routeFromMessage` kini dibatasi allowlist (`/` dan `/pengumuman/<id>` valid) dan rute/tombol `/debug` dibatasi ke `kDebugMode`. | Dipertahankan di unit test regresi (Langkah 10). |

---

## 2. Catatan Audit
- Analisis statis (`flutter analyze --fatal-infos`) dan unit test (`flutter test`) lulus setelah seluruh mitigasi pada Langkah 3–7.
- Verifikasi perangkat nyata (`adb shell run-as` dan uji build release terobfuscasi) dijalankan oleh pemilik proyek pada perangkat/emulator debug & release lokal.
