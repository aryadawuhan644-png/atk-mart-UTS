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

        $vouchers = Voucher::availableForBuyer()
            ->orderByDesc('id')
            ->get()
            ->map(function (Voucher $v) use ($pelangganId) {
                $usedByBuyer = $pelangganId > 0
                    ? VoucherUsage::where('voucher_id', $v->id)
                        ->where('pelanggan_id', $pelangganId)
                        ->where('status', VoucherUsage::STATUS_DIGUNAKAN)
                        ->count()
                    : 0;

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
