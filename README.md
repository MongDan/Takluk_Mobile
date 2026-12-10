# Takluk Mobile (RuangKuliah Hub)

Aplikasi Flutter untuk platform EdTech Takluk. Seluruh data katalog, progres
belajar, arsip soal, pembayaran, dan layanan Panam Hub sekarang diambil dari
Backend API Takluk (Hono + Drizzle + PostgreSQL).

## 1. Mengatur URL Backend (satu tempat)

Alamat backend **hanya** diatur di:

```
lib/core/config/app_config.dart
```

Semua endpoint di `lib/core/network/api_endpoints.dart` bersifat relatif
terhadap base URL tersebut, jadi tidak ada endpoint yang perlu diganti satu per
satu.

### Default saat ini (production)

```dart
static const String defaultBaseUrl = 'https://taklukbe-production.up.railway.app';
```

Aplikasi langsung memakai URL production di **semua platform** (termasuk emulator
Android). Fallback `10.0.2.2:3000` **hanya aktif** selama `defaultBaseUrl` masih
menunjuk ke `localhost`/`127.0.0.1`.

### Mode development (backend lokal)

Ubah `defaultBaseUrl` menjadi `http://localhost:3000`, atau lebih aman tanpa
mengubah kode:

```bash
# Android emulator
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:3000

# Desktop / Web / iOS Simulator
flutter run --dart-define=API_BASE_URL=http://localhost:3000

# Perangkat Android fisik (pakai IP LAN komputer)
flutter run --dart-define=API_BASE_URL=http://192.168.1.10:3000
```

### Mengganti URL backend (deploy baru / ganti domain)

Cukup jalankan:

```bash
flutter run --dart-define=API_BASE_URL=https://domain-baru.example
```

atau ubah satu baris `defaultBaseUrl`. Tidak ada perubahan kode lain yang
diperlukan.

## 2. Menjalankan Aplikasi

```bash
flutter pub get
flutter run
```

Swagger API: `https://taklukbe-production.up.railway.app/docs`.

## 3. Akun & OTP

- **Development**: seed backend memakai OTP `123456` (termasuk akun
  `aisyah@takluk.dev`).
- **Production (Railway)**: OTP asli 6 digit dikirim via email — tombol
  **Masuk dengan Akun Demo** tidak berlaku di production, silakan daftar dengan
  email yang bisa menerima OTP (pastikan `RESEND_API_KEY` terpasang di Railway).
- `X-Device-ID` dibuat otomatis dari perangkat dan dikirim pada setiap request
  (Single Device Binding).

## 4. Endpoint yang Terhubung

| Fitur | Endpoint |
| --- | --- |
| Auth | `POST /api/auth/request-otp`, `POST /api/auth/verify-otp` |
| Profil | `GET/PATCH /api/profile/me`, `GET /api/profile/device`, `POST /api/profile/device/reset`, `GET /api/profile/referral` |
| Katalog | `GET /api/courses`, `GET /api/courses/videos`, `GET /api/courses/videos/:id` |
| Video | `GET /api/courses/videos/:id/play` (Signed HLS) |
| Progres | `POST /api/progress/sync`, `GET /api/progress/resume`, `GET /api/progress/bookmarks` |
| Arsip Soal | `GET /api/archives`, `POST /api/archives/:id/evaluate` |
| Pembayaran | `POST /api/payments/qris`, `GET /api/payments/history`, `GET /api/payments/:invoice/status`, `POST /api/payments/webhook` |
| Panam Hub | `GET /api/hub/services`, `POST /api/hub/book` |

Catatan:
- Voucher (`PANAM10`, `UINSUSKA`) divalidasi sepenuhnya oleh backend saat
  invoice QRIS dibuat.
- Tombol **Simulasi Bayar Lunas** memanggil webhook dengan
  `signature_key=mock_signature_test`, yang hanya diterima backend ketika
  `NODE_ENV=development`.
- Harga langganan mengikuti backend: **Rp20.000/bulan**.

## 5. Fitur Lanjutan (Phase 2 & Player VOD)

1. **Pemutar Video HLS & VOD Asli (`player_screen.dart`):**
   - Integrasi `VideoPlayerController` (`video_player`) untuk memutar stream HLS `.m3u8` dari Cloudflare Stream / signed URL.
   - Kontrol pemutar lengkap: slider scrubbing, lompat bab, pintasan mundur/maju 10 detik (`-10s` / `+10s`), serta pengatur kecepatan putar (1.0x, 1.25x, 1.5x, 2.0x).
   - Fallback otomatis ke mode simulasi jika berjalan offline atau belum ada URL stream aktif.
   - Tetap mempertahankan lapisan keamanan: **FLAG_SECURE**, pemblokiran layar saat rekam layar terdeteksi, watermark identitas mengambang acak tiap 4 detik, dan sinkronisasi denyut tonton (heartbeat 30s).

2. **Denah Interaktif Kursi Panam Hub (`hub_seat_map.dart`):**
   - Denah visual Lantai 2 Quiet Study Space Panam Hub:
     - **Zona Meja Fokus (A1-A6, B1-B6)**: Meja colokan, lampu LED, dan partisi privasi.
     - **Booth Kedap Suara (C1-C4)**: Private acoustic booth untuk bimbingan skripsi / ujian online.
     - **Pod Diskusi (D1-D2)**: Sofa meja bundar kelompok (2-4 mahasiswa).
   - Pemilihan kursi interaktif terhubung langsung ke form reservasi (`HubBookingSheet`), otomatis mencatat nomor kursi ke data reservasi.

3. **LaTeX Math Rendering (`takluk_math_view.dart`):**
   - Rendering rumus matematika/kalkulus menggunakan `flutter_math_fork` (`$formula$` inline dan `$$formula$$` block).
   - Diterapkan pada pertanyaan, opsi pilihan ganda, dan pembahasan kuis di `quiz_screen.dart`, serta tab "Catatan & Rumus" di `player_screen.dart`.

4. **Skeleton Shimmer Loading (`takluk_shimmer.dart`):**
   - Animasi shimmer skeleton loading menggunakan palet warna Takluk pada kartu mata kuliah, daftar video, dan banner layanan saat memuat data.

## 6. Struktur Singkat

```
lib/
├── core/
│   ├── config/app_config.dart        # URL backend & konfigurasi global
│   ├── network/                      # Dio client, ApiClient, ApiException, endpoint
│   ├── domain/models/                # Model respons API
│   └── ...
└── features/
    ├── auth/                         # OTP & sesi JWT
    ├── home/                         # Beranda + progres
    ├── explore/                      # Pencarian video
    ├── archive/                      # Bank soal & kuis
    ├── player/                       # Pemutar & heartbeat progres
    ├── payment/                      # QRIS, polling, riwayat
    ├── profile/                      # Profil, perangkat, referral
    ├── bookmark/                     # Materi tersimpan
    └── hub/                          # Panam Academy Hub
```

## 7. Pengujian

```bash
flutter analyze
flutter test
```

`test/api_models_test.dart` memverifikasi pemetaan model terhadap bentuk
respons backend yang sebenarnya (campuran `camelCase` dan `snake_case`).

