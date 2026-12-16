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
- [ ] Login dan autentikasi berhasil.
- [ ] Upload dan akses gambar berhasil.
- [ ] Upload bukti pembayaran berhasil.
- [ ] RabbitMQ dan Outbox berjalan.
- [ ] Checkout dan idempotency diuji.
- [ ] Aplikasi Flutter berhasil menggunakan domain HTTPS.
- [ ] Backup dan pemulihan diuji.
