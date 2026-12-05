# Threat Model — Campus Notify

Dokumen ini disusun sebagai bagian dari praktikum **Minggu 15: Secure Mobile Development** pada proyek Flutter `campus_notify` (kondisi baseline sebelum mitigasi diterapkan).

---

## 1. Empat Pertanyaan Threat Modeling

### 1.1 Apa yang sedang kita bangun dan lindungi?
`campus_notify` adalah aplikasi mobile Flutter untuk autentikasi mahasiswa, membaca pengumuman kampus per kategori, serta menerima notifikasi push melalui Firebase Cloud Messaging (FCM) dengan navigasi deep link.

Aset utama yang harus dilindungi meliputi:
1. **Kredensial pengguna** (email dan kata sandi saat login).
2. **Token sesi** (`access_token` dan `refresh_token`) yang disimpan di perangkat dan dikirim pada header `Authorization`.
3. **FCM Device Token (`fcm_token`)** yang dikirim ke backend (`POST /devices`).
4. **Kontrol navigasi / payload push notification** (`routeFromMessage`) agar tidak mengarahkan pengguna ke rute yang tidak semestinya.
5. **Integritas konfigurasi aplikasi, komunikasi API, dan artefak build** (`api_client.dart`, `AndroidManifest.xml`, `build.gradle.kts`, serta paket dependensi).
6. **Data pengumuman kampus** dan informasi diagnostik di halaman debug.

### 1.2 Siapa penyalahguna (Threat Actors) & apa yang bisa salah?
- **Penyerang jaringan lokal / MiTM** (mis. pada Wi-Fi publik kampus): dapat menyadap atau memodifikasi lalu lintas HTTP bila cleartext traffic diizinkan atau validasi TLS lemah.
- **Penyerang dengan akses fisik perangkat / ADB / backup**: dapat mengekstrak data aplikasi bila backup Android aktif (`android:allowBackup` tidak dimatikan) atau bila penyimpanan token tidak menggunakan konfigurasi penyimpanan aman yang tepat.
- **Pengirim payload notifikasi / deep link yang dimanipulasi**: dapat memicu navigasi ke rute internal aplikasi jika parameter `route` pada payload FCM tidak divalidasi.
- **Penganalisis biner (reverse engineer)**: dapat membongkar logika, URL endpoint, atau kredensial default yang tertanam di APK apabila build rilis tidak di-obfuscate dan masih menggunakan debug signing.
- **Kebocoran tidak disengaja oleh developer**: kredensial contoh yang hardcoded di UI (`LoginPage`), log `debugPrint` yang aktif tanpa `kDebugMode`, atau file konfigurasi sensitif yang ter-commit.

### 1.3 Jalur Serangan (Attack Paths) Utama
1. **Hardcoded credential & mock auth**: `LoginPage` mengisi otomatis email dan kata sandi contoh di `TextEditingController`, sedangkan `AuthRepositoryImpl` masih menggunakan implementasi mock lokal sehingga tidak ada verifikasi server.
2. **Konfigurasi penyimpanan & backup perangkat**: `TokenStore` belum memiliki abstraksi interface dan menggunakan `const FlutterSecureStorage()` dengan opsi default tanpa pengaturan `AndroidOptions` yang terverifikasi; selain itu `AndroidManifest.xml` belum menyetel `android:allowBackup="false"`.
3. **Komunikasi jaringan**: `AndroidManifest.xml` belum menetapkan `android:usesCleartextTraffic="false"` maupun `network_security_config`, dan `baseUrl` (`https://example-campus-api.test`) masih hardcoded di `api_client.dart`.
4. **Logging & exposure halaman debug**: `push_service.dart` memanggil `debugPrint` tanpa pembungkus `kDebugMode`, dan rute `/debug` (`DebugPage`) dapat diakses di semua mode build setelah login.
5. **Validasi rute deep link**: `routeFromMessage` di `core/format.dart` (dan `messaging/route_parser.dart`) menerima nilai `route` apa pun dari payload FCM tanpa pembatasan allowlist rute yang valid.
6. **Build release belum di-hardening**: `android/app/build.gradle.kts` masih memakai `signingConfigs.getByName("debug")` untuk `buildTypes.release` dan belum didokumentasikan/dijalankan dengan `--obfuscate --split-debug-info`.

### 1.4 Kontrol yang Sudah Ada vs Kontrol yang Diperlukan
| Aspek | Kontrol yang Sudah Ada | Kekurangan / Kontrol Tambahan yang Diperlukan |
| :--- | :--- | :--- |
| Penyimpanan Token | Menggunakan `FlutterSecureStorage` (bukan `SharedPreferences`); `clear()` dipanggil saat logout & refresh gagal | Buat abstraksi interface `TokenStore`, verifikasi `AndroidOptions` pada `flutter_secure_storage: ^11.2.0`, dan atur `android:allowBackup="false"` |
| Jaringan & API | `baseUrl` memakai skema `https://`; tidak ada `badCertificateCallback` yang selalu `true` | Setel `android:usesCleartextTraffic="false"`, tinjau `network_security_config`, pindahkan `baseUrl` ke `--dart-define`, dan catat keputusan certificate pinning di risk register (backend bukan milik sendiri/masih placeholder) |
| Secrets & Konfigurasi | — | Hapus default credential hardcoded di `LoginPage`, audit potensi secret di repo, dan perbarui `.gitignore` untuk file lokal & keystore |
| Privacy & Logging | `shortToken()` memotong FCM token menjadi 12 karakter awal di UI debug | Bungkus `debugPrint` dengan `kDebugMode`, tinjau data yang dikirim ke `/devices`, dan batasi/tinjau akses `DebugPage` |
| Build & Supply Chain | Dependensi dikelola di `pubspec.yaml` & `pubspec.lock` | Audit `flutter pub outdated` dan `flutter pub deps --style=compact`, tinjau komponen `exported` & permission manifest, serta gunakan release signing + `--obfuscate --split-debug-info` |

---

## 2. Inventaris Risiko Aset (Minimal 5 Aset)

| ID Aset | Aset | Ancaman | Kontrol yang Sudah Ada | Likelihood | Impact | Tingkat Risiko Awal |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **AST-01** | Kredensial Login (`email`, `password` di `LoginPage` & `Login`) | Kredensial default hardcoded (`mahasiswa@polinema.ac.id` / `123456`) terbawa ke build produksi; validasi password lemah (`length < 6`); auth masih mock tanpa verifikasi server | `obscureText: true` pada input password; validasi dasar di use case `Login` | Tinggi | Tinggi | **Tinggi (High)** |
| **AST-02** | Session Tokens (`access_token`, `refresh_token` di `TokenStore`) | Ekstraksi data aplikasi melalui backup Android atau konfigurasi storage Android yang belum eksplisit; risiko sesi tertinggal bila `clear()` tidak konsisten | Disimpan melalui `FlutterSecureStorage`; `store.clear()` dipanggil pada `logout()` dan kegagalan refresh `401` | Sedang | Tinggi | **Tinggi (High)** |
| **AST-03** | Konfigurasi Komunikasi API & Build (`api_client.dart`, `AndroidManifest.xml`, `build.gradle.kts`) | Potensi downgrade ke HTTP (cleartext tidak dimatikan eksplisit), backup data diizinkan default, release APK ditandatangani debug key, dan kode Dart mudah di-reverse engineer tanpa obfuscation | `baseUrl` menggunakan `https://`; tidak ada override `badCertificateCallback` yang mengabaikan sertifikat | Sedang | Tinggi | **Tinggi (High)** |
| **AST-04** | Payload Push Notification & Deep Link Route (`push_service.dart`, `core/format.dart`) | Manipulasi `message.data['route']` mengarahkan pengguna ke rute internal yang tidak diharapkan (mis. `/debug`); log background mencetak rute tanpa guard `kDebugMode` | `GoRouter` redirect memaksa user yang belum login kembali ke `/login`; route kosong fallback ke `/` | Sedang | Sedang | **Sedang (Medium)** |
| **AST-05** | FCM Device Token (`fcm_token`) & Informasi Diagnostik (`DebugPage`) | Pengungkapan token atau status sinkronisasi backend pada halaman `/debug` jika dapat diakses di rilis; error push dicetak lewat `debugPrint` tanpa `kDebugMode` | `shortToken()` memotong tampilan token hingga 12 karakter awal; endpoint `/devices` dilindungi header `Bearer` | Sedang | Sedang | **Sedang (Medium)** |
| **AST-06** | Data Pengumuman Kampus (`Announcement`) | Kebocoran informasi pengumuman internal jika proteksi rute dilewati atau manipulasi data jika nanti terhubung ke API tanpa TLS ketat | Route `/` dan `/pengumuman/:id` dijaga redirect `authStateProvider`; saat ini data hanya mock statis lokal | Rendah | Rendah–Sedang | **Rendah (Low)** |

---

## 3. Pemetaan ke OWASP Mobile Top 10 (2024)

| Kode | Kategori OWASP Mobile Top 10 (2024) | Relevansi pada `campus_notify` | Lokasi Terkait |
| :--- | :--- | :--- | :--- |
| **M1** | **Improper Credential Usage** | Default email dan kata sandi hardcoded di controller UI `LoginPage`; mekanisme login masih mock dan menghasilkan token deterministik dari email. | [login_page.dart](file:///d:/sharren/semester5/PemrogramanMobile/244107020191-mobile-course/15-week-15-secure-mobile-development/campus_notify/lib/features/auth/presentation/pages/login_page.dart), [auth_repository_impl.dart](file:///d:/sharren/semester5/PemrogramanMobile/244107020191-mobile-course/15-week-15-secure-mobile-development/campus_notify/lib/features/auth/data/repositories/auth_repository_impl.dart) |
| **M2** | **Inadequate Supply Chain Security** | Belum ada audit dependensi berkala (`flutter pub outdated` / `pub deps`) untuk library pihak ketiga (`dio`, `flutter_secure_storage`, `firebase_*`, `flutter_local_notifications`); `build.gradle.kts` memakai debug signing pada build release. | [pubspec.yaml](file:///d:/sharren/semester5/PemrogramanMobile/244107020191-mobile-course/15-week-15-secure-mobile-development/campus_notify/pubspec.yaml), [build.gradle.kts](file:///d:/sharren/semester5/PemrogramanMobile/244107020191-mobile-course/15-week-15-secure-mobile-development/campus_notify/android/app/build.gradle.kts) |
| **M3** | **Insecure Authentication / Authorization** | `hasSession()` hanya memeriksa keberadaan `access_token` (`!= null`) tanpa verifikasi validitas/kedaluwarsa server; rute `/debug` dapat dibuka oleh user login di semua environment. | [auth_repository_impl.dart](file:///d:/sharren/semester5/PemrogramanMobile/244107020191-mobile-course/15-week-15-secure-mobile-development/campus_notify/lib/features/auth/data/repositories/auth_repository_impl.dart), [main.dart](file:///d:/sharren/semester5/PemrogramanMobile/244107020191-mobile-course/15-week-15-secure-mobile-development/campus_notify/lib/main.dart) |
| **M4** | **Insufficient Input / Output Validation** | `routeFromMessage` menerima string rute sembarang dari payload FCM lalu meneruskannya ke `router.push(route)` tanpa allowlist rute yang sah; validasi login hanya cek `@` dan `length >= 6`. | [format.dart](file:///d:/sharren/semester5/PemrogramanMobile/244107020191-mobile-course/15-week-15-secure-mobile-development/campus_notify/lib/core/format.dart), [login.dart](file:///d:/sharren/semester5/PemrogramanMobile/244107020191-mobile-course/15-week-15-secure-mobile-development/campus_notify/lib/features/auth/domain/usecases/login.dart) |
| **M5** | **Insecure Communication** | `AndroidManifest.xml` belum menyetel `android:usesCleartextTraffic="false"` dan `network_security_config`; certificate pinning belum diterapkan (perlu tinjauan kepemilikan backend). | [AndroidManifest.xml](file:///d:/sharren/semester5/PemrogramanMobile/244107020191-mobile-course/15-week-15-secure-mobile-development/campus_notify/android/app/src/main/AndroidManifest.xml), [api_client.dart](file:///d:/sharren/semester5/PemrogramanMobile/244107020191-mobile-course/15-week-15-secure-mobile-development/campus_notify/lib/shared/data/api_client.dart) |
| **M6** | **Inadequate Privacy Controls** | `debugPrint` pada `push_service.dart` berjalan tanpa pembungkus `kDebugMode`; perlu tinjauan data minimal yang dikirim ke `/devices` dan eksposur status di `DebugPage`. | [push_service.dart](file:///d:/sharren/semester5/PemrogramanMobile/244107020191-mobile-course/15-week-15-secure-mobile-development/campus_notify/lib/shared/messaging/push_service.dart), [debug_page.dart](file:///d:/sharren/semester5/PemrogramanMobile/244107020191-mobile-course/15-week-15-secure-mobile-development/campus_notify/lib/shared/messaging/debug_page.dart) |
| **M7** | **Insufficient Binary Protections** | Build release masih menggunakan debug signing (`signingConfigs.getByName("debug")`) dan belum menerapkan obfuscation simbol Dart (`--obfuscate --split-debug-info`). | [build.gradle.kts](file:///d:/sharren/semester5/PemrogramanMobile/244107020191-mobile-course/15-week-15-secure-mobile-development/campus_notify/android/app/build.gradle.kts) |
| **M8** | **Security Misconfiguration** | `android:allowBackup` dan `android:usesCleartextTraffic` belum diatur eksplisit di `AndroidManifest.xml`; `baseUrl` hardcoded; masih ada file legacy tidak terpakai `lib/data/auth_repository.dart`. | [AndroidManifest.xml](file:///d:/sharren/semester5/PemrogramanMobile/244107020191-mobile-course/15-week-15-secure-mobile-development/campus_notify/android/app/src/main/AndroidManifest.xml), [api_client.dart](file:///d:/sharren/semester5/PemrogramanMobile/244107020191-mobile-course/15-week-15-secure-mobile-development/campus_notify/lib/shared/data/api_client.dart), [auth_repository.dart](file:///d:/sharren/semester5/PemrogramanMobile/244107020191-mobile-course/15-week-15-secure-mobile-development/campus_notify/lib/data/auth_repository.dart) |
| **M9** | **Insecure Data Storage** | `TokenStore` belum memiliki abstraksi interface yang bersih dan belum mengonfigurasi opsi penyimpanan Android secara eksplisit pada `FlutterSecureStorage`; backup OS berisiko menyalin data aplikasi. | [token_store.dart](file:///d:/sharren/semester5/PemrogramanMobile/244107020191-mobile-course/15-week-15-secure-mobile-development/campus_notify/lib/shared/data/token_store.dart), [AndroidManifest.xml](file:///d:/sharren/semester5/PemrogramanMobile/244107020191-mobile-course/15-week-15-secure-mobile-development/campus_notify/android/app/src/main/AndroidManifest.xml) |
| **M10** | **Insufficient Cryptography** | Konfigurasi enkripsi penyimpanan lokal pada `flutter_secure_storage` (`^11.2.0`) belum disetel/diverifikasi secara eksplisit; belum ada penandatanganan rilis dengan release keystore. | [token_store.dart](file:///d:/sharren/semester5/PemrogramanMobile/244107020191-mobile-course/15-week-15-secure-mobile-development/campus_notify/lib/shared/data/token_store.dart), [build.gradle.kts](file:///d:/sharren/semester5/PemrogramanMobile/244107020191-mobile-course/15-week-15-secure-mobile-development/campus_notify/android/app/build.gradle.kts) |
