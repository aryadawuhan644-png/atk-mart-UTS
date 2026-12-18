<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Voucher;
use App\Models\VoucherUsage;
use App\Services\VoucherService;
use DomainException;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class VoucherController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        $pelangganId = (int) $request->attributes->get('auth_pelanggan_id', $request->attributes->get('pelanggan_id', 0));

        $query = Voucher::availableForBuyer()->orderByDesc('id');
        if ($pelangganId > 0) {
            $query->withCount([
                'usages as buyer_used_count' => function ($q) use ($pelangganId) {
                    $q->where('pelanggan_id', $pelangganId)
                        ->where('status', VoucherUsage::STATUS_DIGUNAKAN);
                },
            ]);
        }

        $vouchers = $query
            ->get()
            ->map(function (Voucher $v) use ($pelangganId) {
                $usedByBuyer = $pelangganId > 0 ? (int) ($v->buyer_used_count ?? 0) : 0;

                return [
                    'id' => (int) $v->id,
                    'kode' => (string) $v->kode,
                    'nama' => (string) $v->nama,
                    'deskripsi' => $v->deskripsi,
                    'jenis_diskon' => (string) $v->jenis_diskon,
                    'nilai_diskon' => (int) $v->nilai_diskon,
                    'maksimal_potongan' => $v->maksimal_potongan !== null ? (int) $v->maksimal_potongan : null,
                    'minimum_pembelian' => (int) $v->minimum_pembelian,
                    'kuota_total' => $v->kuota_total !== null ? (int) $v->kuota_total : null,
                    'kuota_terpakai' => (int) $v->kuota_terpakai,
                    'batas_per_pembeli' => (int) $v->batas_per_pembeli,
                    'sisa_kuota_pembeli' => max(0, (int) $v->batas_per_pembeli - $usedByBuyer),
                    'tanggal_mulai' => $v->tanggal_mulai?->toIso8601String(),
                    'tanggal_berakhir' => $v->tanggal_berakhir?->toIso8601String(),
                ];
            })
            ->values();

        return response()->json([
            'status' => 'sukses',
            'code' => '200',
            'message' => 'Daftar voucher tersedia berhasil diambil',
            'data' => $vouchers,
        ]);
    }

    public function history(Request $request): JsonResponse
    {
        $pelangganId = (int) $request->attributes->get('auth_pelanggan_id', $request->attributes->get('pelanggan_id', 0));
        $now = now();

        $usages = VoucherUsage::with(['voucher', 'pesanan'])
            ->where('pelanggan_id', $pelangganId)
            ->latest('id')
            ->get();

        $mapUsage = fn (VoucherUsage $u) => [
            'id' => (int) $u->id,
            'voucher_id' => (int) $u->voucher_id,
            'kode_voucher' => (string) $u->kode_voucher,
            'nama_voucher' => $u->voucher?->nama ?? $u->kode_voucher,
            'nilai_diskon' => (int) $u->nilai_diskon,
            'status' => (string) $u->status,
            'tanggal_digunakan' => $u->created_at?->toIso8601String(),
            'tanggal_berakhir' => $u->voucher?->tanggal_berakhir?->toIso8601String(),
            'pesanan' => $u->pesanan ? [
                'id' => (int) $u->pesanan->id,
                'nomor_pesanan' => (string) $u->pesanan->nomor_pesanan,
                'status' => (string) $u->pesanan->status,
                'total' => (int) $u->pesanan->total,
            ] : null,
        ];

        $digunakan = $usages->where('status', VoucherUsage::STATUS_DIGUNAKAN)->map($mapUsage)->values();
        $dibatalkan = $usages->where('status', VoucherUsage::STATUS_DIBATALKAN)->map($mapUsage)->values();

        $tersedia = Voucher::availableForBuyer()
            ->orderByDesc('id')
            ->get()
            ->filter(function (Voucher $v) use ($usages) {
                $usedCount = $usages->where('voucher_id', $v->id)
                    ->where('status', VoucherUsage::STATUS_DIGUNAKAN)
                    ->count();
                return $usedCount < (int) $v->batas_per_pembeli;
            })
            ->map(fn (Voucher $v) => [
                'id' => (int) $v->id,
                'kode' => (string) $v->kode,
                'nama' => (string) $v->nama,
                'jenis_diskon' => (string) $v->jenis_diskon,
                'nilai_diskon' => (int) $v->nilai_diskon,
                'maksimal_potongan' => $v->maksimal_potongan !== null ? (int) $v->maksimal_potongan : null,
                'minimum_pembelian' => (int) $v->minimum_pembelian,
                'tanggal_berakhir' => $v->tanggal_berakhir?->toIso8601String(),
            ])
            ->values();

        $kedaluwarsa = Voucher::whereNotNull('tanggal_berakhir')
            ->where('tanggal_berakhir', '<', $now)
            ->orderByDesc('tanggal_berakhir')
            ->get()
            ->map(fn (Voucher $v) => [
                'id' => (int) $v->id,
                'kode' => (string) $v->kode,
                'nama' => (string) $v->nama,
                'jenis_diskon' => (string) $v->jenis_diskon,
                'nilai_diskon' => (int) $v->nilai_diskon,
                'minimum_pembelian' => (int) $v->minimum_pembelian,
                'tanggal_berakhir' => $v->tanggal_berakhir?->toIso8601String(),
            ])
            ->values();

        return response()->json([
            'status' => 'sukses',
            'code' => '200',
            'message' => 'Riwayat voucher berhasil diambil',
            'data' => [
                'tersedia' => $tersedia,
                'digunakan' => $digunakan,
                'kedaluwarsa' => $kedaluwarsa,
                'dibatalkan' => $dibatalkan,
            ],
        ]);
    }

    public function validateCode(Request $request, VoucherService $voucherService): JsonResponse
    {
        $validated = $request->validate([
            'kode_voucher' => 'required|string|max:50',
            'subtotal' => 'required|integer|min:0',
        ]);

        $pelangganId = (int) $request->attributes->get('auth_pelanggan_id', $request->attributes->get('pelanggan_id', 0));

        try {
            $result = $voucherService->validateVoucher(
                (string) $validated['kode_voucher'],
                $pelangganId,
                (int) $validated['subtotal'],
                false
            );

            $v = $result['voucher'];

            return response()->json([
                'status' => 'sukses',
                'code' => '200',
                'message' => 'Voucher valid dan dapat digunakan',
                'data' => [
                    'voucher_id' => (int) $v->id,
                    'kode' => (string) $v->kode,
                    'nama' => (string) $v->nama,
                    'jenis_diskon' => (string) $v->jenis_diskon,
                    'nilai_diskon' => (int) $v->nilai_diskon,
                    'maksimal_potongan' => $v->maksimal_potongan !== null ? (int) $v->maksimal_potongan : null,
                    'minimum_pembelian' => (int) $v->minimum_pembelian,
                    'diskon' => (int) $result['diskon'],
                ],
            ]);
        } catch (DomainException $e) {
            $code = $e->getCode() ?: 422;
            return response()->json([
                'status' => 'gagal',
                'code' => (string) $code,
                'message' => $e->getMessage(),
                'data' => null,
            ], $code);
        }
    }
}
