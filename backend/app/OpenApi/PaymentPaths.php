<?php

namespace App\OpenApi;

use OpenApi\Attributes as OA;

class PaymentPaths
{
    #[OA\Get(
        path: '/api/pembayaran/rekening',
        summary: 'Informasi rekening tujuan & kontak admin pembayaran',
        tags: ['Pembayaran'],
        security: [['bearerAuth' => []]],
        responses: [
            new OA\Response(response: 200, description: 'Data rekening berhasil diambil'),
            new OA\Response(response: 401, description: 'Unauthorized', content: new OA\JsonContent(ref: '#/components/schemas/ErrorEnvelope')),
        ]
    )]
    public function rekening(): void {}

    #[OA\Get(
        path: '/api/pesanan/{pesananId}/pembayaran',
        summary: 'Status & detail pembayaran pesanan',
        tags: ['Pembayaran'],
        security: [['bearerAuth' => []]],
        parameters: [new OA\Parameter(name: 'pesananId', in: 'path', required: true, schema: new OA\Schema(type: 'integer'))],
        responses: [
            new OA\Response(response: 200, description: 'Detail pembayaran berhasil diambil'),
            new OA\Response(response: 401, description: 'Unauthorized'),
            new OA\Response(response: 403, description: 'Bukan pemilik pesanan'),
            new OA\Response(response: 404, description: 'Pesanan/pembayaran tidak ditemukan'),
        ]
    )]
    public function show(): void {}

    #[OA\Post(
        path: '/api/pesanan/{pesananId}/pembayaran/upload-bukti',
        summary: 'Upload bukti pembayaran (jpg/jpeg/png/webp/pdf, max 2MB)',
        tags: ['Pembayaran'],
        security: [['bearerAuth' => []]],
        parameters: [new OA\Parameter(name: 'pesananId', in: 'path', required: true, schema: new OA\Schema(type: 'integer'))],
        requestBody: new OA\RequestBody(
            required: true,
            content: new OA\MediaType(
                mediaType: 'multipart/form-data',
                schema: new OA\Schema(
                    required: ['bukti'],
                    properties: [
                        new OA\Property(property: 'bukti', type: 'string', format: 'binary'),
                        new OA\Property(property: 'catatan', type: 'string', maxLength: 500, nullable: true),
                    ]
                )
            )
        ),
        responses: [
            new OA\Response(response: 200, description: 'Bukti pembayaran berhasil diunggah'),
            new OA\Response(response: 401, description: 'Unauthorized'),
            new OA\Response(response: 403, description: 'Bukan pemilik pesanan'),
            new OA\Response(response: 404, description: 'Pesanan tidak ditemukan'),
            new OA\Response(response: 422, description: 'Validasi file gagal / pesanan dibatalkan'),
        ]
    )]
    public function uploadBukti(): void {}

    #[OA\Post(
        path: '/api/pesanan/{pesananId}/pembayaran/konfirmasi',
        summary: 'Konfirmasi pembayaran manual oleh pembeli',
        tags: ['Pembayaran'],
        security: [['bearerAuth' => []]],
        parameters: [new OA\Parameter(name: 'pesananId', in: 'path', required: true, schema: new OA\Schema(type: 'integer'))],
        responses: [
            new OA\Response(response: 200, description: 'Konfirmasi pembayaran dikirim ke pengelola'),
            new OA\Response(response: 401, description: 'Unauthorized'),
            new OA\Response(response: 403, description: 'Bukan pemilik pesanan'),
            new OA\Response(response: 404, description: 'Pesanan tidak ditemukan'),
            new OA\Response(response: 422, description: 'Bukti belum diunggah / status tidak valid'),
        ]
    )]
    public function konfirmasi(): void {}

    #[OA\Post(
        path: '/api/pesanan/{pesananId}/pembayaran/qris',
        summary: 'Buat transaksi QRIS Midtrans untuk pesanan',
        tags: ['Pembayaran'],
        security: [['bearerAuth' => []]],
        parameters: [new OA\Parameter(name: 'pesananId', in: 'path', required: true, schema: new OA\Schema(type: 'integer'))],
        responses: [
            new OA\Response(response: 200, description: 'QRIS berhasil dibuat'),
            new OA\Response(response: 401, description: 'Unauthorized'),
            new OA\Response(response: 422, description: 'Status pembayaran tidak memenuhi syarat'),
            new OA\Response(response: 503, description: 'Kredensial Midtrans belum dikonfigurasi'),
        ]
    )]
    public function createQris(): void {}

    #[OA\Post(
        path: '/api/pesanan/{pesananId}/pembayaran/va',
        summary: 'Buat Virtual Account (BCA/BNI/BRI/CIMB/Permata) via Midtrans',
        tags: ['Pembayaran'],
        security: [['bearerAuth' => []]],
        parameters: [new OA\Parameter(name: 'pesananId', in: 'path', required: true, schema: new OA\Schema(type: 'integer'))],
        requestBody: new OA\RequestBody(
            required: true,
            content: new OA\JsonContent(
                required: ['bank'],
                properties: [
                    new OA\Property(property: 'bank', type: 'string', enum: ['bca', 'bni', 'bri', 'cimb', 'permata'], example: 'bca'),
                ]
            )
        ),
        responses: [
            new OA\Response(response: 200, description: 'Nomor Virtual Account berhasil dibuat'),
            new OA\Response(response: 401, description: 'Unauthorized'),
            new OA\Response(response: 422, description: 'Validasi gagal'),
            new OA\Response(response: 503, description: 'Kredensial Midtrans belum dikonfigurasi'),
        ]
    )]
    public function createVa(): void {}

    #[OA\Post(
        path: '/api/pesanan/{pesananId}/pembayaran/sync',
        summary: 'Sinkronisasi status transaksi Midtrans',
        tags: ['Pembayaran'],
        security: [['bearerAuth' => []]],
        parameters: [new OA\Parameter(name: 'pesananId', in: 'path', required: true, schema: new OA\Schema(type: 'integer'))],
        responses: [
            new OA\Response(response: 200, description: 'Status pembayaran disinkronkan'),
            new OA\Response(response: 401, description: 'Unauthorized'),
            new OA\Response(response: 404, description: 'Pesanan/transaksi tidak ditemukan'),
        ]
    )]
    public function syncStatus(): void {}

    #[OA\Post(
        path: '/api/pesanan/{pesananId}/refund',
        summary: 'Ajukan pengembalian dana (refund) untuk pesanan sudah dibayar',
        tags: ['Pembayaran'],
        security: [['bearerAuth' => []]],
        parameters: [new OA\Parameter(name: 'pesananId', in: 'path', required: true, schema: new OA\Schema(type: 'integer'))],
        requestBody: new OA\RequestBody(
            required: true,
            content: new OA\JsonContent(
                required: ['bank_tujuan', 'nomor_rekening', 'atas_nama', 'alasan'],
                properties: [
                    new OA\Property(property: 'bank_tujuan', type: 'string', maxLength: 60, example: 'BCA'),
                    new OA\Property(property: 'nomor_rekening', type: 'string', maxLength: 60, example: '1234567890'),
                    new OA\Property(property: 'atas_nama', type: 'string', maxLength: 120, example: 'Budi Santoso'),
                    new OA\Property(property: 'alasan', type: 'string', maxLength: 500, example: 'Salah pesan variasi'),
                ]
            )
        ),
        responses: [
            new OA\Response(response: 201, description: 'Pengajuan refund berhasil dikirim'),
            new OA\Response(response: 401, description: 'Unauthorized'),
            new OA\Response(response: 422, description: 'Status pesanan tidak memenuhi syarat refund'),
        ]
    )]
    public function ajukanRefund(): void {}

    #[OA\Get(
        path: '/api/pembayaran/{id}/bukti',
        summary: 'Unduh file private bukti pembayaran (pemilik atau pengelola)',
        tags: ['Pembayaran'],
        security: [['bearerAuth' => []]],
        parameters: [new OA\Parameter(name: 'id', in: 'path', required: true, schema: new OA\Schema(type: 'integer'))],
        responses: [
            new OA\Response(response: 200, description: 'File bukti pembayaran'),
            new OA\Response(response: 401, description: 'Unauthorized'),
            new OA\Response(response: 403, description: 'Tidak berhak mengakses bukti pembayaran ini'),
            new OA\Response(response: 404, description: 'File tidak ditemukan'),
        ]
    )]
    public function downloadBukti(): void {}

    #[OA\Post(
        path: '/api/webhooks/qris',
        summary: 'Webhook notifikasi Midtrans (diverifikasi dengan signature_key)',
        tags: ['Pembayaran'],
        responses: [
            new OA\Response(response: 200, description: 'Webhook diproses'),
            new OA\Response(response: 401, description: 'Signature webhook tidak valid'),
        ]
    )]
    public function webhookQris(): void {}

    #[OA\Get(
        path: '/api/admin/pembayaran',
        summary: 'Daftar seluruh pembayaran & antrean verifikasi (Pengelola)',
        tags: ['Admin - Pembayaran'],
        security: [['bearerAuth' => []]],
        responses: [
            new OA\Response(response: 200, description: 'Daftar pembayaran diambil'),
            new OA\Response(response: 401, description: 'Unauthorized'),
            new OA\Response(response: 403, description: 'Akses khusus pengelola'),
        ]
    )]
    public function adminIndex(): void {}

    #[OA\Post(
        path: '/api/admin/pembayaran/{id}/verifikasi',
        summary: 'Setujui atau tolak pembayaran manual (Pengelola)',
        tags: ['Admin - Pembayaran'],
        security: [['bearerAuth' => []]],
        parameters: [new OA\Parameter(name: 'id', in: 'path', required: true, schema: new OA\Schema(type: 'integer'))],
        requestBody: new OA\RequestBody(
            required: true,
            content: new OA\JsonContent(
                required: ['aksi'],
                properties: [
                    new OA\Property(property: 'aksi', type: 'string', enum: ['setuju', 'tolak'], example: 'setuju'),
                    new OA\Property(property: 'alasan', type: 'string', maxLength: 500, nullable: true, example: 'Nominal sesuai mutasi'),
                ]
            )
        ),
        responses: [
            new OA\Response(response: 200, description: 'Pembayaran berhasil diverifikasi'),
            new OA\Response(response: 401, description: 'Unauthorized'),
            new OA\Response(response: 403, description: 'Akses khusus pengelola'),
            new OA\Response(response: 404, description: 'Pembayaran tidak ditemukan'),
            new OA\Response(response: 422, description: 'Validasi gagal / sudah disetujui'),
        ]
    )]
    public function verifikasi(): void {}

    #[OA\Post(
        path: '/api/admin/pembayaran/{id}/pulihkan',
        summary: 'Buka kunci pembayaran yang terkunci karena percobaan gagal (Pengelola)',
        tags: ['Admin - Pembayaran'],
        security: [['bearerAuth' => []]],
        parameters: [new OA\Parameter(name: 'id', in: 'path', required: true, schema: new OA\Schema(type: 'integer'))],
        requestBody: new OA\RequestBody(
            required: true,
            content: new OA\JsonContent(
                required: ['catatan'],
                properties: [new OA\Property(property: 'catatan', type: 'string', maxLength: 500, example: 'Pembeli menghubungi admin untuk upload ulang')]
            )
        ),
        responses: [
            new OA\Response(response: 200, description: 'Pembayaran dipulihkan'),
            new OA\Response(response: 401, description: 'Unauthorized'),
            new OA\Response(response: 403, description: 'Akses khusus pengelola'),
            new OA\Response(response: 404, description: 'Pembayaran tidak ditemukan'),
        ]
    )]
    public function pulihkan(): void {}

    #[OA\Patch(
        path: '/api/admin/pembayaran/{id}/cod-status',
        summary: 'Perbarui status pembayaran COD (Pengelola)',
        tags: ['Admin - Pembayaran'],
        security: [['bearerAuth' => []]],
        parameters: [new OA\Parameter(name: 'id', in: 'path', required: true, schema: new OA\Schema(type: 'integer'))],
        requestBody: new OA\RequestBody(
            required: true,
            content: new OA\JsonContent(
                required: ['status'],
                properties: [
                    new OA\Property(property: 'status', type: 'string', enum: ['dibayar', 'gagal'], example: 'dibayar'),
                    new OA\Property(property: 'catatan', type: 'string', maxLength: 500, nullable: true),
                ]
            )
        ),
        responses: [
            new OA\Response(response: 200, description: 'Status COD diperbarui'),
            new OA\Response(response: 401, description: 'Unauthorized'),
            new OA\Response(response: 403, description: 'Akses khusus pengelola'),
            new OA\Response(response: 404, description: 'Pembayaran tidak ditemukan'),
        ]
    )]
    public function updateCodStatus(): void {}
}
