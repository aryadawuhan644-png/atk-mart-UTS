# ATK Mart - Production Deployment

## Arsitektur
- VPS 1: Nginx Load Balancer + HTTPS.
- VPS 2: Laravel API 1, MySQL, RabbitMQ, NFS Server, workers.
- VPS 3: Laravel API 2, NFS Client.
- OS: Ubuntu Server 24.04 LTS.

## Firewall

### VPS 1 - Public Load Balancer
- TCP 22: SSH.
- TCP 80: HTTP dan ACME challenge.
- TCP 443: HTTPS.

### VPS 2 - API, Database, RabbitMQ, NFS
- TCP 22: SSH.
- TCP 8080: hanya dari IP privat VPS 1.
- TCP 3306: hanya dari IP privat VPS 3.
- TCP 5672: hanya dari IP privat VPS 3.
- TCP 2049: hanya dari IP privat VPS 3.
- Port lainnya tidak dibuka untuk publik.

### VPS 3 - API Node 2
- TCP 22: SSH.
- TCP 8080: hanya dari IP privat VPS 1.
- Koneksi keluar ke VPS 2:
  - TCP 3306 (MySQL).
  - TCP 5672 (RabbitMQ).
  - TCP 2049 (NFS).

Catatan:
- Jangan membuka MySQL, RabbitMQ, atau NFS ke internet publik.
- Izinkan SSH sebelum mengaktifkan UFW.
- Jangan mengaktifkan firewall sebelum aturan SSH dan jaringan privat diverifikasi.

## Urutan Deployment

1. Siapkan Ubuntu dan SSH pada ketiga VPS.
2. Catat IP publik dan IP privat setiap VPS.
3. Atur firewall dan jaringan privat.
4. Pasang Docker Engine dan Docker Compose Plugin pada VPS 2 dan VPS 3.
5. Siapkan NFS Server pada VPS 2.
6. Siapkan NFS Client pada VPS 3.
7. Pastikan shared storage ter-mount dan dapat ditulis.
8. Buat .env.production VPS 2 dan VPS 3.
9. Salin source code dan build image production pada VPS 2.
10. Jalankan migrasi database satu kali dari VPS 2.
11. Jalankan aplikasi dan workers pada VPS 2.
12. Jalankan aplikasi pada VPS 3.
13. Uji API langsung dari jaringan privat.
14. Pasang Nginx Load Balancer pada VPS 1.
15. Arahkan domain ke IP publik VPS 1.
16. Terbitkan sertifikat HTTPS.
17. Uji API melalui domain dan aplikasi Flutter.

## Catatan Operasional
- APP_KEY harus sama pada VPS 2 dan VPS 3.
- APP_URL harus menggunakan domain HTTPS yang sama.
- Database dan RabbitMQ berada di VPS 2.
- Migrasi database hanya dijalankan satu kali.
- Shared storage mencakup storage/app/public dan storage/app/private.
- Backup database dan shared storage harus dijadwalkan.
- Jangan menjalankan production Compose sebelum NFS dan environment siap.

## VPS 1 - HTTPS dan Certbot

1. Arahkan DNS domain ke IP publik VPS 1.
2. Pastikan port TCP 80 dan 443 dapat diakses dari internet.
3. Jalankan:
   sudo bash deploy/setup-vps1.sh DOMAIN_ATK_MART
4. Pastikan halaman HTTP dapat diakses.
5. Terbitkan sertifikat dan aktifkan HTTPS:
   sudo bash deploy/enable-https-vps1.sh DOMAIN_ATK_MART EMAIL_AKTIF
6. Pastikan HTTPS dapat diakses dan sertifikat valid.

Catatan:
- Jangan jalankan aktivasi HTTPS sebelum DNS dan HTTP siap.
- Certbot menggunakan webroot /var/www/certbot.
- Sertifikat perlu diperpanjang otomatis; periksa dengan:
  sudo certbot renew --dry-run
- Jangan menghapus sertifikat atau private key Let's Encrypt.

## Backup dan Pemulihan

- Backup database MySQL dan seluruh `/srv/atk-mart/storage-app` (`public` & `private`) menggunakan `deploy/backup-vps2.sh` ke remote terenkripsi `gdrive-crypt:atk-mart-backups`.
- Arsip database, storage, dan manifest SHA-256 divalidasi sebelum upload dan diverifikasi ukuran pasca-upload.
- Retensi lokal (>7 hari, min. 3 set) dan remote (>14 hari, min. 3 set) hanya berjalan setelah upload & verifikasi berhasil.
- Uji pemulihan menggunakan `deploy/restore-vps2.sh` ke database dan direktori uji terpisah sebelum dianggap memiliki backup yang valid.
- Rotasi/reautentikasi OAuth Google wajib dilakukan sebelum menyimpan backup data produksi asli.
- Laravel Scheduler (`model:prune` Outbox & ProcessedEvent) berjalan otomatis via service container `scheduler` (`php artisan schedule:work`) pada `docker-compose.prod.vps2.yml`.
- Jadwalkan cron backup harian di VPS 2 (zona waktu `Asia/Jakarta`, 02.00 WIB):
  - `0 2 * * * /usr/bin/env bash /srv/atk-mart/backend/deploy/backup-vps2.sh >> /var/log/atk-mart-backup.log 2>&1`
- Lihat panduan lengkap di `deploy/BACKUP_RESTORE.md`.
- Jangan mengandalkan volume Docker sebagai satu-satunya backup.

## Bagian yang Masih Menunggu Verifikasi VPS

Item berikut hanya dapat diverifikasi setelah ketiga VPS Ubuntu 24.04 LTS dan domain produksi tersedia:
- Konektivitas jaringan privat antar-VPS (`VPS 1 -> VPS 2/3 :8080`, `VPS 3 -> VPS 2 :3306/:5672/:2049`) dan aturan UFW.
- Mount dan permission NFS `/srv/atk-mart/storage-app` (UID/GID `33:33`) antara VPS 2 dan VPS 3.
- Build image Docker produksi (`Dockerfile.prod`, `Dockerfile.nginx.prod`) dan start stack Compose di VPS 2 & VPS 3.
- Penerbitan sertifikat HTTPS Let's Encrypt (`enable-https-vps1.sh`) dan uji `certbot renew --dry-run` di VPS 1.
- Graceful shutdown `SIGTERM` (`docker stop`) worker RabbitMQ di container Linux.
- Rotasi OAuth Google, eksekusi `backup-vps2.sh` & `restore-vps2.sh` mode `docker`, serta verifikasi cron pada VPS 2.
- Build rilis Flutter Android menggunakan keystore produksi dan `--dart-define=API_BASE_URL=https://<domain>/api`.
