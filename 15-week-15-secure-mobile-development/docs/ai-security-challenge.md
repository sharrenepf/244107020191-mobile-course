# AI Security Challenge — Campus Notify

Dokumentasi lengkap proses review keamanan berbantuan AI, verifikasi 6 poin terhadap seluruh temuan, serta studi kasus refactoring prioritas (`SEC-008`).

---

## 1. Prompt Review Keamanan & Konteks Disamarkan

### Prompt yang Digunakan
> "Lakukan security review pada potongan kode aplikasi Flutter `campus_notify` berikut (konteks sudah disamarkan: `API_BASE_URL=https://api.example.test`, token disamarkan `tok***xyz`, API key disamarkan `AIzaSy***AZI`).
> Fokuskan analisis pada: (1) validasi deep link dari payload push notification (`routeFromMessage`), (2) eksposur rute `/debug` pada build rilis, (3) penyimpanan token dan konfigurasi jaringan/manifest.
> Berikan temuan prioritas, risiko, dan usulan perbaikan minimal sesuai Clean Architecture tanpa menambah library baru."

### Konteks Kode yang Disamarkan
- **Parser rute (`lib/core/format.dart`)**:
  ```dart
  String routeFromMessage(Map<String, dynamic> data) {
    final raw = data['route']?.toString().trim();
    if (raw == null || raw.isEmpty) return '/';
    return raw.startsWith('/') ? raw : '/$raw';
  }
  ```
- **Router & UI debug (`lib/main.dart`, `lib/features/announcements/presentation/pages/home_page.dart`)**:
  - `GoRoute(path: AppRoutes.debug, ...)` dan tombol `IconButton(tooltip: 'Debug FCM', ...)` aktif di semua mode build (`debug`, `profile`, `release`).
- **Konfigurasi sensitif (disamarkan)**:
  - `API_BASE_URL`: `https://example-campus-api.test` (disediakan lewat `--dart-define`).
  - Token sesi: `tok***xyz` disimpan lewat `SecureTokenStore`.
  - Firebase API key: `AIzaSy***AZI` di `google-services.json`.

---

## 2. AI Verification Checklist (6 Poin)

Kriteria verifikasi:
1. Terbukti pada kode/konfigurasi nyata (bukan *false positive*).
2. Sesuai versi paket di `pubspec.yaml`/`pubspec.lock` dan dokumentasi resmi.
3. Prompt & dokumentasi bebas kredensial/token/API key asli (disamarkan).
4. Perubahan minimal & tidak *over-engineering*.
5. Tidak melemahkan kontrol keamanan lain.
6. Dapat/telah diverifikasi melalui `flutter analyze`, `flutter test`, atau uji perangkat.

| ID | Temuan | 1. Kode Nyata | 2. Versi & API Resmi | 3. Data Disamarkan | 4. Minimal | 5. Tidak Melemahkan Kontrol | 6. Terverifikasi | Keputusan |
| :--- | :--- | :---: | :---: | :---: | :---: | :---: | :---: | :--- |
| **SEC-001** | Kredensial default hardcoded di `LoginPage` | ✅ | ✅ | ✅ (`123***`) | ✅ | ✅ | ✅ | Mitigated (Langkah 4) |
| **SEC-002** | `TokenStore` konkret & opsi `FlutterSecureStorage` | ✅ | ✅ (`11.2.0`) | ✅ | ✅ | ✅ | ✅ | Mitigated (Langkah 3) |
| **SEC-003** | `allowBackup`, `usesCleartextTraffic`, `network_security_config` | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ | Mitigated (Langkah 5) |
| **SEC-004** | `API_BASE_URL` hardcoded & cek HTTPS | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ | Mitigated (Langkah 4–5) |
| **SEC-005** | `debugPrint` tanpa `kDebugMode` | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ | Mitigated (Langkah 7) |
| **SEC-006** | `.gitignore` `.env` & keystore | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ | Mitigated (Langkah 4) |
| **SEC-007** | `google-services.json` di riwayat Git | ✅ | ✅ | ✅ (`AIzaSy***AZI`) | ✅ | ✅ | ⏳ (Google Console) | Tindak lanjut eksternal |
| **SEC-008** | Deep link `routeFromMessage` tanpa allowlist & `/debug` terbuka | ✅ | ✅ (`go_router 18.0.2`) | ✅ | ✅ (setelah koreksi) | ✅ | ✅ | **Direfactor (Langkah 9)** |
| **SEC-009** | Debug signing release & auth mock | ✅ | ✅ | ✅ | ✅ | ✅ | ⏳ (pra-produksi) | Risk Register (`RSK-02`, `RSK-03`) |
| **SEC-010** | Outdated deps & tanpa pinning | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ | Risk Register (`RSK-01`, `RSK-05`) |

---

## 3. Studi Kasus Refactoring Prioritas (`SEC-008`)

### Temuan AI
AI menyoroti dua celah pada navigasi notifikasi dan halaman diagnostik:
1. `routeFromMessage` menerima rute apa pun (mis. `/debug`, `//evil.test`, atau traversal `/pengumuman/1/../login`) lalu meneruskannya ke `router.push(route)`.
2. Halaman `DebugPage` (`/debug`) tetap terdaftar dan tombolnya tampil di build release.

AI awalnya mengusulkan:
- Membuat class `RouteValidatorService` baru lengkap dengan dependency injection.
- Menghapus `DebugPage` dan rute `/debug` secara permanen.

### Koreksiku
1. **Menolak pembuatan `RouteValidatorService` baru**: Menambah class service & DI hanya untuk validasi string satu fungsi pure Dart adalah *over-engineering* dan menambah kompleksitas tanpa manfaat nyata.
2. **Menolak penghapusan total `DebugPage`**: `DebugPage` tetap berguna saat praktikum dan debugging FCM di mode debug.

### Alasan Keputusan Akhir & Implementasi
- Memperketat `routeFromMessage` di [format.dart](file:///d:/sharren/semester5/PemrogramanMobile/244107020191-mobile-course/15-week-15-secure-mobile-development/campus_notify/lib/core/format.dart) dengan allowlist ketat (`'/'` dan pola `^/pengumuman/[A-Za-z0-9_-]+$`); rute di luar allowlist (termasuk `/debug`, URL eksternal, atau path traversal) otomatis fallback aman ke `'/'`.
- Membungkus `GoRoute` `AppRoutes.debug` di [main.dart](file:///d:/sharren/semester5/PemrogramanMobile/244107020191-mobile-course/15-week-15-secure-mobile-development/campus_notify/lib/main.dart) dan tombol `Debug FCM` di [home_page.dart](file:///d:/sharren/semester5/PemrogramanMobile/244107020191-mobile-course/15-week-15-secure-mobile-development/campus_notify/lib/features/announcements/presentation/pages/home_page.dart) dengan `if (kDebugMode)` sehingga fitur debug hanya tersedia pada build debug dan tidak terekspos di rilis.
