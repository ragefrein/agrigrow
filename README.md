# 🌿 AgriGrow - Platform Diagnosis Penyakit Tanaman & Kalender Tanam Cerdas

**AgriGrow** adalah sebuah ekosistem aplikasi pertanian modern yang dirancang untuk mendeteksi penyakit tanaman melalui pemindaian foto berbasis kecerdasan buatan (AI) serta memandu petani dalam mengelola siklus tanam secara terstruktur. Proyek ini terdiri dari dua komponen utama:
1. **Frontend Mobile App** (Flutter) — Aplikasi mobile berbasis Android/iOS yang intuitif bagi petani untuk memindai tanaman, memantau fase pertumbuhan, mencatat aktivitas harian, serta berlangganan premium.
2. **Backend Server API** (Python FastAPI) — Server pusat yang melayani analisis gambar menggunakan Google Gemini API, pemrosesan data Firebase Firestore, dan manajemen pembayaran melalui DOKU Payment Gateway Sandbox.

---

## 🌟 Fitur Utama

### 1. 🔍 Diagnosis Penyakit Tanaman (AI Leaf Scanner)
*   **Deteksi Cepat:** Mengambil foto daun yang sakit menggunakan kamera ponsel dan mengunggahnya ke server.
*   **Analisis Gemini AI:** Server mengevaluasi gambar menggunakan Gemini API (`gemini-2.5-flash` atau `gemini-2.5-flash-lite`) dengan prompt ahli botani/agronomi khusus.
*   **Laporan Diagnosis Mendalam:** Menghasilkan data terstruktur berupa:
    *   Nama Tanaman (Nama Umum & Ilmiah)
    *   Kondisi / Nama Penyakit (Visual Diagnosis)
    *   Deskripsi & Penyebab detail penyakit
    *   Protokol Penanganan langkah demi langkah
    *   Zat Aktif kimiawi/organik yang direkomendasikan
    *   Rekomendasi Obat (5 hingga 8 merek dagang terdaftar di Indonesia)

### 2. 📅 Kalender Tanam Cerdas (Smart Crop Calendar)
*   **Fase Tanam Dinamis:** Mendukung tanaman populer: **Padi Sawah**, **Jagung**, **Cabai Merah Besar**, **Kentang**, **Bawang Merah**, dan **Tomat**.
*   **Penyesuaian Elevasi & Musim:** Hari dalam fase pertumbuhan secara otomatis disesuaikan berdasarkan elevasi lahan (MDPL) dan musim saat tanggal penanaman dipilih (Musim Hujan vs Musim Kemarau).
*   **Estimasi Hasil Panen (Yield Projection):** Menghitung proyeksi produktivitas hasil panen (dalam Kg dan Ton) berdasarkan luas lahan ($m^2$) secara real-time.
*   **Instruksi Harian:** Panduan khusus di setiap fase pertumbuhan tanaman (persemaian, vegetatif, pembungaan, hingga panen).

### 3. 📝 Riwayat & Catatan Aktivitas Perawatan Lahan
*   **Firestore Sync:** Semua tanaman yang terdaftar disimpan aman di Firebase Firestore.
*   **Aktivitas Harian:** Petani dapat mencatat setiap kegiatan perawatan lahan (penyemprotan pestisida, pemupukan urea, penyiangan gulma) dengan tanggal tertentu pada masing-masing tanaman.

### 4. 💳 Sistem Berlangganan Premium & Integrasi DOKU
*   **Limit Kuota Scan:** Pengguna gratis memiliki batas kuota 100 scan per minggu, sementara pengguna premium memiliki akses tanpa batas.
*   **Integrasi Pembayaran DOKU:** Proses pembayaran mudah dan aman dengan DOKU Checkout (Sandbox). Menyediakan pilihan paket:
    *   **Bulanan:** Rp 15.000 (30 hari)
    *   **Tahunan:** Rp 150.000 (365 hari)
*   **Webhook Callback & Polling:** Server memproses notifikasi pembayaran sukses dari DOKU secara otomatis untuk meningkatkan status akun pengguna menjadi premium. Aplikasi mobile juga mendukung verifikasi pembayaran instan melalui pooling status pesanan.

### 5. 🔐 Autentikasi Keamanan Pengguna
*   **Firebase Authentication:** Pendaftaran, masuk, verifikasi email, dan pemulihan kata sandi yang aman.
*   **Profil Pengguna:** Manajemen nama profil dan pelacakan masa aktif langganan langsung dari layar profil.

---

## 📂 Struktur Proyek

```text
agrigrow/
├── .gitignore                   # Konfigurasi Gitignore global komprehensif
├── api.env.example              # Template variabel lingkungan untuk Flutter
├── firebase.json                # Konfigurasi Firebase hosting/rules
├── pubspec.yaml                 # Dependensi proyek Flutter
├── lib/                         # Kode Sumber Aplikasi Flutter (Frontend)
│   ├── main.dart                # Titik masuk aplikasi & pembungkus autentikasi
│   ├── firebase_options.dart    # Konfigurasi auto-generated dari Firebase CLI
│   ├── theme/                   # Tema warna & komponen visual (Material 3)
│   ├── services/                # Penghubung API & Firebase
│   │   ├── api_service.dart     # Service komunikasi ke backend FastAPI (scan, plants, payment)
│   │   ├── auth_service.dart    # Service untuk Firebase Auth token & login
│   │   ├── news_service.dart    # Service untuk memuat artikel berita pertanian
│   │   └── openai_service.dart  # Service pendukung AI (jika diperlukan)
│   └── screens/                 # Layar Tampilan Aplikasi (UI)
│       ├── main_screen.dart     # Navigasi utama (Dashboard, Scan, History, Profile)
│       ├── home_page.dart       # Dashboard utama, ringkasan cuaca, artikel berita
│       ├── camera_page.dart     # Fitur kamera untuk pemindaian penyakit daun
│       ├── plant_detail.dart    # Detail diagnosis penyakit, grafik timeline & log aktivitas
│       ├── plant_history_page.dart # Daftar tanaman yang pernah dipindai/didaftar
│       ├── login_screen.dart    # Layar masuk pengguna
│       ├── register_screen.dart # Layar pendaftaran akun baru
│       ├── profile_page.dart    # Detail akun, status paket & tombol keluar
│       └── paywall_screen.dart  # Antarmuka pembelian paket premium
│
└── backend/                     # Kode Sumber Server FastAPI (Backend)
    ├── .dockerignore            # File yang diabaikan saat build Docker
    ├── .env.example             # Template variabel lingkungan untuk Server
    ├── Dockerfile               # Konfigurasi containerization Docker
    ├── main.py                  # Server FastAPI (Route scan, users, plants, payments)
    ├── firebase_config.py       # Inisialisasi Firebase Admin SDK admin
    ├── serviceAccountKey.json   # Kunci privat kredensial Firebase Admin SDK (DIABAIKAN)
    ├── requirements.txt         # Dependensi Python backend
    └── AgriGrow_Postman_Collection.json # Kumpulan API request untuk pengujian Postman
```

---

## 🛠️ Langkah Instalasi & Konfigurasi

### A. Persyaratan Awal (Prerequisites)
Pastikan komputer Anda sudah terinstal tools berikut:
*   [Flutter SDK](https://docs.flutter.dev/get-started/install) (versi terbaru, minimal v3.19.0+)
*   [Python 3.10+](https://www.python.org/downloads/)
*   [Git](https://git-scm.com/)
*   Akun di [Firebase Console](https://console.firebase.google.com/)
*   Kunci API [Google AI Studio (Gemini)](https://aistudio.google.com/)
*   Akun Sandbox [DOKU Merchant](https://joker.doku.com/) (opsional untuk testing pembayaran)

---

### B. Konfigurasi Backend Server (`/backend`)

1.  **Masuk ke direktori backend:**
    ```bash
    cd backend
    ```

2.  **Buat Virtual Environment Python:**
    ```bash
    python -m venv env
    ```
    *   **Aktifkan di Windows (PowerShell):**
        ```powershell
        .\env\Scripts\Activate.ps1
        ```
    *   **Aktifkan di macOS/Linux:**
        ```bash
        source env/bin/activate
        ```

3.  **Instal Dependensi:**
    ```bash
    pip install -r requirements.txt
    ```

4.  **Siapkan Firebase Admin SDK:**
    *   Buka [Firebase Console](https://console.firebase.google.com/) -> Proyek Anda -> **Project Settings** -> **Service Accounts**.
    *   Klik **Generate New Private Key**.
    *   Simpan file tersebut dengan nama **`serviceAccountKey.json`** di dalam folder `backend/`.
    *   *(File ini secara otomatis diabaikan oleh Git guna menjaga keamanan kredensial).*

5.  **Konfigurasi Variabel Lingkungan (.env):**
    *   Salin file `.env.example` menjadi `.env`:
        ```bash
        cp .env.example .env
        ```
    *   Buka file `.env` dan lengkapi nilai-nilainya:
        ```ini
        GEMINI_API_KEY=AIzaSyB2T65JF... # Kunci API Google Gemini Anda
        GEMINI_MODEL=gemini-2.5-flash-lite
        FIREBASE_API_KEY=AIzaSyA...     # Web API Key Firebase Anda (untuk helper login)
        
        # DOKU Sandbox Credentials
        DOKU_CLIENT_ID=BRN-...
        DOKU_SECRET_KEY=SK-...
        DOKU_BASE_URL=https://api-sandbox.doku.com
        DOKU_NOTIFY_URL=https://<id-ngrok-anda>.ngrok-free.app # Ubah dengan URL publik ngrok Anda
        ```

6.  **Ekspos Server Lokal dengan Ngrok (Untuk Uji Webhook DOKU):**
    Karena pembayaran DOKU mengirimkan notifikasi status transaksi melalui webhook (post callback) dari luar, Anda harus menggunakan ngrok untuk mengekspos port backend lokal Anda:
    ```bash
    ngrok http 8000
    ```
    Salin URL `https://...ngrok-free.app` yang dihasilkan dan tempelkan pada nilai `DOKU_NOTIFY_URL` di file `.env` server Anda.

7.  **Jalankan Server Backend:**
    ```bash
    uvicorn main:app --reload
    ```
    Server akan berjalan di `http://127.0.0.1:8000`. Anda dapat mengakses dokumentasi interaktif Swagger API di `http://127.0.0.1:8000/docs`.

---

### C. Konfigurasi Frontend Mobile App (`/`)

1.  **Kembali ke direktori utama proyek:**
    ```bash
    cd ..
    ```

2.  **Konfigurasi Firebase untuk Flutter:**
    *   **Catatan Keamanan:** File `lib/firebase_options.dart` beserta file credential bawaan Android/iOS sengaja kami abaikan dari pelacakan Git (`.gitignore`) untuk menghindari kebocoran API Key.
    *   Silakan hubungkan proyek Flutter ini dengan proyek Firebase Anda sendiri menggunakan [FlutterFire CLI](https://firebase.google.com/docs/flutter/setup):
        ```bash
        flutterfire configure
        ```
    *   Perintah ini akan secara otomatis memperbarui file `/android/app/google-services.json`, `/ios/Runner/GoogleService-Info.plist` serta menghasilkan berkas lokal **`lib/firebase_options.dart`** yang diperlukan agar aplikasi dapat berjalan.

3.  **Konfigurasi Variabel Lingkungan (`api.env`):**
    *   Salin file `api.env.example` menjadi `api.env`:
        ```bash
        cp api.env.example api.env
        ```
    *   Buka file `api.env` dan sesuaikan nilainya:
        ```ini
        NEWS_API=your_news_api_key_here          # Kunci API dari newsapi.org (untuk berita tani)
        BACKEND_URL=http://10.0.2.2:8000        # Gunakan 10.0.2.2 untuk Android Emulator, atau URL publik server backend Anda
        appleApi=appl_api_key_here
        googleApi=goog_SnmaJyXV...
        ```

4.  **Unduh Dependensi Flutter:**
    ```bash
    flutter pub get
    ```

5.  **Jalankan Aplikasi Mobile:**
    *   Pastikan emulator atau perangkat fisik Android/iOS Anda sudah terhubung.
    *   Jalankan perintah:
        ```bash
        flutter run
        ```

---

## 🌐 Dokumentasi API Endpoint Utama

### 🔐 Autentikasi & Pengguna
| Endpoint | Method | Keterangan | Proteksi Token |
| :--- | :--- | :--- | :--- |
| `/auth/register` | `POST` | Mendaftarkan pengguna baru dengan email dan sandi. | 🔓 Bebas |
| `/auth/login` | `POST` | Menukarkan email dan sandi dengan Firebase ID Token. | 🔓 Bebas |
| `/auth/verify` | `POST` | Memverifikasi kredensial token pengguna saat ini. | 🔐 Bearer Token |
| `/user/status` | `GET` | Memperoleh status paket premium, limit scan, nama lengkap, dll. | 🔐 Bearer Token |
| `/user/update-profile`| `POST` | Memperbarui nama lengkap pengguna saat ini. | 🔐 Bearer Token |

### 🔍 Pemindaian & Diagnosis
| Endpoint | Method | Keterangan | Proteksi Token |
| :--- | :--- | :--- | :--- |
| `/scan/check-limit` | `POST` | Memeriksa apakah pengguna berhak melakukan pemindaian. | 🔐 Bearer Token |
| `/scan/analyze` | `POST` | Mengunggah gambar daun untuk dianalisis oleh Gemini AI. | 🔐 Bearer Token |

### 🌾 Manajemen Kalender Tanam
| Endpoint | Method | Keterangan | Proteksi Token |
| :--- | :--- | :--- | :--- |
| `/plants` | `POST` | Membuat kalender tanam baru (Padi, Jagung, Cabai, dll). | 🔐 Bearer Token |
| `/plants/{plant_id}` | `PATCH`| Memperbarui informasi lahan, petani, atau tanggal tanam. | 🔐 Bearer Token |
| `/plants/{plant_id}` | `DELETE`| Menghapus data kalender tanaman secara permanen beserta log. | 🔐 Bearer Token |
| `/plants/{plant_id}/activity_logs` | `POST` | Menambahkan catatan aktivitas perawatan harian tanaman. | 🔐 Bearer Token |

### 💳 Pembayaran & Langganan (DOKU)
| Endpoint | Method | Keterangan | Proteksi Token |
| :--- | :--- | :--- | :--- |
| `/payment/create` | `POST` | Membuat invoice baru & menghasilkan URL Checkout DOKU. | 🔐 Bearer Token |
| `/payment/verify/{order_id}` | `GET` | Memeriksa status transaksi pembayaran ke DOKU (polling). | 🔐 Bearer Token |
| `/payment/notify` | `POST` | **Webhook** dari DOKU untuk notifikasi status pembayaran sukses. | 🔓 Bebas (DOKU IP) |

---

## 🔒 Catatan Keamanan Git (Git Security Notice)

Untuk memastikan kredensial berharga Anda aman dari pencurian kode di repository publik:
1.  **Jangan pernah menghapus atau mengubah aturan `.gitignore`** yang mengabaikan file rahasia `.env`, `api.env`, `serviceAccountKey.json`, dan `lib/firebase_options.dart`.
2.  Gunakan template contoh `api.env.example` dan `.env.example` saat berkolaborasi dengan pengembang lain di GitHub/Lab. Kredensial asli hanya diisi secara lokal pada masing-masing perangkat pengembang.
3.  Pastikan berkas konfigurasi build seperti `/android/app/google-services.json`, `/ios/Runner/GoogleService-Info.plist`, dan `/lib/firebase_options.dart` tidak ter-commit ke repositori Anda. Belajarlah untuk meregenerasi file tersebut secara lokal melalui FlutterFire CLI.

---

## 📄 Lisensi

Proyek **AgriGrow** dirilis di bawah lisensi milik pengembang. Distribusi ulang atau penggunaan komersial harus seizin pemilik proyek utama.

*Dibuat dengan dedikasi penuh untuk masa depan ketahanan pangan dan digitalisasi sektor pertanian Indonesia.* 🇮🇩🌱
