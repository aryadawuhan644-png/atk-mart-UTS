<?php

namespace App\OpenApi;

use OpenApi\Attributes as OA;

class CartCheckoutOrderPaths
{
    #[OA\Get(
        path: '/api/keranjang',
        summary: 'Ambil isi keranjang dan subtotal hitungan server',
        tags: ['Keranjang'],
        security: [['bearerAuth' => []]],
        parameters: [
            new OA\Parameter(name: 'kurir_id', in: 'query', required: false, schema: new OA\Schema(type: 'integer')),
            new OA\Parameter(name: 'wilayah_id', in: 'query', required: false, schema: new OA\Schema(type: 'integer')),
            new OA\Parameter(name: 'item_ids', in: 'query', required: false, description: 'Daftar ID item keranjang dipisahkan koma (mis. 1,2)', schema: new OA\Schema(type: 'string')),
        ],
        responses: [
            new OA\Response(response: 200, description: 'Data keranjang berhasil diambil'),
            new OA\Response(response: 401, description: 'Unauthorized', content: new OA\JsonContent(ref: '#/components/schemas/ErrorEnvelope')),
        ]
    )]
    public function index(): void {}

    #[OA\Post(
        path: '/api/keranjang',
        summary: 'Tambah produk ke keranjang',
        tags: ['Keranjang'],
        security: [['bearerAuth' => []]],
        requestBody: new OA\RequestBody(
            required: true,
            content: new OA\JsonContent(
                required: ['produk_id', 'jumlah'],
                properties: [
                    new OA\Property(property: 'produk_id', type: 'integer', example: 1),
                    new OA\Property(property: 'jumlah', type: 'integer', minimum: 1, example: 3),
                ]
            )
        ),
        responses: [
            new OA\Response(response: 201, description: 'Produk berhasil ditambahkan ke keranjang'),
            new OA\Response(response: 200, description: 'Jumlah produk di keranjang berhasil ditambahkan'),
            new OA\Response(response: 401, description: 'Unauthorized', content: new OA\JsonContent(ref: '#/components/schemas/ErrorEnvelope')),
            new OA\Response(response: 404, description: 'Produk tidak ditemukan', content: new OA\JsonContent(ref: '#/components/schemas/ErrorEnvelope')),
            new OA\Response(response: 409, description: 'Produk tidak tersedia atau stok tidak mencukupi', content: new OA\JsonContent(ref: '#/components/schemas/ErrorEnvelope')),
            new OA\Response(response: 422, description: 'Validasi gagal', content: new OA\JsonContent(ref: '#/components/schemas/ValidationErrorEnvelope')),
        ]
    )]
    public function store(): void {}

    #[OA\Put(
        path: '/api/keranjang/{id}',
        summary: 'Ubah jumlah item di keranjang',
        tags: ['Keranjang'],
        security: [['bearerAuth' => []]],
        parameters: [new OA\Parameter(name: 'id', in: 'path', required: true, schema: new OA\Schema(type: 'integer'))],
        requestBody: new OA\RequestBody(
            required: true,
            content: new OA\JsonContent(
                required: ['jumlah'],
                properties: [
                    new OA\Property(property: 'jumlah', type: 'integer', minimum: 1, example: 5),
                ]
            )
        ),
        responses: [
            new OA\Response(response: 200, description: 'Jumlah item keranjang berhasil diperbarui'),
            new OA\Response(response: 401, description: 'Unauthorized', content: new OA\JsonContent(ref: '#/components/schemas/ErrorEnvelope')),
            new OA\Response(response: 404, description: 'Item keranjang tidak ditemukan', content: new OA\JsonContent(ref: '#/components/schemas/ErrorEnvelope')),
            new OA\Response(response: 409, description: 'Stok tidak mencukupi / produk tidak tersedia', content: new OA\JsonContent(ref: '#/components/schemas/ErrorEnvelope')),
            new OA\Response(response: 422, description: 'Validasi gagal', content: new OA\JsonContent(ref: '#/components/schemas/ValidationErrorEnvelope')),
        ]
    )]
    public function update(): void {}

    #[OA\Delete(
        path: '/api/keranjang/{id}',
        summary: 'Hapus item dari keranjang',
        tags: ['Keranjang'],
        security: [['bearerAuth' => []]],
        parameters: [new OA\Parameter(name: 'id', in: 'path', required: true, schema: new OA\Schema(type: 'integer'))],
        responses: [
            new OA\Response(response: 200, description: 'Item keranjang berhasil dihapus'),
            new OA\Response(response: 401, description: 'Unauthorized', content: new OA\JsonContent(ref: '#/components/schemas/ErrorEnvelope')),
            new OA\Response(response: 404, description: 'Item keranjang tidak ditemukan', content: new OA\JsonContent(ref: '#/components/schemas/ErrorEnvelope')),
        ]
    )]
    public function destroy(): void {}

    #[OA\Post(
        path: '/api/checkout',
        summary: 'Checkout keranjang menjadi pesanan (idempoten)',
        description: 'Membuat pesanan secara atomik dengan validasi wilayah Malang, jarak pengiriman toko, harga grosir server, ongkir RajaOngkir, dan header wajib X-Kunci-Idempoten.',
        tags: ['Checkout & Pesanan'],
        security: [['bearerAuth' => []]],
        parameters: [
            new OA\Parameter(
                name: 'X-Kunci-Idempoten',
                in: 'header',
                required: true,
                description: 'Kunci unik idempotency (mis. UUID v4) untuk mencegah pesanan ganda',
                schema: new OA\Schema(type: 'string', example: '550e8400-e29b-41d4-a716-446655440000')
            ),
        ],
        requestBody: new OA\RequestBody(
            required: true,
            content: new OA\JsonContent(
                required: ['nama_penerima', 'alamat', 'kota', 'metode_pembayaran', 'alamat_id', 'rajaongkir_courier', 'rajaongkir_service'],
                properties: [
                    new OA\Property(property: 'nama_penerima', type: 'string', maxLength: 255, example: 'Budi Santoso'),
                    new OA\Property(property: 'alamat', type: 'string', maxLength: 500, example: 'Jl. Veteran No. 10'),
                    new OA\Property(property: 'kota', type: 'string', maxLength: 100, example: 'Kota Malang'),
                    new OA\Property(property: 'alamat_id', type: 'integer', example: 1),
                    new OA\Property(property: 'quoted_alamat_id', type: 'integer', nullable: true, example: 1),
                    new OA\Property(property: 'quote_token', type: 'string', nullable: true),
                    new OA\Property(property: 'wilayah_id', type: 'integer', nullable: true),
                    new OA\Property(property: 'kurir_id', type: 'integer', nullable: true),
                    new OA\Property(property: 'metode_pembayaran', type: 'string', example: 'tunai_di_tempat'),
                    new OA\Property(property: 'rajaongkir_courier', type: 'string', example: 'jne'),
                    new OA\Property(property: 'rajaongkir_service', type: 'string', example: 'CTC'),
                    new OA\Property(property: 'item_ids', type: 'array', nullable: true, items: new OA\Items(type: 'integer')),
                    new OA\Property(property: 'kode_voucher', type: 'string', nullable: true, example: 'HEMAT10'),
                ]
            )
        ),
        responses: [
            new OA\Response(response: 201, description: 'Pesanan berhasil dibuat'),
            new OA\Response(response: 200, description: 'Respons idempoten dari kunci yang sama'),
            new OA\Response(response: 401, description: 'Unauthorized', content: new OA\JsonContent(ref: '#/components/schemas/ErrorEnvelope')),
            new OA\Response(response: 404, description: 'Alamat tidak ditemukan', content: new OA\JsonContent(ref: '#/components/schemas/ErrorEnvelope')),
            new OA\Response(response: 409, description: 'Konflik stok / keranjang kosong / payload idempoten berbeda', content: new OA\JsonContent(ref: '#/components/schemas/ErrorEnvelope')),
            new OA\Response(response: 422, description: 'Validasi gagal (header X-Kunci-Idempoten kosong / di luar Malang / di luar jarak)', content: new OA\JsonContent(ref: '#/components/schemas/ValidationErrorEnvelope')),
        ]
    )]
    public function checkout(): void {}

    #[OA\Get(
        path: '/api/pesanan',
        summary: 'Riwayat pesanan (Pembeli: milik sendiri; Pengelola: seluruh pesanan)',
        tags: ['Checkout & Pesanan'],
        security: [['bearerAuth' => []]],
        responses: [
            new OA\Response(response: 200, description: 'Riwayat pesanan berhasil diambil'),
            new OA\Response(response: 401, description: 'Unauthorized', content: new OA\JsonContent(ref: '#/components/schemas/ErrorEnvelope')),
        ]
    )]
    public function pesananIndex(): void {}

    #[OA\Get(
        path: '/api/pesanan/{id}',
        summary: 'Detail lengkap pesanan, snapshot item & timeline status',
        tags: ['Checkout & Pesanan'],
        security: [['bearerAuth' => []]],
        parameters: [new OA\Parameter(name: 'id', in: 'path', required: true, schema: new OA\Schema(type: 'integer'))],
        responses: [
            new OA\Response(response: 200, description: 'Detail pesanan berhasil diambil'),
            new OA\Response(response: 401, description: 'Unauthorized', content: new OA\JsonContent(ref: '#/components/schemas/ErrorEnvelope')),
            new OA\Response(response: 403, description: 'Pesanan milik pelanggan lain', content: new OA\JsonContent(ref: '#/components/schemas/ErrorEnvelope')),
            new OA\Response(response: 404, description: 'Pesanan tidak ditemukan', content: new OA\JsonContent(ref: '#/components/schemas/ErrorEnvelope')),
        ]
    )]
    public function pesananShow(): void {}

    #[OA\Post(
        path: '/api/pesanan/{id}/batal',
        summary: 'Batalkan pesanan sebelum dibayar (Pembeli)',
        tags: ['Checkout & Pesanan'],
        security: [['bearerAuth' => []]],
        parameters: [new OA\Parameter(name: 'id', in: 'path', required: true, schema: new OA\Schema(type: 'integer'))],
        responses: [
            new OA\Response(response: 200, description: 'Pesanan berhasil dibatalkan'),
            new OA\Response(response: 401, description: 'Unauthorized', content: new OA\JsonContent(ref: '#/components/schemas/ErrorEnvelope')),
            new OA\Response(response: 403, description: 'Bukan pemilik pesanan', content: new OA\JsonContent(ref: '#/components/schemas/ErrorEnvelope')),
            new OA\Response(response: 404, description: 'Pesanan tidak ditemukan', content: new OA\JsonContent(ref: '#/components/schemas/ErrorEnvelope')),
            new OA\Response(response: 422, description: 'Pesanan sudah dibayar/diproses/dibatalkan', content: new OA\JsonContent(ref: '#/components/schemas/ErrorEnvelope')),
        ]
    )]
    public function pesananCancel(): void {}

    #[OA\Patch(
        path: '/api/pesanan/{id}/status',
        summary: 'Perbarui status pesanan sesuai matriks transisi role (Pembeli / Pengelola)',
        tags: ['Checkout & Pesanan'],
        security: [['bearerAuth' => []]],
        parameters: [new OA\Parameter(name: 'id', in: 'path', required: true, schema: new OA\Schema(type: 'integer'))],
        requestBody: new OA\RequestBody(
            required: true,
            content: new OA\JsonContent(
                required: ['status'],
                properties: [
                    new OA\Property(
                        property: 'status',
                        type: 'string',
                        enum: ['menunggu_stok', 'menunggu_pembayaran', 'menunggu_konfirmasi', 'dibayar', 'diproses', 'dikirim', 'selesai', 'dibatalkan'],
                        example: 'diproses'
                    ),
                    new OA\Property(property: 'catatan', type: 'string', maxLength: 255, nullable: true, example: 'Pesanan sedang dikemas'),
                ]
            )
        ),
        responses: [
            new OA\Response(response: 200, description: 'Status pesanan berhasil diperbarui'),
            new OA\Response(response: 401, description: 'Unauthorized', content: new OA\JsonContent(ref: '#/components/schemas/ErrorEnvelope')),
            new OA\Response(response: 403, description: 'Role tidak berwenang mengubah ke status tersebut', content: new OA\JsonContent(ref: '#/components/schemas/ErrorEnvelope')),
            new OA\Response(response: 404, description: 'Pesanan tidak ditemukan', content: new OA\JsonContent(ref: '#/components/schemas/ErrorEnvelope')),
            new OA\Response(response: 409, description: 'Transisi status tidak diizinkan', content: new OA\JsonContent(ref: '#/components/schemas/ErrorEnvelope')),
            new OA\Response(response: 422, description: 'Validasi gagal', content: new OA\JsonContent(ref: '#/components/schemas/ValidationErrorEnvelope')),
        ]
    )]
    public function pesananUpdateStatus(): void {}
}
