# ATK Mart - Deployment Checklist

## Sebelum Deployment
- [ ] VPS 1, VPS 2, VPS 3 tersedia.
- [ ] Ubuntu Server 24.04 terpasang.
- [ ] IP publik dan privat dicatat.
- [ ] Domain diarahkan ke VPS 1.
- [ ] SSH key dan firewall dikonfigurasi.
- [ ] Docker dan Compose terpasang di VPS 2 dan VPS 3.
- [ ] File .env.production dibuat secara terpisah di VPS 2 dan VPS 3.
- [ ] APP_KEY sama pada kedua VPS.
- [ ] Kredensial database dan RabbitMQ sesuai.
- [ ] TOKEN_STATIS_* kosong untuk production.

## VPS 2
- [ ] NFS Server aktif.
- [ ] Shared storage tersedia dan permission UID/GID 33 benar.
- [ ] MySQL dan RabbitMQ sehat.
- [ ] Database di-backup sebelum migrasi.
- [ ] Migrasi dijalankan satu kali.
- [ ] API dan seluruh worker berjalan.

## VPS 3
- [ ] NFS Client ter-mount.
- [ ] Image API dan Nginx tersedia.
- [ ] Koneksi ke MySQL dan RabbitMQ VPS 2 berhasil.
- [ ] API node kedua berjalan.

## VPS 1
- [ ] Nginx Load Balancer berjalan.
- [ ] HTTP dapat diakses.
- [ ] Sertifikat Certbot berhasil diterbitkan.
- [ ] HTTPS aktif.
- [ ] Kedua backend dapat dijangkau melalui Load Balancer.

## Pengujian Akhir
- [ ] Endpoint API produk berhasil.
- [ ] Login dan autentikasi Sanctum berhasil (`TOKEN_STATIS_*` kosong).
- [ ] Upload dan akses gambar publik (`/storage/...`) berhasil.
- [ ] Upload dan akses bukti pembayaran private berhasil.
- [ ] RabbitMQ, Outbox, retry/DLQ, dan graceful shutdown (`SIGTERM`) berjalan di Linux VPS 2.
- [ ] Cron `schedule:run` (`model:prune`) dan cron `backup-vps2.sh` aktif di VPS 2.
- [ ] OAuth Google dirotasi/reautentikasi ulang dan remote `gdrive-crypt` terverifikasi di VPS 2.
- [ ] Backup (`backup-vps2.sh`) dan uji pemulihan (`restore-vps2.sh --from-remote`) mode `docker` berhasil ke DB & direktori uji terpisah.
- [ ] Checkout dan idempotency diuji.
- [ ] Build rilis Flutter memakai keystore produksi (bukan debug) dan `--dart-define=API_BASE_URL=https://<domain>/api`.
- [ ] Aplikasi Flutter berhasil menggunakan domain HTTPS.

## Item yang Masih Menunggu Verifikasi VPS (Pre-Production)
- [ ] Provisioning 3 VPS Ubuntu 24.04 LTS + jaringan privat + firewall UFW.
- [ ] Build & start Docker image produksi (`Dockerfile.prod`, `Dockerfile.nginx.prod`) di VPS 2 & VPS 3.
- [ ] Setup NFS server/client VPS 2 <-> VPS 3.
- [ ] Setup Nginx Load Balancer + penerbitan sertifikat Certbot HTTPS di VPS 1.
- [ ] Rotasi OAuth Google + uji backup/restore mode `docker` + cron di VPS 2.
- [ ] Provisioning release keystore Android & build APK/AAB produksi.
