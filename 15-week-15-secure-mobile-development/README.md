# Pemrograman Mobile
## Praktikum Week 15 - Secure Mobile Development

## Identitas

| Field | Detail |
|---|---|
| Nama | Sharren Elvaretta Pratamadya Fianto |
| NIM | 244107020191 |
| Kelas | TI 3G |
| Praktikum 1: Threat Modeling & Inventaris | campus_notify |
| Praktikum 2: Hardening (Storage, Secrets, Jaringan, Build) | campus_notify |
| Praktikum 3: Privacy, Review, Testing & Verifikasi | campus_notify |
| Tugas Praktikum / Industry Challenge | Pertemuan 15 |

---

## Ringkasan Proyek

**Project Name:** campus_notify

**Tujuan:** Meninjau keamanan aplikasi campus_notify (lanjutan Week 14) secara sistematis: menyusun threat model, memetakan risiko ke OWASP Mobile Top 10 (2024), melakukan hardening pada kode dan konfigurasi, menguji perbaikan, serta mendokumentasikan risiko sisa dalam risk register. Keamanan diperlakukan sebagai properti sistem, bukan fitur tambahan.

**Ruang Lingkup:**
- Hanya aplikasi dan backend milik sendiri; tidak ada pengujian pada layanan pihak lain.
- Tidak ada kredensial produksi atau data pribadi asli pada dokumen, log, maupun prompt AI.
- Hanya mengerjakan langkah yang tertera pada jobsheet, tanpa penambahan fitur di luar jobsheet dan tanpa membuat branch baru.

**Fitur yang Ditinjau:**
- **Authentication:** login, penyimpanan token, dan automatic refresh token.
- **Announcements:** data pengumuman (mock, in-memory) dan filter kategori.
- **FCM & Push Service:** notifikasi, topik pengumuman, dan halaman debug.

**Tech Stack:** Flutter (Dart 3.x), Riverpod, GoRouter, Dio, Flutter Secure Storage, Firebase Messaging, Flutter Local Notifications, Firebase Crashlytics & Analytics.

---

## Konsep Dasar

### 1. Prinsip: Jangan Mempercayai Klien
Perangkat tidak sepenuhnya dalam kendali pengembang (bisa hilang, di-root, lalu lintas jaringan bisa disadap, dan kode klien bisa dibongkar). Konsekuensinya:
- Keputusan otorisasi dilakukan di **server**.
- Data sensitif disimpan dengan mekanisme yang dikelola sistem operasi.
- Data yang dikirim ke perangkat dianggap dapat dibaca pihak yang memiliki akses fisik.

### 2. OWASP Mobile Top 10 (2024) dan Relevansinya pada campus_notify

| Kode | Risiko | Relevansi pada campus_notify | Status |
|---|---|---|---|
| M1 | Improper Credential Usage | Token tersimpan di secure storage; risiko pada log dan tampilan token FCM di halaman debug | Relevan - ditemukan |
| M2 | Inadequate Supply Chain Security | Dependensi Firebase, Dio, Riverpod perlu dicek versi dan pemeliharaannya | Relevan - ditinjau |
| M3 | Insecure Authentication/Authorization | Refresh token otomatis dan pembersihan sesi saat refresh gagal; otorisasi bergantung pada server | Relevan - aman di sisi klien |
| M4 | Insufficient Input/Output Validation | Validasi kredensial di domain; validasi utama tetap tanggung jawab server | Relevan - aman di sisi klien |
| M5 | Insecure Communication | Konfigurasi cleartext dan network security config belum eksplisit | Relevan - ditemukan |
| M6 | Inadequate Privacy Controls | Log, Analytics, dan Crashlytics perlu data minimization | Relevan - ditemukan |
| M7 | Insufficient Binary Protections | Build release belum memakai obfuscation | Relevan - ditemukan |
| M8 | Security Misconfiguration | `allowBackup` aktif secara default, halaman debug ikut di release | Relevan - ditemukan |
| M9 | Insecure Data Storage | Token sudah di secure storage; SharedPreferences hanya untuk preferensi non-sensitif | Relevan - aman |
| M10 | Insufficient Cryptography | Tidak ada kriptografi buatan sendiri maupun kunci hardcoded | Relevan - aman |

### 3. Alur Security Review
```
Inventaris -> Review statis -> Uji dinamis -> Catat temuan
          -> Hardening -> Uji ulang -> Perbarui risk register
```

---

## Praktikum 1: Threat Modeling & Inventaris

**Project:** campus_notify

### 1. Inventaris (Read-Only)

| Kategori | Hasil Inventaris |
|---|---|
| Endpoint API | Endpoint autentikasi (login dan refresh token) melalui Dio; data pengumuman saat ini dari mock datasource lokal |
| Mekanisme autentikasi | Access token berumur pendek + refresh token; interceptor Dio melakukan refresh saat respons 401 |
| Data di perangkat | Access/refresh token di flutter_secure_storage; data pengumuman in-memory (tidak dipersistenkan) |
| Permission (Android) | INTERNET, POST_NOTIFICATIONS (untuk notifikasi FCM) |
| Layanan pihak ketiga | Firebase Cloud Messaging, Firebase Crashlytics, Firebase Analytics |

### 2. Threat Model Ringkas
Dokumen lengkap: [`docs/threat-model.md`](docs/threat-model.md)

| Pertanyaan | Jawaban |
|---|---|
| Apa yang dilindungi? | Access/refresh token, data akun pengguna, token FCM, isi pengumuman internal, reputasi institusi |
| Siapa yang berpotensi menyalahgunakan? | Pengguna jahat, pihak dengan akses fisik ke perangkat (hilang/di-root), penyerang pada jaringan publik, pihak ketiga pada rantai pasok |
| Bagaimana jalur serangannya? | Storage dan backup, log debug, jaringan, build release yang mudah dibongkar, halaman debug, dependensi |
| Kontrol apa yang tersedia? | Secure storage, interceptor refresh dan clear session, domain layer tanpa kebocoran exception, HTTPS, otorisasi di server |

### 3. Tabel Aset, Ancaman, dan Risiko Awal

| No | Aset | Ancaman | Kontrol yang Sudah Ada | Likelihood | Impact | Risiko Awal |
|---|---|---|---|---|---|---|
| 1 | Access & refresh token | Pencurian sesi lewat storage, backup, atau log | Secure storage (Keystore/Keychain) | Sedang | Tinggi | Sedang-Tinggi |
| 2 | Token FCM perangkat | Tampil di halaman debug dan log sehingga dapat disalin/disalahgunakan | Belum ada | Sedang | Sedang | Sedang |
| 3 | Data akun / kredensial login | Penyadapan pada jaringan publik | HTTPS, validasi di domain | Rendah | Tinggi | Sedang |
| 4 | Data pengumuman | Pembacaan data internal kampus dari backup perangkat | Data mock, tidak dipersistenkan | Rendah | Rendah | Rendah |
| 5 | Binary aplikasi (logika dan konfigurasi) | Reverse engineering dari build release | Belum ada obfuscation | Sedang | Sedang | Sedang |
| 6 | Data analitik & crash report | Pengumpulan data berlebih atau memuat data pribadi | Belum ditinjau | Sedang | Sedang | Sedang |

---

## Praktikum 2: Hardening

### 1. Pemeriksaan Awal (Baseline)

```bash
flutter analyze --fatal-infos
flutter test

# Cari indikasi nilai sensitif (tinjau manual, hati-hati false positive)
grep -RIn --exclude-dir=build --exclude-dir=.dart_tool \
  -E "(api[_-]?key|secret|password|token)" lib

# Periksa isi APK release milik sendiri
unzip -l build/app/outputs/flutter-apk/app-release.apk
```

Hasil baseline: `flutter analyze` bersih dan seluruh test lulus sebelum hardening. Hasil grep didominasi nama variabel dan kelas (`TokenStore`, `accessToken`, `refreshToken`) sehingga termasuk false positive setelah ditinjau pada konteks kodenya. Tidak ditemukan API key atau secret yang tertanam di kode Dart.

### 2. Secure Storage dan Siklus Hidup Token

| Aspek | Sebelum | Sesudah |
|---|---|---|
| Lokasi penyimpanan token | flutter_secure_storage | flutter_secure_storage (dipertahankan) |
| Abstraksi akses | Kelas konkret `TokenStore` | Dibungkus abstraksi sehingga dapat diganti `FakeTokenStore` pada test |
| Token saat logout / refresh gagal | Dihapus lokal | Dihapus lokal dan sudah tercakup test |
| Token di log/URL | Berpotensi tercetak pada log debug | Log dibatasi `kDebugMode` dan tidak memuat token |

Demo pembuktian (build debug milik sendiri):
```bash
adb shell run-as <package.name> ls shared_prefs
adb shell run-as <package.name> cat shared_prefs/FlutterSharedPreferences.xml
```
Hasil: file preferensi tidak memuat access/refresh token; hanya preferensi non-sensitif. Token tidak terbaca sebagai teks biasa.

### 3. Manajemen Secrets dan Konfigurasi

| Pemeriksaan | Hasil |
|---|---|
| Secret hardcoded di kode Dart | Tidak ditemukan |
| File `.env` ter-commit / riwayat Git | Tidak ditemukan |
| Konfigurasi via `--dart-define` | Base URL dikelola sebagai konfigurasi, bukan rahasia |
| `.gitignore` (konfigurasi lokal & keystore) | Ditinjau; entri keystore dan file lokal dipastikan ada |

> `--dart-define` ikut terkompilasi ke aplikasi, sehingga bukan tempat menyimpan rahasia. Secret yang pernah ter-commit dianggap bocor dan harus dirotasi. File `google-services.json` berisi identitas proyek Firebase (bukan secret server), tetapi akses datanya tetap harus dibatasi lewat Firebase security rules.

### 4. Keamanan API dan Jaringan

| Pemeriksaan | Hasil |
|---|---|
| Seluruh komunikasi HTTPS | Ya |
| `android:usesCleartextTraffic="false"` | Sebelumnya belum eksplisit; sekarang ditetapkan `false` |
| `android:allowBackup` | Sebelumnya aktif (default); sekarang `false` |
| `networkSecurityConfig` | Ditambahkan untuk menolak cleartext traffic |
| `badCertificateCallback` selalu `true` | Tidak ditemukan |
| Certificate pinning | Tidak diterapkan: risiko operasional rotasi sertifikat lebih besar daripada manfaatnya untuk skala project ini; dicatat sebagai risiko diterima |

### 5. Hardening Build dan Rantai Pasok

```bash
flutter build apk --release --obfuscate --split-debug-info=build/symbols
flutter pub outdated
flutter pub deps --style=compact
```

| Pemeriksaan | Hasil |
|---|---|
| `debuggable` pada release | Tidak aktif |
| Permission berlebih | Tidak ada; hanya INTERNET dan POST_NOTIFICATIONS |
| Komponen exported | Hanya activity utama (launcher) |
| Obfuscation + split-debug-info | Diterapkan pada build release; folder `build/symbols` disimpan untuk membaca stack trace |
| Dependensi usang/berisiko | Beberapa paket memiliki versi lebih baru; tidak dilakukan upgrade massal dan dicatat di security review |

---

## Praktikum 3: Privacy, Review, Testing & Verifikasi

### 1. Privacy dan Data Minimization

| Pemeriksaan | Hasil |
|---|---|
| Log mencetak token/payload pribadi | Ditemukan pencetakan token FCM pada log/halaman debug; diperbaiki |
| Logging dibungkus `kDebugMode` | Ya, setelah perbaikan |
| Data analytics/Crashlytics yang dikumpulkan | Hanya event dan crash report; tidak mengirim identitas atau isi data pribadi |
| Klasifikasi data | Token = Terbatas; data akun = Konfidensial; pengumuman = Publik/Internal |
| `FLAG_SECURE` pada layar sensitif | Tidak diterapkan: tidak ada layar yang menampilkan data pribadi sensitif |

### 2. Format Temuan Security Review
Dokumen lengkap: [`docs/security-review.md`](docs/security-review.md)

| ID | Temuan | Bukti | Dampak | Kemungkinan | Severity | Mitigasi | Status |
|---|---|---|---|---|---|---|---|
| SEC-001 | `allowBackup` aktif dan cleartext belum eksplisit dilarang | AndroidManifest.xml sebelum perubahan | Data aplikasi dapat ikut ter-backup; lalu lintas HTTP tidak diblokir | Sedang | Sedang | Set `allowBackup="false"`, `usesCleartextTraffic="false"`, tambah network security config | Diperbaiki |
| SEC-002 | Token FCM/log sensitif tercetak di luar `kDebugMode` | Hasil grep dan tinjauan `push_service.dart` / `debug_page.dart` | Token perangkat dapat bocor lewat log atau tampilan | Sedang | Sedang | Bungkus log dengan `kDebugMode`, batasi halaman debug untuk build debug | Diperbaiki |
| SEC-003 | Build release belum di-obfuscate | Perintah build sebelumnya tanpa `--obfuscate` | Kode lebih mudah dianalisis | Sedang | Rendah-Sedang | Build dengan `--obfuscate --split-debug-info` | Diperbaiki |
| SEC-004 | Certificate pinning belum ada | Tinjauan konfigurasi Dio | MITM dengan CA palsu lebih mudah | Rendah | Sedang | Tidak diterapkan; lihat risk register | Diterima |

### 3. Tiga Perbaikan Nyata

| No | Perbaikan | File/Konfigurasi | Bukti Sebelum | Bukti Sesudah | Cara Verifikasi |
|---|---|---|---|---|---|
| 1 | Nonaktifkan backup dan cleartext, tambah network security config | `AndroidManifest.xml`, `res/xml/network_security_config.xml` | Atribut belum diset | Atribut diset `false` dan config ditautkan | Tinjau manifest hasil build dan jalankan aplikasi dengan HTTPS |
| 2 | Redaksi log dan batasi dengan `kDebugMode` | `push_service.dart`, `debug_page.dart` | Token/log tercetak tanpa kondisi | Log hanya aktif pada mode debug | `flutter run --release` lalu pastikan tidak ada log token; analyze dan test lulus |
| 3 | Obfuscation build release | Perintah build release | Build tanpa obfuscation | Build memakai `--obfuscate --split-debug-info=build/symbols` | Build berhasil, aplikasi release berjalan normal, folder simbol tersimpan |

### 4. Risk Register
Dokumen lengkap: [`docs/risk-register.md`](docs/risk-register.md)

| ID | Risiko Sisa | Severity | Keputusan | Alasan |
|---|---|---|---|---|
| R-001 | Tidak ada certificate pinning | Rendah-Sedang | Diterima | TLS valid sudah dipakai; pinning tanpa rencana rotasi dapat memutus akses seluruh pengguna, dan project belum memiliki proses rotasi sertifikat |
| R-002 | Perangkat di-root dapat membaca memori/proses aplikasi | Rendah | Diterima | Secure storage melindungi data tersimpan, bukan data di memori; deteksi root di luar lingkup jobsheet |
| R-003 | Dependensi belum diperbarui menyeluruh | Rendah | Diterima sementara | Upgrade massal berisiko merusak build; ditinjau ulang pada siklus rilis berikutnya |

---

## AI Challenge & Refactoring Challenge

### 1. AI Prompt Challenge
Dokumentasi disimpan di folder `docs/`:
- `docs/ai-prompt.md`: prompt review keamanan (kode sudah disamarkan).
- `docs/ai-output.md`: temuan awal dari AI.
- `docs/ai-verification.md`: checklist verifikasi 6 poin.

### 2. Tabel Temuan AI vs Keputusan Final

| Temuan/Usulan AI | Keputusan Final | Alasan Teknis & Verifikasi |
|---|---|---|
| Token disimpan tidak aman | Ditolak | Setelah dicek di `token_store.dart`, token sudah memakai flutter_secure_storage; ini false positive akibat konteks kode yang tidak lengkap |
| Wajib menerapkan certificate pinning | Ditolak | Pinning butuh proses rotasi sertifikat yang belum tersedia; risiko kehilangan akses lebih besar daripada manfaatnya, dicatat sebagai risiko diterima |
| Matikan `allowBackup` dan cleartext traffic | Diterima | Terverifikasi pada manifest; perubahan kecil, risiko regresi rendah |
| Bungkus log dengan `kDebugMode` | Diterima | Terverifikasi lewat grep dan tinjauan kode; sesuai materi jobsheet |

### 3. AI Verification Checklist
- [x] Temuan merujuk kode yang benar-benar ada pada versi saat ini.
- [x] False positive diidentifikasi dan ditolak (klaim token tidak aman).
- [x] False negative dicek lewat grep manual dan tinjauan manifest.
- [x] Rekomendasi sesuai versi paket yang digunakan.
- [x] Perbaikan tidak menimbulkan risiko baru (regresi lulus).
- [x] Tersedia test, bukti reproduksi, atau dokumentasi resmi yang mendukung.

### 4. Refactoring Challenge
Temuan prioritas tinggi yang dipilih: SEC-002 (token/log sensitif tercetak di luar `kDebugMode`).
Perubahan yang dilakukan: logging dibungkus `kDebugMode` dan tidak lagi memuat token; halaman debug dibatasi pada mode debug.
Bukti verifikasi: grep ulang tidak menemukan log token di luar `kDebugMode`, serta `flutter analyze --fatal-infos` dan `flutter test` lulus.

---

## Testing dan Verifikasi

| File Test | Cakupan |
|---|---|
| `test/token_store_test.dart` | Logout menghapus token menggunakan `FakeTokenStore`; token kosong setelah `clear()` |
| `test/auth_push_test.dart` | Uji negatif: respons 401 memicu refresh, refresh gagal membersihkan sesi, pemetaan route murni |

Perintah verifikasi:
```bash
flutter analyze --fatal-infos
flutter test
```
Hasil: tidak ada issue pada analyze dan seluruh test lulus (regresi hardening aman).

> Unit test tidak membuktikan keamanan perangkat. Secure storage diuji manual dengan `adb run-as` pada emulator milik sendiri.

---

## Struktur Deliverable

```
15-week-15-secure-mobile-development/
├── README.md
└── docs/
    ├── threat-model.md
    ├── security-review.md
    ├── risk-register.md
    ├── ai-prompt.md
    ├── ai-output.md
    └── ai-verification.md
```

---

## Error Umum dan Solusinya

| Gejala Error | Penyebab Umum | Solusi yang Diterapkan |
|---|---|---|
| `run-as: package not debuggable` | Build bukan debug | Jalankan `flutter run` (debug) pada emulator sendiri |
| Hasil grep banyak "token/secret" | False positive (nama variabel/dokumentasi) | Verifikasi konteks kode sebelum dimasukkan ke laporan |
| Koneksi gagal setelah cleartext dimatikan | Endpoint masih HTTP | Gunakan HTTPS pada environment yang diuji |
| Stack trace release tidak terbaca | Memakai `--obfuscate` | Simpan folder `build/symbols` untuk symbolicate |
| Build gagal kehabisan memori | Gradle/Dart compiler kekurangan RAM | `flutter clean` lalu atur memori JVM |

---

## Checklist Verifikasi Mandiri

- [x] Threat model berisi minimal 5 aset dan terhubung ke aset nyata.
- [x] Temuan memiliki bukti, dampak, dan langkah reproduksi.
- [x] Minimal 3 perbaikan nyata disertai bukti sebelum/sesudah.
- [x] Token disimpan di secure storage dan dihapus saat logout.
- [x] Tidak ada secret hardcoded atau ter-commit.
- [x] Konfigurasi jaringan dan build release sudah ditinjau.
- [x] Log tidak memuat token atau data pribadi.
- [x] Test (termasuk uji negatif) dan regresi lulus.
- [x] Risk register memuat keputusan menerima risiko beserta alasannya.
- [x] Tidak ada token, kredensial, atau data pribadi pada dokumen.
- [x] Dokumentasi AI Challenge lengkap.

---

## Kesimpulan

- **Keamanan sebagai properti sistem:** keputusan keamanan harus muncul sejak perancangan, tercermin pada kode dan konfigurasi, diuji, lalu didokumentasikan. Pada campus_notify, fondasi seperti secure storage dan arsitektur berlapis dari Week 7 mempermudah hardening.
- **Prioritas berdasarkan risiko:** perbaikan dimulai dari konfigurasi manifest dan kebocoran log yang mudah terjadi dan murah diperbaiki.
- **Pengujian negatif:** alur gagal (401, refresh gagal, logout) diuji, bukan hanya alur sukses.
- **Risiko sisa tetap ada:** tidak ada aplikasi yang 100% aman, sehingga risiko seperti ketiadaan certificate pinning dicatat beserta alasan penerimaannya.

---

## Refleksi

**1. Risiko keamanan apa yang paling berdampak pada aplikasi Anda dan mengapa?**
Pencurian atau kebocoran token sesi (M1/M9), karena token memberi akses ke akun pengguna. Dampaknya tinggi, sehingga token wajib berada di secure storage, tidak boleh tercetak di log, dan harus dihapus saat logout atau refresh gagal.

**2. Kontrol mana yang gagal atau belum ada, dan bagaimana Anda memprioritaskan perbaikannya?**
Kontrol yang belum ada adalah pembatasan backup/cleartext secara eksplisit, redaksi log di luar mode debug, dan obfuscation build release. Prioritas ditentukan dari kombinasi likelihood dan impact serta biaya perbaikan: konfigurasi manifest dan log dikerjakan lebih dulu karena mudah terjadi dan murah diperbaiki, lalu obfuscation.

**3. Bagian mana dari hasil AI yang Anda tolak setelah verifikasi, dan apa alasannya?**
Saya menolak klaim bahwa token disimpan tidak aman karena setelah dicek di `token_store.dart` token sudah memakai flutter_secure_storage (false positive akibat potongan kode yang tidak lengkap). Saya juga menolak kewajiban certificate pinning karena belum ada proses rotasi sertifikat dan risikonya memutus akses pengguna.

**4. Risiko sisa apa yang Anda terima, dan dengan justifikasi apa?**
Tidak adanya certificate pinning (TLS valid sudah dipakai dan pinning tanpa rencana rotasi berisiko operasional), data di memori pada perangkat yang di-root (di luar kemampuan secure storage dan di luar lingkup jobsheet), dan dependensi yang belum diperbarui menyeluruh (menghindari regresi; ditinjau pada rilis berikutnya).
