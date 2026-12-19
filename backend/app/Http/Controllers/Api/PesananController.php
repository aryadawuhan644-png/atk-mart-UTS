<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Pesanan;
use App\Models\Produk;
use App\Models\RiwayatStatusPesanan;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

class PesananController extends Controller
{
    /**
     * Format ringkasan pesanan untuk daftar riwayat.
     */
    public static function formatPesananSummary(Pesanan $pesanan): array
    {
        $isRefundBerhasil = ($pesanan->status_pembayaran ?? '') === 'direfund'
            || ($pesanan->pembayaran?->status_refund ?? '') === 'berhasil';

        return [
            'id' => (int) $pesanan->id,
            'nomor_pesanan' => (string) $pesanan->nomor_pesanan,
            'status' => (string) $pesanan->status,
            'status_proses_tampilan' => $isRefundBerhasil ? 'refund_berhasil' : (string) $pesanan->status,
            'status_pembayaran' => (string) ($pesanan->status_pembayaran ?? 'belum_dibayar'),
            'status_refund' => $pesanan->pembayaran?->status_refund,
            'subtotal' => (int) $pesanan->subtotal,
            'ongkos_kirim' => (int) $pesanan->ongkos_kirim,
            'total' => (int) $pesanan->total,
            'nama_penerima' => (string) $pesanan->nama_penerima,
            'kurir' => $pesanan->kurir ? (string) $pesanan->kurir->nama : self::labelKurirRajaOngkir($pesanan),
            'wilayah' => $pesanan->wilayah ? (string) $pesanan->wilayah->nama : null,
            'metode_pembayaran' => $pesanan->metodePembayaran
                ? (in_array($pesanan->metodePembayaran->kode, ['transfer_manual', 'va'], true)
                    ? 'Virtual Account'
                    : (string) $pesanan->metodePembayaran->nama)
                : null,
            'jumlah_item' => (int) $pesanan->detail->sum('jumlah'),
            'created_at' => $pesanan->created_at ? $pesanan->created_at->format('Y-m-d H:i:s') : null,
        ];
    }

    /**
     * Format detail lengkap pesanan beserta snapshot dan riwayat status.
     */
    public static function formatPesananDetail(Pesanan $pesanan): array
    {
        $isRefundBerhasil = ($pesanan->status_pembayaran ?? '') === 'direfund'
            || ($pesanan->pembayaran?->status_refund ?? '') === 'berhasil';

        return [
            'id' => (int) $pesanan->id,
            'nomor_pesanan' => (string) $pesanan->nomor_pesanan,
            'status' => (string) $pesanan->status,
            'status_proses_tampilan' => $isRefundBerhasil ? 'refund_berhasil' : (string) $pesanan->status,
            'status_pembayaran' => (string) ($pesanan->status_pembayaran ?? 'belum_dibayar'),
            'status_refund' => $pesanan->pembayaran?->status_refund,
            'nama_penerima' => (string) $pesanan->nama_penerima,
            'alamat' => (string) $pesanan->alamat,
            'kota' => (string) $pesanan->kota,
            'wilayah' => $pesanan->wilayah ? [
                'id' => (int) $pesanan->wilayah->id,
                'nama' => (string) $pesanan->wilayah->nama,
                'kota' => (string) $pesanan->wilayah->kota,
            ] : null,
            'kurir' => $pesanan->kurir ? [
                'id' => (int) $pesanan->kurir->id,
                'nama' => (string) $pesanan->kurir->nama,
            ] : ($pesanan->rajaongkir_courier ? [
                'id' => 0,
                'nama' => self::labelKurirRajaOngkir($pesanan),
            ] : null),
            'metode_pembayaran' => $pesanan->metodePembayaran ? [
                'id' => (int) $pesanan->metodePembayaran->id,
                'kode' => (string) $pesanan->metodePembayaran->kode,
                'nama' => in_array($pesanan->metodePembayaran->kode, ['transfer_manual', 'va'], true)
                    ? 'Virtual Account'
                    : (string) $pesanan->metodePembayaran->nama,
            ] : null,
            'subtotal' => (int) $pesanan->subtotal,
            'ongkos_kirim' => (int) $pesanan->ongkos_kirim,
            'total' => (int) $pesanan->total,
            'diterima_at' => $pesanan->status === 'selesai'
                ? $pesanan->riwayatStatus->firstWhere('status_baru', 'selesai')?->created_at?->toIso8601String()
                : null,
            'admin_whatsapp' => config('payment.admin_whatsapp', ''),
            'created_at' => $pesanan->created_at ? $pesanan->created_at->format('Y-m-d H:i:s') : null,
            'items' => $pesanan->detail->map(function ($d) {
                return [
                    'id' => (int) $d->id,
                    'produk_id' => $d->produk_id ? (int) $d->produk_id : null,
                    'nama_produk' => (string) $d->nama_produk,
                    'harga_normal' => (int) $d->harga_normal,
                    'harga_satuan' => (int) $d->harga_satuan,
                    'jumlah' => (int) $d->jumlah,
                    'subtotal' => (int) $d->subtotal,
                    'menunggu_stok' => (bool) $d->menunggu_stok,
                ];
            })->values()->all(),
            'riwayat_status' => self::buildCombinedTimeline($pesanan),
        ];
    }

    private static function labelKurirRajaOngkir(Pesanan $pesanan): ?string
    {
        if (!$pesanan->rajaongkir_courier) {
            return null;
        }

        return trim(strtoupper((string) $pesanan->rajaongkir_courier) . ' ' . (string) $pesanan->rajaongkir_service);
    }

    private static function buildCombinedTimeline(Pesanan $pesanan): array
    {
        $events = $pesanan->riwayatStatus->map(function ($r) {
            return [
                'id' => (int) $r->id,
                'status_lama' => $r->status_lama,
                'status_baru' => (string) $r->status_baru,
                'aktor' => (string) $r->aktor,
                'catatan' => $r->catatan,
                'created_at' => $r->created_at ? $r->created_at->format('Y-m-d H:i:s') : null,
            ];
        })->values()->all();

        $refund = $pesanan->pembayaran?->refund;
        if ($refund) {
            if ($refund->created_at) {
                $events[] = [
                    'id' => 1000000 + (int) $refund->id,
                    'status_lama' => null,
                    'status_baru' => 'refund_diajukan',
                    'aktor' => 'pembeli',
                    'catatan' => 'Pembeli mengajukan pengembalian dana' . ($refund->alasan ? ': ' . $refund->alasan : '.'),
                    'created_at' => $refund->created_at->format('Y-m-d H:i:s'),
                ];
            }
            if ($refund->diproses_at) {
                $events[] = [
                    'id' => 2000000 + (int) $refund->id,
                    'status_lama' => 'refund_diajukan',
                    'status_baru' => 'refund_diproses',
                    'aktor' => 'pengelola',
                    'catatan' => 'Pengelola menyetujui dan mulai memproses pengembalian dana.',
                    'created_at' => $refund->diproses_at->format('Y-m-d H:i:s'),
                ];
            }
            if ($refund->selesai_at && in_array($refund->status, [\App\Models\Refund::STATUS_BERHASIL, \App\Models\Refund::STATUS_DITOLAK], true)) {
                $isOk = $refund->status === \App\Models\Refund::STATUS_BERHASIL;
                $events[] = [
                    'id' => 3000000 + (int) $refund->id,
                    'status_lama' => 'refund_diproses',
                    'status_baru' => $isOk ? 'refund_berhasil' : 'refund_ditolak',
                    'aktor' => 'pengelola',
                    'catatan' => $isOk
                        ? 'Dana berhasil dikembalikan kepada pembeli.'
                        : ('Pengajuan refund ditolak' . ($refund->alasan_penolakan ? ': ' . $refund->alasan_penolakan : '.')),
                    'created_at' => $refund->selesai_at->format('Y-m-d H:i:s'),
                ];
            }
        }

        usort($events, function (array $a, array $b) {
            return strcmp((string) ($a['created_at'] ?? ''), (string) ($b['created_at'] ?? ''));
        });

        return array_values($events);
    }

    /**
     * Endpoint 12: GET /api/pesanan
     * Menampilkan riwayat pesanan (terbaru lebih dahulu).
     */
    public function index(Request $request): JsonResponse
    {
        $pelangganId = (int) $request->attributes->get('pelanggan_id', 1);
        $role = (string) $request->attributes->get('auth_role', 'pembeli');

        $query = Pesanan::with(['kurir', 'wilayah', 'metodePembayaran', 'detail.ulasan', 'pembayaran'])->orderBy('created_at', 'desc');

        if ($role === 'pembeli') {
            $query->where('pelanggan_id', $pelangganId);
        }

        $orders = $query->get();

        return response()->json([
            'status' => 'sukses',
            'code' => '200',
            'message' => 'Riwayat pesanan berhasil diambil',
            'data' => $orders->map(fn($p) => self::formatPesananSummary($p))->values()->all(),
        ], 200);
    }

    /**
     * Endpoint 13: GET /api/pesanan/{id}
     * Menampilkan detail pesanan lengkap beserta snapshot harga dan riwayat status.
     */
    public function show(Request $request, int $id): JsonResponse
    {
        $pelangganId = (int) $request->attributes->get('pelanggan_id', 1);
        $role = (string) $request->attributes->get('auth_role', 'pembeli');

        $query = Pesanan::with(['kurir', 'wilayah', 'metodePembayaran', 'detail.ulasan', 'riwayatStatus'])->where('id', $id);

        if ($role === 'pembeli') {
            $query->where('pelanggan_id', $pelangganId);
        }

        $pesanan = $query->first();

        if (!$pesanan) {
            $otherOrder = Pesanan::find($id);
            if ($otherOrder && $role === 'pembeli' && $otherOrder->pelanggan_id !== $pelangganId) {
                return response()->json([
                    'status' => 'gagal',
                    'code' => '403',
                    'message' => 'Akses ditolak: Anda tidak memiliki akses ke pesanan pelanggan lain',
                    'data' => null,
                ], 403);
            }

            return response()->json([
                'status' => 'gagal',
                'code' => '404',
                'message' => 'Pesanan tidak ditemukan',
                'data' => null,
            ], 404);
        }

        return response()->json([
            'status' => 'sukses',
            'code' => '200',
            'message' => 'Detail pesanan berhasil diambil',
            'data' => self::formatPesananDetail($pesanan),
        ], 200);
    }

    /**
     * Endpoint 14: PATCH /api/pesanan/{id}/status
     * Memperbarui status pesanan sesuai matriks transisi sah dan hak akses role (Bagian 15.2).
     */
    public function updateStatus(Request $request, int $id): JsonResponse
    {
        $validated = $request->validate([
            'status' => 'required|string|in:menunggu_stok,menunggu_pembayaran,menunggu_konfirmasi,dibayar,diproses,dikirim,selesai,dibatalkan',
            'catatan' => 'nullable|string|max:255',
        ]);

        $pelangganId = (int) $request->attributes->get('pelanggan_id', 1);
        $role = (string) $request->attributes->get('auth_role', 'pembeli');

        $query = Pesanan::with('detail')->where('id', $id);
        if ($role === 'pembeli') {
            $query->where('pelanggan_id', $pelangganId);
        }

        $pesanan = $query->first();

        if (!$pesanan) {
            $otherOrder = Pesanan::find($id);
            if ($otherOrder && $role === 'pembeli' && $otherOrder->pelanggan_id !== $pelangganId) {
                return response()->json([
                    'status' => 'gagal',
                    'code' => '403',
                    'message' => 'Akses ditolak: Anda tidak memiliki akses ke pesanan pelanggan lain',
                    'data' => null,
                ], 403);
            }

            return response()->json([
                'status' => 'gagal',
                'code' => '404',
                'message' => 'Pesanan tidak ditemukan',
                'data' => null,
            ], 404);
        }

        $statusLama = $pesanan->status;
        $statusBaru = $validated['status'];

        if ($statusLama === $statusBaru) {
            return response()->json([
                'status' => 'sukses',
                'code' => '200',
                'message' => 'Status pesanan tidak berubah',
                'data' => [
                    'pesanan_id' => (int) $pesanan->id,
                    'nomor_pesanan' => (string) $pesanan->nomor_pesanan,
                    'status_lama' => (string) $statusLama,
                    'status_baru' => (string) $statusBaru,
                ],
            ], 200);
        }

        // Matriks transisi sah sesuai PRD Bagian 15.2
        $allowedTransitions = [
            'menunggu_stok' => [
                'menunggu_pembayaran' => ['pengelola'],
                'menunggu_konfirmasi' => ['pengelola'],
                'dibatalkan' => ['pembeli', 'pengelola'],
            ],
            'menunggu_pembayaran' => [
                'menunggu_konfirmasi' => ['pembeli'],
                'dibatalkan' => ['pembeli', 'pengelola'],
            ],
            'menunggu_konfirmasi' => [
                'dibayar' => ['pengelola'],
                'diproses' => ['pengelola'],
                'dibatalkan' => ['pengelola'],
            ],
            'dibayar' => [
                'diproses' => ['pengelola'],
            ],
            'diproses' => [
                'dikirim' => ['pengelola'],
            ],
            'dikirim' => [
                'selesai' => ['pengelola', 'pembeli'],
            ],
        ];

        // 1. Validasi legalitas perpindahan status
        if (!isset($allowedTransitions[$statusLama][$statusBaru])) {
            return response()->json([
                'status' => 'gagal',
                'code' => '409',
                'message' => "Transisi status dari '{$statusLama}' ke '{$statusBaru}' tidak diizinkan",
                'data' => null,
            ], 409);
        }

        // 2. Validasi wewenang role untuk transisi tersebut
        $allowedRoles = $allowedTransitions[$statusLama][$statusBaru];
        if (!in_array($role, $allowedRoles, true)) {
            return response()->json([
                'status' => 'gagal',
                'code' => '403',
                'message' => "Role '{$role}' tidak memiliki wewenang untuk mengubah status ke '{$statusBaru}'",
                'data' => null,
            ], 403);
        }

        DB::transaction(function () use ($pesanan, $statusLama, $statusBaru, $role, $request) {
            // Jika pesanan dibatalkan, pulihkan stok yang sempat direservasi
            if ($statusBaru === 'dibatalkan') {
                foreach ($pesanan->detail as $detail) {
                    if ($detail->stok_dikurangi > 0 && $detail->produk_id) {
                        $prod = Produk::find($detail->produk_id);
                        if ($prod) {
                            $prod->increment('stok', $detail->stok_dikurangi);
                        }
                    }
                }
                app(\App\Services\VoucherService::class)->releaseUsageForOrder($pesanan);
            }

            // Jika menunggu_stok berpindah ke menunggu_pembayaran atau menunggu_konfirmasi, tandai item tidak menunggu stok lagi
            // dan catat stok_dikurangi tanpa memotong stok produk lagi (mencegah double deduction)
            if ($statusLama === 'menunggu_stok' && in_array($statusBaru, ['menunggu_pembayaran', 'menunggu_konfirmasi'], true)) {
                foreach ($pesanan->detail as $detail) {
                    if ($detail->menunggu_stok) {
                        $detail->menunggu_stok = false;
                        $detail->stok_dikurangi = (int) $detail->jumlah;
                        $detail->save();
                    }
                }
            }

            $pesanan->status = $statusBaru;
            $pesanan->save();

            $catatanStatus = $request->catatan ?: "Status diperbarui menjadi {$statusBaru} oleh {$role}";
            RiwayatStatusPesanan::create([
                'pesanan_id' => $pesanan->id,
                'status_lama' => $statusLama,
                'status_baru' => $statusBaru,
                'aktor' => $role,
                'catatan' => $catatanStatus,
            ]);

            if ($statusLama !== $statusBaru) {
                $statusEvent = new \App\Events\OrderStatusChanged(
                    pesananId: (int) $pesanan->id,
                    nomorPesanan: (string) $pesanan->nomor_pesanan,
                    pelangganId: (int) $pesanan->pelanggan_id,
                    statusLama: (string) $statusLama,
                    statusBaru: (string) $statusBaru,
                    aktor: (string) $role,
                    catatan: $catatanStatus,
                );
                event($statusEvent);
            }
        });

        return response()->json([
            'status' => 'sukses',
            'code' => '200',
            'message' => 'Status pesanan berhasil diperbarui',
            'data' => [
                'pesanan_id' => (int) $pesanan->id,
                'nomor_pesanan' => (string) $pesanan->nomor_pesanan,
                'status_lama' => (string) $statusLama,
                'status_baru' => (string) $statusBaru,
            ],
        ], 200);
    }

    /**
     * Pembeli membatalkan pesanan yang belum dibayar.
     */
    public function cancel(Request $request, int $id): JsonResponse
    {
        $pelangganId = (int) $request->attributes->get('pelanggan_id', 0);

        return DB::transaction(function () use ($id, $pelangganId) {
            $pesanan = Pesanan::with(['detail', 'pembayaran'])->where('id', $id)->lockForUpdate()->first();
            if (!$pesanan) {
                return response()->json(['status' => 'gagal', 'message' => 'Pesanan tidak ditemukan.'], 404);
            }

            if ((int) $pesanan->pelanggan_id !== $pelangganId) {
                return response()->json(['status' => 'gagal', 'message' => 'Anda tidak memiliki akses ke pesanan ini.'], 403);
            }

            if ($pesanan->status === 'dibatalkan') {
                return response()->json(['status' => 'gagal', 'message' => 'Pesanan sudah dibatalkan sebelumnya.'], 422);
            }

            if ($pesanan->status_pembayaran === 'dibayar' || in_array($pesanan->status, ['diproses', 'dikirim', 'selesai'], true)) {
                return response()->json(['status' => 'gagal', 'message' => 'Pesanan yang sudah dibayar atau diproses tidak dapat dibatalkan.'], 422);
            }

            foreach ($pesanan->detail as $detail) {
                if ($detail->produk_id && !$detail->menunggu_stok) {
                    Produk::where('id', $detail->produk_id)->lockForUpdate()->increment('stok', (int) $detail->jumlah);
                }
            }

            $statusLama = $pesanan->status;
            $pesanan->update([
                'status' => 'dibatalkan',
                'status_pembayaran' => 'gagal',
            ]);

            if ($pesanan->pembayaran) {
                if (!empty($pesanan->pembayaran->referensi_transaksi)) {
                    try {
                        $gateway = app(\App\Services\Payment\QrisGatewayInterface::class);
                        $cancelled = $gateway->cancelTransaction($pesanan->pembayaran->referensi_transaksi);
                        if (!$cancelled) {
                            $mtStatus = $gateway->getTransactionStatus($pesanan->pembayaran->referensi_transaksi);
                            $txState = strtolower((string) ($mtStatus['transaction_status'] ?? ''));
                            if (in_array($txState, ['settlement', 'capture'], true)) {
                                $pesanan->pembayaran->update(['status' => 'dibayar', 'paid_at' => now()]);
                                $pesanan->update(['status_pembayaran' => 'dibayar']);
                                return response()->json([
                                    'status' => 'gagal',
                                    'message' => 'Pembayaran sudah diterima oleh Midtrans. Pesanan tidak dapat dibatalkan.',
                                ], 422);
                            }
                        }
                    } catch (\Throwable) {
                        // Tetap lanjutkan pembatalan lokal jika transaksi Midtrans belum dibuat / sudah kedaluwarsa
                    }
                }
                $pesanan->pembayaran->update([
                    'status' => 'gagal',
                    'terkunci' => true,
                ]);
            }

            RiwayatStatusPesanan::create([
                'pesanan_id' => $pesanan->id,
                'status_lama' => $statusLama,
                'status_baru' => 'dibatalkan',
                'aktor' => 'pembeli',
                'catatan' => 'Pesanan dibatalkan oleh pembeli sebelum pembayaran.',
            ]);

            app(\App\Services\VoucherService::class)->releaseUsageForOrder($pesanan);

            if ($statusLama !== 'dibatalkan') {
                $cancelEvent = new \App\Events\OrderStatusChanged(
                    pesananId: (int) $pesanan->id,
                    nomorPesanan: (string) $pesanan->nomor_pesanan,
                    pelangganId: (int) $pesanan->pelanggan_id,
                    statusLama: (string) $statusLama,
                    statusBaru: 'dibatalkan',
                    aktor: 'pembeli',
                    catatan: 'Pesanan dibatalkan oleh pembeli sebelum pembayaran.',
                );
                event($cancelEvent);
            }

            return response()->json([
                'status' => 'sukses',
                'message' => 'Pesanan berhasil dibatalkan.',
                'data' => self::formatPesananDetail($pesanan->fresh(['kurir', 'wilayah', 'metodePembayaran', 'detail', 'riwayatStatus'])),
            ]);
        });
    }
}
