<?php

namespace App\OpenApi;

use OpenApi\Attributes as OA;

class MiscApiPaths
{
    #[OA\Get(path: '/api/kurir', summary: 'Daftar kurir, wilayah, dan tarif pengiriman', tags: ['Alamat & Pengiriman'], responses: [new OA\Response(response: 200, description: 'Sukses')])]
    public function kurir(): void {}

    #[OA\Get(path: '/api/store-location', summary: 'Lokasi titik koordinat dan batas jarak pengiriman toko', tags: ['Alamat & Pengiriman'], responses: [new OA\Response(response: 200, description: 'Sukses')])]
    public function storeLocation(): void {}

    #[OA\Get(path: '/api/ongkir/destination', summary: 'Cari tujuan pengiriman RajaOngkir', tags: ['Alamat & Pengiriman'], parameters: [new OA\Parameter(name: 'search', in: 'query', required: true, schema: new OA\Schema(type: 'string'))], responses: [new OA\Response(response: 200, description: 'Sukses')])]
    public function ongkirDestination(): void {}

    #[OA\Post(path: '/api/ongkir/calculate', summary: 'Hitung ongkos kirim RajaOngkir berdasarkan alamat dan keranjang', tags: ['Alamat & Pengiriman'], security: [['bearerAuth' => []]], responses: [new OA\Response(response: 200, description: 'Sukses'), new OA\Response(response: 401, description: 'Unauthorized')])]
    public function ongkirCalculate(): void {}

    #[OA\Get(path: '/api/wilayah/malang/kecamatan', summary: 'Daftar kecamatan di Kota Malang', tags: ['Alamat & Pengiriman'], responses: [new OA\Response(response: 200, description: 'Sukses')])]
    public function wilayahKecamatanMalang(): void {}

    #[OA\Get(path: '/api/wilayah/malang/kelurahan', summary: 'Daftar kelurahan di Kota Malang', tags: ['Alamat & Pengiriman'], responses: [new OA\Response(response: 200, description: 'Sukses')])]
    public function wilayahKelurahanMalang(): void {}

    #[OA\Get(path: '/api/wilayah/provinces', summary: 'Daftar provinsi Indonesia', tags: ['Alamat & Pengiriman'], responses: [new OA\Response(response: 200, description: 'Sukses')])]
    public function wilayahProvinces(): void {}

    #[OA\Get(path: '/api/wilayah/cities', summary: 'Daftar kota/kabupaten berdasarkan provinsi', tags: ['Alamat & Pengiriman'], parameters: [new OA\Parameter(name: 'province_code', in: 'query', required: false, schema: new OA\Schema(type: 'string'))], responses: [new OA\Response(response: 200, description: 'Sukses')])]
    public function wilayahCities(): void {}

    #[OA\Get(path: '/api/wilayah/districts', summary: 'Daftar kecamatan berdasarkan kota', tags: ['Alamat & Pengiriman'], parameters: [new OA\Parameter(name: 'city_code', in: 'query', required: false, schema: new OA\Schema(type: 'string'))], responses: [new OA\Response(response: 200, description: 'Sukses')])]
    public function wilayahDistricts(): void {}

    #[OA\Get(path: '/api/wilayah/villages', summary: 'Daftar kelurahan/desa berdasarkan kecamatan', tags: ['Alamat & Pengiriman'], parameters: [new OA\Parameter(name: 'district_code', in: 'query', required: false, schema: new OA\Schema(type: 'string'))], responses: [new OA\Response(response: 200, description: 'Sukses')])]
    public function wilayahVillages(): void {}

    #[OA\Get(path: '/api/wilayah/reverse-geocode', summary: 'Reverse geocode koordinat lat/lng menjadi wilayah administratif', tags: ['Alamat & Pengiriman'], security: [['bearerAuth' => []]], parameters: [new OA\Parameter(name: 'lat', in: 'query', required: true, schema: new OA\Schema(type: 'number')), new OA\Parameter(name: 'lng', in: 'query', required: true, schema: new OA\Schema(type: 'number'))], responses: [new OA\Response(response: 200, description: 'Sukses'), new OA\Response(response: 401, description: 'Unauthorized')])]
    public function reverseGeocode(): void {}

    #[OA\Get(path: '/api/alamat', summary: 'Daftar alamat pengiriman milik pengguna', tags: ['Alamat & Pengiriman'], security: [['bearerAuth' => []]], responses: [new OA\Response(response: 200, description: 'Sukses'), new OA\Response(response: 401, description: 'Unauthorized')])]
    public function alamatIndex(): void {}

    #[OA\Post(path: '/api/alamat', summary: 'Simpan alamat pengiriman baru', tags: ['Alamat & Pengiriman'], security: [['bearerAuth' => []]], responses: [new OA\Response(response: 201, description: 'Alamat dibuat'), new OA\Response(response: 401, description: 'Unauthorized'), new OA\Response(response: 422, description: 'Validasi gagal')])]
    public function alamatStore(): void {}

    #[OA\Put(path: '/api/alamat/{id}', summary: 'Perbarui alamat pengiriman', tags: ['Alamat & Pengiriman'], security: [['bearerAuth' => []]], parameters: [new OA\Parameter(name: 'id', in: 'path', required: true, schema: new OA\Schema(type: 'integer'))], responses: [new OA\Response(response: 200, description: 'Sukses'), new OA\Response(response: 401, description: 'Unauthorized'), new OA\Response(response: 404, description: 'Tidak ditemukan')])]
    public function alamatUpdate(): void {}

    #[OA\Delete(path: '/api/alamat/{id}', summary: 'Hapus alamat pengiriman', tags: ['Alamat & Pengiriman'], security: [['bearerAuth' => []]], parameters: [new OA\Parameter(name: 'id', in: 'path', required: true, schema: new OA\Schema(type: 'integer'))], responses: [new OA\Response(response: 200, description: 'Sukses'), new OA\Response(response: 401, description: 'Unauthorized'), new OA\Response(response: 404, description: 'Tidak ditemukan')])]
    public function alamatDestroy(): void {}

    #[OA\Patch(path: '/api/alamat/{id}/default', summary: 'Jadikan alamat utama (default)', tags: ['Alamat & Pengiriman'], security: [['bearerAuth' => []]], parameters: [new OA\Parameter(name: 'id', in: 'path', required: true, schema: new OA\Schema(type: 'integer'))], responses: [new OA\Response(response: 200, description: 'Sukses'), new OA\Response(response: 401, description: 'Unauthorized')])]
    public function alamatSetDefault(): void {}

    #[OA\Get(path: '/api/alamat/{id}/delivery-range', summary: 'Cek apakah alamat berada dalam jangkauan pengiriman toko', tags: ['Alamat & Pengiriman'], security: [['bearerAuth' => []]], parameters: [new OA\Parameter(name: 'id', in: 'path', required: true, schema: new OA\Schema(type: 'integer'))], responses: [new OA\Response(response: 200, description: 'Sukses'), new OA\Response(response: 401, description: 'Unauthorized')])]
    public function alamatDeliveryRange(): void {}

    #[OA\Get(path: '/api/vouchers', summary: 'Daftar voucher aktif yang tersedia', tags: ['Voucher, Wishlist & Ulasan'], security: [['bearerAuth' => []]], responses: [new OA\Response(response: 200, description: 'Sukses'), new OA\Response(response: 401, description: 'Unauthorized')])]
    public function vouchersIndex(): void {}

    #[OA\Get(path: '/api/vouchers/history', summary: 'Riwayat penggunaan voucher pembeli', tags: ['Voucher, Wishlist & Ulasan'], security: [['bearerAuth' => []]], responses: [new OA\Response(response: 200, description: 'Sukses'), new OA\Response(response: 401, description: 'Unauthorized')])]
    public function vouchersHistory(): void {}

    #[OA\Post(path: '/api/vouchers/validate', summary: 'Validasi kode voucher terhadap subtotal belanja', tags: ['Voucher, Wishlist & Ulasan'], security: [['bearerAuth' => []]], responses: [new OA\Response(response: 200, description: 'Voucher valid'), new OA\Response(response: 401, description: 'Unauthorized'), new OA\Response(response: 422, description: 'Voucher tidak memenuhi syarat')])]
    public function vouchersValidate(): void {}

    #[OA\Get(path: '/api/wishlist', summary: 'Daftar produk di wishlist pembeli', tags: ['Voucher, Wishlist & Ulasan'], security: [['bearerAuth' => []]], responses: [new OA\Response(response: 200, description: 'Sukses'), new OA\Response(response: 401, description: 'Unauthorized')])]
    public function wishlistIndex(): void {}

    #[OA\Post(path: '/api/wishlist', summary: 'Tambah produk ke wishlist', tags: ['Voucher, Wishlist & Ulasan'], security: [['bearerAuth' => []]], responses: [new OA\Response(response: 201, description: 'Ditambahkan'), new OA\Response(response: 401, description: 'Unauthorized')])]
    public function wishlistStore(): void {}

    #[OA\Delete(path: '/api/wishlist/{produkId}', summary: 'Hapus produk dari wishlist', tags: ['Voucher, Wishlist & Ulasan'], security: [['bearerAuth' => []]], parameters: [new OA\Parameter(name: 'produkId', in: 'path', required: true, schema: new OA\Schema(type: 'integer'))], responses: [new OA\Response(response: 200, description: 'Dihapus'), new OA\Response(response: 401, description: 'Unauthorized')])]
    public function wishlistDestroy(): void {}

    #[OA\Post(path: '/api/ulasan', summary: 'Kirim ulasan untuk pesanan selesai', tags: ['Voucher, Wishlist & Ulasan'], security: [['bearerAuth' => []]], responses: [new OA\Response(response: 201, description: 'Ulasan dibuat'), new OA\Response(response: 401, description: 'Unauthorized'), new OA\Response(response: 422, description: 'Validasi gagal')])]
    public function ulasanStore(): void {}

    #[OA\Put(path: '/api/ulasan/{ulasanId}', summary: 'Ubah ulasan milik sendiri', tags: ['Voucher, Wishlist & Ulasan'], security: [['bearerAuth' => []]], parameters: [new OA\Parameter(name: 'ulasanId', in: 'path', required: true, schema: new OA\Schema(type: 'integer'))], responses: [new OA\Response(response: 200, description: 'Diperbarui'), new OA\Response(response: 401, description: 'Unauthorized')])]
    public function ulasanUpdatePut(): void {}

    #[OA\Post(path: '/api/ulasan/{ulasanId}', summary: 'Ubah ulasan (multipart/form-data) milik sendiri', tags: ['Voucher, Wishlist & Ulasan'], security: [['bearerAuth' => []]], parameters: [new OA\Parameter(name: 'ulasanId', in: 'path', required: true, schema: new OA\Schema(type: 'integer'))], responses: [new OA\Response(response: 200, description: 'Diperbarui'), new OA\Response(response: 401, description: 'Unauthorized')])]
    public function ulasanUpdatePost(): void {}

    #[OA\Get(path: '/api/notifications', summary: 'Daftar notifikasi pengguna', tags: ['Notifikasi & FCM'], security: [['bearerAuth' => []]], responses: [new OA\Response(response: 200, description: 'Sukses'), new OA\Response(response: 401, description: 'Unauthorized')])]
    public function notificationsIndex(): void {}

    #[OA\Get(path: '/api/notifications/unread-count', summary: 'Jumlah notifikasi belum dibaca', tags: ['Notifikasi & FCM'], security: [['bearerAuth' => []]], responses: [new OA\Response(response: 200, description: 'Sukses'), new OA\Response(response: 401, description: 'Unauthorized')])]
    public function notificationsUnreadCount(): void {}

    #[OA\Patch(path: '/api/notifications/read-all', summary: 'Tandai seluruh notifikasi sebagai telah dibaca', tags: ['Notifikasi & FCM'], security: [['bearerAuth' => []]], responses: [new OA\Response(response: 200, description: 'Sukses'), new OA\Response(response: 401, description: 'Unauthorized')])]
    public function notificationsReadAll(): void {}

    #[OA\Get(path: '/api/notifications/{id}', summary: 'Detail notifikasi pengguna', tags: ['Notifikasi & FCM'], security: [['bearerAuth' => []]], parameters: [new OA\Parameter(name: 'id', in: 'path', required: true, schema: new OA\Schema(type: 'integer'))], responses: [new OA\Response(response: 200, description: 'Sukses'), new OA\Response(response: 401, description: 'Unauthorized')])]
    public function notificationsShow(): void {}

    #[OA\Patch(path: '/api/notifications/{id}/read', summary: 'Tandai satu notifikasi sebagai telah dibaca', tags: ['Notifikasi & FCM'], security: [['bearerAuth' => []]], parameters: [new OA\Parameter(name: 'id', in: 'path', required: true, schema: new OA\Schema(type: 'integer'))], responses: [new OA\Response(response: 200, description: 'Sukses'), new OA\Response(response: 401, description: 'Unauthorized')])]
    public function notificationsRead(): void {}

    #[OA\Post(path: '/api/device-tokens', summary: 'Daftarkan token perangkat FCM', tags: ['Notifikasi & FCM'], security: [['bearerAuth' => []]], responses: [new OA\Response(response: 200, description: 'Sukses'), new OA\Response(response: 401, description: 'Unauthorized')])]
    public function deviceTokensStore(): void {}

    #[OA\Delete(path: '/api/device-tokens', summary: 'Hapus token perangkat FCM saat logout', tags: ['Notifikasi & FCM'], security: [['bearerAuth' => []]], responses: [new OA\Response(response: 200, description: 'Sukses'), new OA\Response(response: 401, description: 'Unauthorized')])]
    public function deviceTokensDestroy(): void {}
}
