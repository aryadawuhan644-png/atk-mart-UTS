<?php

namespace App\OpenApi;

use OpenApi\Attributes as OA;

#[OA\Info(
    version: '1.0.0',
    title: 'ATK Mart REST API',
    description: 'Dokumentasi resmi REST API ATK Mart (Toko Online Buku & Alat Tulis). Mendukung autentikasi JWT (utama) dan kompatibilitas token Sanctum melalui header Authorization: Bearer <token>.',
)]
#[OA\Server(
    url: '/',
    description: 'Server API Aktif (Lokal / Produksi)',
)]
#[OA\Tag(name: 'Authentication', description: 'Registrasi, Login Email/Password, Google OAuth Login, Refresh Token, Logout, dan Profil Pengguna')]
#[OA\Tag(name: 'Produk & Katalog', description: 'Katalog produk publik, kategori, gambar, rekomendasi, ulasan, dan promosi')]
#[OA\Tag(name: 'Admin - Produk', description: 'Pengelolaan produk (khusus role pengelola)')]
#[OA\Tag(name: 'Keranjang', description: 'Pengelolaan keranjang belanja dan perhitungan harga grosir server')]
#[OA\Tag(name: 'Checkout & Pesanan', description: 'Checkout idempoten, riwayat pesanan, detail, pembatalan, dan pembaruan status')]
#[OA\Tag(name: 'Pembayaran', description: 'Rekening, upload bukti bayar, konfirmasi, QRIS/VA Midtrans, refund, dan webhook')]
#[OA\Tag(name: 'Admin - Pembayaran', description: 'Verifikasi, pemulihan, dan pembaruan status COD (khusus role pengelola)')]
#[OA\Tag(name: 'Alamat & Pengiriman', description: 'Alamat pengiriman, wilayah, kurir, lokasi toko, dan kalkulasi ongkir')]
#[OA\Tag(name: 'Voucher, Wishlist & Ulasan', description: 'Voucher diskon, wishlist produk, dan ulasan pembeli')]
#[OA\Tag(name: 'Notifikasi & FCM', description: 'Pusat notifikasi pengguna dan token perangkat Firebase Cloud Messaging')]
#[OA\Schema(
    schema: 'ErrorEnvelope',
    type: 'object',
    properties: [
        new OA\Property(property: 'status', type: 'string', example: 'gagal'),
        new OA\Property(property: 'code', type: 'string', example: '401'),
        new OA\Property(property: 'message', type: 'string', example: 'Token tidak valid atau tidak disertakan'),
        new OA\Property(property: 'data', nullable: true, example: null),
    ]
)]
#[OA\Schema(
    schema: 'ValidationErrorEnvelope',
    type: 'object',
    properties: [
        new OA\Property(property: 'status', type: 'string', example: 'gagal'),
        new OA\Property(property: 'code', type: 'string', example: '422'),
        new OA\Property(property: 'message', type: 'string', example: 'Data yang dikirim belum valid'),
        new OA\Property(
            property: 'errors',
            type: 'object',
            additionalProperties: new OA\AdditionalProperties(
                type: 'array',
                items: new OA\Items(type: 'string')
            )
        ),
    ]
)]
#[OA\Schema(
    schema: 'HargaGrosirItem',
    type: 'object',
    properties: [
        new OA\Property(property: 'min_kuantitas', type: 'integer', example: 10),
        new OA\Property(property: 'harga_satuan', type: 'integer', example: 4500),
    ]
)]
#[OA\Schema(
    schema: 'ProdukItem',
    type: 'object',
    properties: [
        new OA\Property(property: 'id', type: 'integer', example: 1),
        new OA\Property(property: 'nama', type: 'string', example: 'Pulpen Gel Hitam 0.5mm'),
        new OA\Property(property: 'harga', type: 'integer', example: 7500),
        new OA\Property(property: 'kategori', type: 'string', example: 'Alat Tulis'),
        new OA\Property(property: 'stok', type: 'integer', example: 50),
        new OA\Property(property: 'tersedia', type: 'boolean', example: true),
        new OA\Property(property: 'deskripsi', type: 'string', nullable: true, example: 'Pulpen gel tinta hitam cepat kering'),
        new OA\Property(property: 'gambar', type: 'string', nullable: true, example: 'http://127.0.0.1:8000/api/produk/1/gambar'),
        new OA\Property(property: 'pre_order', type: 'boolean', example: false),
        new OA\Property(property: 'estimasi_tersedia', type: 'string', format: 'date', nullable: true, example: null),
        new OA\Property(property: 'harga_grosir', type: 'array', items: new OA\Items(ref: '#/components/schemas/HargaGrosirItem')),
    ]
)]
#[OA\Schema(
    schema: 'AuthTokenPayload',
    type: 'object',
    properties: [
        new OA\Property(
            property: 'user',
            type: 'object',
            properties: [
                new OA\Property(property: 'id', type: 'integer', example: 1),
                new OA\Property(property: 'name', type: 'string', example: 'Budi Santoso'),
                new OA\Property(property: 'email', type: 'string', format: 'email', example: 'budi@example.com'),
                new OA\Property(property: 'phone', type: 'string', nullable: true, example: '081234567890'),
                new OA\Property(property: 'role', type: 'string', enum: ['pembeli', 'pengelola'], example: 'pembeli'),
                new OA\Property(property: 'avatar', type: 'string', nullable: true, example: null),
            ]
        ),
        new OA\Property(
            property: 'pelanggan',
            type: 'object',
            properties: [
                new OA\Property(property: 'id', type: 'integer', example: 1),
                new OA\Property(property: 'nama', type: 'string', example: 'Budi Santoso'),
            ]
        ),
        new OA\Property(property: 'token', type: 'string', example: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9...'),
        new OA\Property(property: 'token_type', type: 'string', example: 'bearer'),
        new OA\Property(property: 'expires_in', type: 'integer', example: 3600),
    ]
)]
class OpenApiSpec
{
}
