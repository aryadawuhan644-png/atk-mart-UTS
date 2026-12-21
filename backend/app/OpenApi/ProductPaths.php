<?php

namespace App\OpenApi;

use OpenApi\Attributes as OA;

class ProductPaths
{
    #[OA\Get(
        path: '/api/produk',
        summary: 'Daftar produk (paginasi, filter kategori & pencarian)',
        tags: ['Produk & Katalog'],
        parameters: [
            new OA\Parameter(name: 'kategori', in: 'query', required: false, schema: new OA\Schema(type: 'string'), example: 'Alat Tulis'),
            new OA\Parameter(name: 'cari', in: 'query', required: false, schema: new OA\Schema(type: 'string'), example: 'Pulpen'),
            new OA\Parameter(name: 'page', in: 'query', required: false, schema: new OA\Schema(type: 'integer', default: 1)),
            new OA\Parameter(name: 'per_page', in: 'query', required: false, schema: new OA\Schema(type: 'integer', default: 10)),
        ],
        responses: [
            new OA\Response(
                response: 200,
                description: 'Daftar produk berhasil diambil',
                content: new OA\JsonContent(
                    properties: [
                        new OA\Property(property: 'status', type: 'string', example: 'sukses'),
                        new OA\Property(property: 'code', type: 'string', example: '200'),
                        new OA\Property(property: 'message', type: 'string', example: 'Daftar produk berhasil diambil'),
                        new OA\Property(property: 'data', type: 'array', items: new OA\Items(ref: '#/components/schemas/ProdukItem')),
                        new OA\Property(property: 'current_page', type: 'integer', example: 1),
                        new OA\Property(property: 'per_page', type: 'integer', example: 10),
                        new OA\Property(property: 'total', type: 'integer', example: 20),
                        new OA\Property(property: 'last_page', type: 'integer', example: 2),
                        new OA\Property(property: 'has_more_pages', type: 'boolean', example: true),
                    ]
                )
            ),
        ]
    )]
    public function index(): void {}

    #[OA\Get(
        path: '/api/kategori',
        summary: 'Daftar kategori produk',
        tags: ['Produk & Katalog'],
        responses: [
            new OA\Response(response: 200, description: 'Daftar kategori berhasil diambil'),
        ]
    )]
    public function kategori(): void {}

    #[OA\Get(
        path: '/api/produk/{id}',
        summary: 'Detail produk beserta harga grosir',
        tags: ['Produk & Katalog'],
        parameters: [new OA\Parameter(name: 'id', in: 'path', required: true, schema: new OA\Schema(type: 'integer'))],
        responses: [
            new OA\Response(
                response: 200,
                description: 'Detail produk berhasil diambil',
                content: new OA\JsonContent(
                    properties: [
                        new OA\Property(property: 'status', type: 'string', example: 'sukses'),
                        new OA\Property(property: 'code', type: 'string', example: '200'),
                        new OA\Property(property: 'data', ref: '#/components/schemas/ProdukItem'),
                    ]
                )
            ),
            new OA\Response(response: 404, description: 'Produk tidak ditemukan', content: new OA\JsonContent(ref: '#/components/schemas/ErrorEnvelope')),
        ]
    )]
    public function show(): void {}

    #[OA\Get(
        path: '/api/produk/{id}/gambar',
        summary: 'Ambil file gambar produk',
        tags: ['Produk & Katalog'],
        parameters: [new OA\Parameter(name: 'id', in: 'path', required: true, schema: new OA\Schema(type: 'integer'))],
        responses: [
            new OA\Response(response: 200, description: 'Stream biner gambar produk (image/jpeg, image/png, image/webp)'),
            new OA\Response(response: 404, description: 'Gambar atau produk tidak ditemukan'),
        ]
    )]
    public function gambar(): void {}

    #[OA\Get(
        path: '/api/produk/{id}/rekomendasi',
        summary: 'Daftar rekomendasi produk terkait',
        tags: ['Produk & Katalog'],
        parameters: [new OA\Parameter(name: 'id', in: 'path', required: true, schema: new OA\Schema(type: 'integer'))],
        responses: [
            new OA\Response(response: 200, description: 'Rekomendasi produk berhasil diambil'),
            new OA\Response(response: 404, description: 'Produk tidak ditemukan', content: new OA\JsonContent(ref: '#/components/schemas/ErrorEnvelope')),
        ]
    )]
    public function rekomendasi(): void {}

    #[OA\Get(
        path: '/api/produk/{produkId}/ulasan',
        summary: 'Daftar ulasan pembeli untuk suatu produk',
        tags: ['Produk & Katalog'],
        parameters: [new OA\Parameter(name: 'produkId', in: 'path', required: true, schema: new OA\Schema(type: 'integer'))],
        responses: [
            new OA\Response(response: 200, description: 'Daftar ulasan produk'),
            new OA\Response(response: 404, description: 'Produk tidak ditemukan'),
        ]
    )]
    public function ulasanProduk(): void {}

    #[OA\Get(
        path: '/api/katalog/promosi',
        summary: 'Banner promosi, produk populer & voucher aktif di katalog',
        tags: ['Produk & Katalog'],
        responses: [
            new OA\Response(response: 200, description: 'Data promosi katalog berhasil diambil'),
        ]
    )]
    public function promosi(): void {}

    #[OA\Post(
        path: '/api/produk',
        summary: 'Tambah produk baru (Pengelola)',
        tags: ['Admin - Produk'],
        security: [['bearerAuth' => []]],
        requestBody: new OA\RequestBody(
            required: true,
            content: new OA\MediaType(
                mediaType: 'multipart/form-data',
                schema: new OA\Schema(
                    required: ['nama', 'harga', 'kategori', 'stok'],
                    properties: [
                        new OA\Property(property: 'nama', type: 'string', maxLength: 255, example: 'Buku Tulis Campus 50 Lbr'),
                        new OA\Property(property: 'harga', type: 'integer', minimum: 1, example: 6000),
                        new OA\Property(property: 'kategori', type: 'string', maxLength: 100, example: 'Buku'),
                        new OA\Property(property: 'stok', type: 'integer', minimum: 0, example: 100),
                        new OA\Property(property: 'tersedia', type: 'boolean', example: true),
                        new OA\Property(property: 'deskripsi', type: 'string', nullable: true),
                        new OA\Property(property: 'pre_order', type: 'boolean', example: false),
                        new OA\Property(property: 'estimasi_tersedia', type: 'string', format: 'date', nullable: true),
                        new OA\Property(property: 'gambar', type: 'string', format: 'binary', nullable: true),
                        new OA\Property(property: 'harga_grosir', type: 'array', items: new OA\Items(ref: '#/components/schemas/HargaGrosirItem')),
                    ]
                )
            )
        ),
        responses: [
            new OA\Response(response: 201, description: 'Produk berhasil dibuat'),
            new OA\Response(response: 401, description: 'Unauthorized', content: new OA\JsonContent(ref: '#/components/schemas/ErrorEnvelope')),
            new OA\Response(response: 403, description: 'Forbidden (hanya pengelola)', content: new OA\JsonContent(ref: '#/components/schemas/ErrorEnvelope')),
            new OA\Response(response: 422, description: 'Validasi gagal', content: new OA\JsonContent(ref: '#/components/schemas/ValidationErrorEnvelope')),
        ]
    )]
    public function store(): void {}

    #[OA\Put(
        path: '/api/produk/{id}',
        summary: 'Perbarui data produk (Pengelola)',
        tags: ['Admin - Produk'],
        security: [['bearerAuth' => []]],
        parameters: [new OA\Parameter(name: 'id', in: 'path', required: true, schema: new OA\Schema(type: 'integer'))],
        requestBody: new OA\RequestBody(
            required: false,
            content: new OA\JsonContent(
                properties: [
                    new OA\Property(property: 'nama', type: 'string', maxLength: 255),
                    new OA\Property(property: 'harga', type: 'integer', minimum: 1),
                    new OA\Property(property: 'kategori', type: 'string', maxLength: 100),
                    new OA\Property(property: 'stok', type: 'integer', minimum: 0),
                    new OA\Property(property: 'tersedia', type: 'boolean'),
                    new OA\Property(property: 'deskripsi', type: 'string', nullable: true),
                    new OA\Property(property: 'pre_order', type: 'boolean'),
                    new OA\Property(property: 'estimasi_tersedia', type: 'string', format: 'date', nullable: true),
                    new OA\Property(property: 'harga_grosir', type: 'array', items: new OA\Items(ref: '#/components/schemas/HargaGrosirItem')),
                ]
            )
        ),
        responses: [
            new OA\Response(response: 200, description: 'Produk berhasil diperbarui'),
            new OA\Response(response: 401, description: 'Unauthorized', content: new OA\JsonContent(ref: '#/components/schemas/ErrorEnvelope')),
            new OA\Response(response: 403, description: 'Forbidden (hanya pengelola)', content: new OA\JsonContent(ref: '#/components/schemas/ErrorEnvelope')),
            new OA\Response(response: 404, description: 'Produk tidak ditemukan', content: new OA\JsonContent(ref: '#/components/schemas/ErrorEnvelope')),
            new OA\Response(response: 422, description: 'Validasi gagal', content: new OA\JsonContent(ref: '#/components/schemas/ValidationErrorEnvelope')),
        ]
    )]
    public function update(): void {}

    #[OA\Delete(
        path: '/api/produk/{id}',
        summary: 'Hapus produk (Pengelola)',
        tags: ['Admin - Produk'],
        security: [['bearerAuth' => []]],
        parameters: [new OA\Parameter(name: 'id', in: 'path', required: true, schema: new OA\Schema(type: 'integer'))],
        responses: [
            new OA\Response(response: 200, description: 'Produk berhasil dihapus'),
            new OA\Response(response: 401, description: 'Unauthorized', content: new OA\JsonContent(ref: '#/components/schemas/ErrorEnvelope')),
            new OA\Response(response: 403, description: 'Forbidden (hanya pengelola)', content: new OA\JsonContent(ref: '#/components/schemas/ErrorEnvelope')),
            new OA\Response(response: 404, description: 'Produk tidak ditemukan', content: new OA\JsonContent(ref: '#/components/schemas/ErrorEnvelope')),
            new OA\Response(response: 409, description: 'Produk masih terkait dengan pesanan aktif', content: new OA\JsonContent(ref: '#/components/schemas/ErrorEnvelope')),
        ]
    )]
    public function destroy(): void {}

    #[OA\Delete(
        path: '/api/produk/{id}/gambar',
        summary: 'Hapus gambar produk (Pengelola)',
        tags: ['Admin - Produk'],
        security: [['bearerAuth' => []]],
        parameters: [new OA\Parameter(name: 'id', in: 'path', required: true, schema: new OA\Schema(type: 'integer'))],
        responses: [
            new OA\Response(response: 200, description: 'Gambar produk berhasil dihapus'),
            new OA\Response(response: 401, description: 'Unauthorized', content: new OA\JsonContent(ref: '#/components/schemas/ErrorEnvelope')),
            new OA\Response(response: 403, description: 'Forbidden', content: new OA\JsonContent(ref: '#/components/schemas/ErrorEnvelope')),
            new OA\Response(response: 404, description: 'Produk tidak ditemukan', content: new OA\JsonContent(ref: '#/components/schemas/ErrorEnvelope')),
        ]
    )]
    public function hapusGambar(): void {}
}
