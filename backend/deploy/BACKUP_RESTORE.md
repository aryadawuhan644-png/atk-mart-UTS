# ATK Mart — Panduan Backup Terenkripsi & Pemulihan Data (VPS 2)

Dokumen ini menjelaskan prosedur operasional backup otomatis ke Google Drive terenkripsi (`gdrive-crypt`), verifikasi integritas arsip, kebijakan retensi, dan pemulihan data yang aman untuk VPS 2 ATK Mart.

---

## 1. Keamanan Kredensial & Rotasi OAuth

> **PENTING (Risiko Keamanan Terbuka):** Token OAuth Google sebelumnya sempat terekspos. Sebelum menyimpan backup data produksi asli ke Google Drive, lakukan **rotasi/reautentikasi OAuth Google** terlebih dahulu pada VPS 2:
> 1. Cabut akses token lama pada halaman *Google Account -> Security -> Third-party apps with account access*.
> 2. Buat ulang konfigurasi remote `gdrive` (Google Drive) dan `gdrive-crypt` (membungkus folder `gdrive:ATK-Mart-Backup`) secara interaktif di VPS 2 menggunakan `rclone config` (jangan menyalin token lama).
> 3. Lindungi file konfigurasi rclone dengan permission ketat:
>    ```bash
>    chmod 600 ~/.config/rclone/rclone.conf
>    ```
> 4. Jangan pernah menyimpan `rclone.conf`, password crypt, salt, atau file `.sql.gz`/`.tar.gz` ke repository Git.

---

## 2. Arsitektur Backup

Script [backup-vps2.sh](backup-vps2.sh) mencadangkan dua komponen kritis VPS 2 secara konsisten:

1. **Database MySQL 8.4** (`database-YYYYMMDD-HHMMSS.sql.gz`):
   - Menggunakan `mysqldump --single-transaction --quick --no-tablespaces --routines --triggers --events --hex-blob --set-gtid-purged=OFF`.
   - Divalidasi sebelum upload: ukuran > 0, `gzip -t`, header `MySQL dump`, dan footer `-- Dump completed`.
2. **Shared Storage NFS** (`storage-YYYYMMDD-HHMMSS.tar.gz`):
   - Mengarsipkan seluruh `/srv/atk-mart/storage-app` (mencakup `public/` dan `private/`, termasuk bukti pembayaran & gambar produk).
   - Divalidasi sebelum upload: ukuran > 0, `gzip -t`, dan `tar -tzf` memiliki entri valid.
3. **Manifest Checksum** (`manifest-YYYYMMDD-HHMMSS.sha256`):
   - Menyimpan hash SHA-256 kedua arsip dan diverifikasi dengan `sha256sum -c` sebelum upload.

### Verifikasi Upload & Retensi Aman
- Script menolak remote non-`crypt` secara default (`rclone listremotes --long` wajib bertipe `crypt`).
- Setiap file yang diunggah ke `gdrive-crypt:atk-mart-backups` diverifikasi keberadaannya dan kecocokan ukuran byte melalui `rclone lsl`.
- Jika upload atau verifikasi pasca-upload gagal, script langsung keluar dengan status error **tanpa menghapus backup lokal maupun backup lama**.
- Kebijakan retensi default:
  - **Lokal (`/var/backups/atk-mart`):** hapus backup > `7` hari, **selalu pertahankan minimal `3` set terbaru** + backup yang baru saja dibuat.
  - **Remote (`gdrive-crypt:atk-mart-backups`):** hapus backup > `14` hari, **selalu pertahankan minimal `3` set terbaru** + backup yang baru saja diunggah.

---

## 3. Menjalankan & Menjadwalkan Backup di VPS 2

### Uji Manual
```bash
cd /srv/atk-mart/backend
sudo bash deploy/backup-vps2.sh
```

### Penjadwalan Cron Harian (02:00 WIB)
Pastikan zona waktu VPS 2 menggunakan `Asia/Jakarta` agar jadwal cron tepat pukul 02.00 WIB:
```bash
sudo timedatectl set-timezone Asia/Jakarta
```
Tambahkan pada `sudo crontab -e`:
```cron
0 2 * * * /usr/bin/env bash /srv/atk-mart/backend/deploy/backup-vps2.sh >> /var/log/atk-mart-backup.log 2>&1
```

Pastikan log backup hanya dapat dibaca root:
```bash
sudo touch /var/log/atk-mart-backup.log
sudo chmod 600 /var/log/atk-mart-backup.log
```

---

## 4. Verifikasi Backup Berkala

1. Periksa daftar file terenkripsi di remote:
   ```bash
   rclone lsl gdrive-crypt:atk-mart-backups
   ```
2. Pastikan untuk setiap timestamp terbaru tersedia 3 file lengkap:
   - `database-YYYYMMDD-HHMMSS.sql.gz`
   - `storage-YYYYMMDD-HHMMSS.tar.gz`
   - `manifest-YYYYMMDD-HHMMSS.sha256`
3. Lakukan uji restore berkala (minimal sebulan sekali) ke database dan direktori uji terpisah menggunakan [restore-vps2.sh](restore-vps2.sh).

---

## 5. Prosedur Pemulihan Data yang Aman (`restore-vps2.sh`)

> **ATURAN KESELAMATAN:** Jangan pernah menjalankan restore langsung menimpa database produksi aktif sebelum memvalidasi hasil restore pada database & direktori pengujian terpisah.

### A. Simulasi / Verifikasi Restore dari `gdrive-crypt` (Direkomendasikan)
```bash
cd /srv/atk-mart/backend
sudo bash deploy/restore-vps2.sh \
  --from-remote \
  --timestamp 20261216-020000 \
  --target-db atk_mart_restore_test \
  --target-storage-dir /tmp/atk-mart-restore-test
```

### B. Restore dari Backup Lokal
```bash
cd /srv/atk-mart/backend
sudo bash deploy/restore-vps2.sh \
  --backup-dir /var/backups/atk-mart \
  --timestamp 20261216-020000 \
  --target-db atk_mart_restore_test \
  --target-storage-dir /tmp/atk-mart-restore-test
```

### C. Pengaman Bawaan `restore-vps2.sh`
- **Menolak otomatis** target database sistem (`mysql`, `information_schema`, `performance_schema`, `sys`) dan database aktif (`MYSQL_DATABASE`/`DB_DATABASE` dari `.env.production`/`.env`, `atk_mart`, `atk_mart_prod`, `atk_mart_production`).
- **Menolak otomatis** ekstraksi ke `/srv/atk-mart/storage-app` atau direktori yang tidak kosong.
- **Wajib verifikasi SHA-256**, `gzip -t`, footer `-- Dump completed`, dan `tar -tzf` sebelum menyentuh target.

### D. Prosedur Pemulihan Darurat ke Produksi (Setelah Uji Restore Lolos)
1. Aktifkan mode maintenance / hentikan sementara container API & worker pada VPS 2 dan VPS 3 agar tidak ada write baru.
2. Buat snapshot/backup darurat kondisi saat ini terlebih dahulu.
3. Jalankan restore ke database baru terverifikasi, cocokkan jumlah tabel dan baris kritikal (`users`, `products`, `orders`, `payments`, `domain_event_outbox`), lalu lakukan cutover terkendali (atau gunakan flag break-glass `--allow-active-db --confirm-database="<nama_db>"` hanya setelah backup darurat dibuat).
4. Salin storage hasil ekstraksi yang sudah diverifikasi ke `/srv/atk-mart/storage-app` dan pastikan kepemilikan UID/GID `33:33` (`www-data`):
   ```bash
   sudo chown -R 33:33 /srv/atk-mart/storage-app
   sudo chmod 2775 /srv/atk-mart/storage-app /srv/atk-mart/storage-app/public /srv/atk-mart/storage-app/private
   ```
5. Jalankan kembali container API & worker, lalu verifikasi `/api/health`, login, gambar produk, dan bukti pembayaran private.
