# ATK Mart — Panduan & Pemetaan Environment Production (3 VPS)

Dokumen ini memetakan variabel environment aktual di repository dan perbedaannya antar **VPS 1**, **VPS 2**, dan **VPS 3** sesuai pedoman arsitektur UAS Sistem Terdistribusi & PAPB 2026.

---

## 1. Peran Server & Sumber Konfigurasi

| Server | IP Publik | IP Private | Komponen | Sumber Konfigurasi |
| :--- | :--- | :--- | :--- | :--- |
| **VPS 1** | `80.43.2.24` | `10.0.181.33` | Nginx Load Balancer + SSL (`atkmart.cloud`) | `/etc/nginx/sites-available/atk-mart` *(tidak memakai `.env` Laravel)* |
| **VPS 2** | `80.43.2.23` | `10.0.181.32` | Laravel API 1, Nginx, MySQL Primary, RabbitMQ, Workers (`outbox`, `notifications`, `audit`, `fcm-deliveries`), `scheduler`, NFS Server, Backup `rclone` | `/srv/atk-mart/.env.production` + `docker-compose.prod.vps2.yml` |
| **VPS 3** | `202.10.41.173` | **MENUNGGU_VPS3_SIAP** | Laravel API 2, Nginx, NFS Client *(dan MySQL Replica bila diaktifkan)* | `/srv/atk-mart/.env.production` + `docker-compose.prod.vps3.yml` |

---

## 2. Pemetaan Variabel yang WAJIB Sama vs Berbeda antara VPS 2 dan VPS 3

### A. Wajib Identik di VPS 2 dan VPS 3
| Variabel | Alasan Konsistensi |
| :--- | :--- |
| `APP_KEY` | Enkripsi cookie, session, dan `quote_token` HMAC checkout agar valid di kedua backend saat Load Balancer VPS 1 melakukan round-robin/failover. |
| `APP_URL=https://atkmart.cloud` | Menghasilkan URL aset/gambar HTTPS yang sama dari kedua node. |
| `TRUSTED_PROXIES` | Mengenali header `X-Forwarded-Proto` & `X-Forwarded-For` dari IP private VPS 1 (`10.0.181.33`). |
| `JWT_SECRET`, `JWT_TTL`, `JWT_REFRESH_TTL`, `JWT_BLACKLIST_ENABLED` | **Wajib sama persis** agar JWT yang diterbitkan VPS 2 diterima VPS 3 dan sebaliknya. |
| `CACHE_STORE=database`, `SESSION_DRIVER=database`, `QUEUE_CONNECTION=database` | Menjamin JWT blacklist (`php-open-source-saver/jwt-auth` memakai cache driver), session admin web, dan antrean tetap tersinkron di kedua VPS. |
| `SESSION_DOMAIN=atkmart.cloud`, `SESSION_SECURE_COOKIE=true` | Cookie admin web hanya dikirim melalui HTTPS pada domain produksi. |
| `TOKEN_STATIS_*` *(dikosongkan)* | Menonaktifkan fallback token statis demo di production. |
| `GOOGLE_CLIENT_ID`, `PAYMENT_QRIS_*`, `RAJAONGKIR_*`, `FIREBASE_*` | Menjamin login Google, Midtrans QRIS/VA/webhook, RajaOngkir, dan FCM identik di kedua node. |
| `DB_DATABASE`, `DB_USERNAME`, `DB_PASSWORD`, `RABBITMQ_USER`, `RABBITMQ_PASSWORD`, `RABBITMQ_VHOST` | Kredensial koneksi aplikasi ke database dan RabbitMQ terpusat. |

### B. Berbeda per Node (VPS 2 vs VPS 3)
| Variabel | Nilai pada VPS 2 | Nilai pada VPS 3 | Status |
| :--- | :--- | :--- | :---: |
| `VPS2_PRIVATE_IP` | `10.0.181.32` | *(tidak dipakai di Compose VPS 3)* | Siap |
| `VPS3_PRIVATE_IP` | *(tidak dipakai di Compose VPS 2)* | **`<IP_PRIVATE_VPS3>`** | **MENUNGGU_VPS3_SIAP** |
| `DB_HOST` | `mysql` *(container lokal VPS 2)* | `10.0.181.32` *(Primary VPS 2; lihat catatan #3)* | Bergantung Private Network |
| `RABBITMQ_HOST` | `rabbitmq` *(container lokal VPS 2)* | `10.0.181.32` *(RabbitMQ di VPS 2)* | Bergantung Private Network |
| `MYSQL_ROOT_PASSWORD`, `MYSQL_DATABASE`, `MYSQL_USER`, `MYSQL_PASSWORD`, `RABBITMQ_DEFAULT_*` | Wajib diisi (dipakai service `mysql` & `rabbitmq`) | Tidak diperlukan oleh `docker-compose.prod.vps3.yml` | Siap |

---

## 3. Temuan Audit & Mismatch terhadap Arsitektur Target

1. **MySQL Primary–Replica (`VPS2` Write / `VPS3` Read) Belum Terkonfigurasi di Kode & Compose:**
   - `backend/config/database.php` saat ini hanya mendefinisikan `host => env('DB_HOST')` tunggal (belum ada array `'read'` & `'write'` terpisah).
   - `backend/docker-compose.prod.vps3.yml` saat ini hanya menjalankan `app` + `nginx` (belum ada service MySQL Replica).
   - **Implikasi:** Sebelum replikasi MySQL ditambahkan, VPS 3 mengarah langsung ke Primary `DB_HOST=10.0.181.32` (VPS 2). Jika nanti MySQL Replica dipasang di VPS 3, `config/database.php` perlu disesuaikan dengan pemisahan `'write'` (IP private VPS 2) dan `'read'` (container replica lokal VPS 3 + `'sticky' => true`).
2. **Cache & JWT Blacklist di Lintas Node:**
   - Karena tidak ada service Redis di Compose production, `CACHE_STORE=database` wajib dipakai (bukan `file` atau `array`) agar token JWT yang di-logout/blacklisted di VPS 2 langsung ditolak juga oleh VPS 3.
3. **Storage & NFS:**
   - Kedua VPS me-mount `/srv/atk-mart/storage-app` (`public` & `private`) ke `/var/www/html/storage/app` dengan kepemilikan UID/GID `33:33` (`www-data`), sehingga gambar produk, bukti pembayaran, dan file service account Firebase (`FIREBASE_CREDENTIALS_PATH`) otomatis terbaca identik di kedua node.

---

## 4. Daftar Item yang Masih Menunggu VPS 3 Siap (`202.10.41.173`)

1. Mendapatkan **IP Private VPS 3** yang terhubung lancar dengan VPS 1 (`10.0.181.33`) dan VPS 2 (`10.0.181.32`).
2. Mengisi `VPS3_PRIVATE_IP` pada `/srv/atk-mart/.env.production` di VPS 3.
3. Mengisi IP Private VPS 3 pada:
   - `backend/deploy/nfs-vps2.sh` (export NFS `/srv/atk-mart/storage-app` & izin UFW port `2049`).
   - Upstream `atk_mart_backend` pada Nginx VPS 1 (`/etc/nginx/sites-available/atk-mart`).
   - Aturan firewall UFW VPS 2 untuk mengizinkan VPS 3 mengakses port `3306` (MySQL) dan `5672` (RabbitMQ).
4. Verifikasi `curl -i http://<IP_PRIVATE_VPS3>:8080/api/health` dari VPS 1 dan write-test NFS antara VPS 2 <-> VPS 3.
