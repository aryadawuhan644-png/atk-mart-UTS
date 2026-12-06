<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\AlamatPengiriman;
use App\Models\Keranjang;
use App\Models\Pelanggan;
use App\Services\RajaOngkirService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use RuntimeException;

class OngkirController extends Controller
{
    public function __construct(private readonly RajaOngkirService $rajaOngkir)
    {
    }

    public function searchDestination(Request $request): JsonResponse
    {
        $search = trim((string) $request->query('search', ''));
        if ($search === '') {
            return response()->json([
                'status' => 'gagal',
                'code' => '422',
                'message' => 'Parameter search wajib diisi',
                'data' => [],
            ], 422);
        }

        try {
            $results = $this->rajaOngkir->searchDestination($search);
            return response()->json([
                'status' => 'sukses',
                'code' => '200',
                'message' => 'Hasil pencarian tujuan RajaOngkir',
                'data' => $results,
            ]);
        } catch (RuntimeException $e) {
            return response()->json([
                'status' => 'gagal',
                'code' => '502',
                'message' => $e->getMessage(),
                'data' => [],
            ], 502);
        }
    }

    public function calculate(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'alamat_id' => ['required', 'integer', 'exists:alamat_pengiriman,id'],
            'courier' => ['nullable', 'string', 'max:100'],
        ]);

        $user = $request->user();
        $pelanggan = $user->pelanggan ?? Pelanggan::where('user_id', $user->id)->first();
        $alamat = AlamatPengiriman::where('id', (int) $validated['alamat_id'])
            ->where('pelanggan_id', $pelanggan?->id ?? 0)
            ->first();

        if (!$alamat) {
            return response()->json([
                'status' => 'gagal',
                'code' => '404',
                'message' => 'Alamat pengiriman tidak ditemukan',
                'data' => null,
            ], 404);
        }

        if (!$alamat->rajaongkir_destination_id) {
            return response()->json([
                'status' => 'gagal',
                'code' => '422',
                'message' => 'Alamat belum memiliki ID tujuan RajaOngkir yang valid',
                'data' => null,
            ], 422);
        }

        $items = Keranjang::with('produk')
            ->where('pelanggan_id', $pelanggan->id)
            ->get();

        if ($items->isEmpty()) {
            return response()->json([
                'status' => 'gagal',
                'code' => '422',
                'message' => 'Keranjang belanja kosong',
                'data' => null,
            ], 422);
        }

        $beratTotal = 0;
        foreach ($items as $item) {
            if ($item->produk->berat === null || $item->produk->berat <= 0) {
                return response()->json([
                    'status' => 'gagal',
                    'code' => '422',
                    'message' => "Produk '{$item->produk->nama}' belum memiliki data berat (gram).",
                    'data' => null,
                ], 422);
            }
            $beratTotal += ((int) $item->produk->berat) * ((int) $item->jumlah);
        }

        try {
            $originId = $this->rajaOngkir->resolveStoreOriginId();
            $courier = $validated['courier'] ?? 'jne:pos:tiki:sicepat:jnt';
            $services = $this->rajaOngkir->calculateDomesticCost(
                $originId,
                (int) $alamat->rajaongkir_destination_id,
                $beratTotal,
                $courier
            );

            return response()->json([
                'status' => 'sukses',
                'code' => '200',
                'message' => 'Perhitungan ongkir berhasil',
                'data' => [
                    'origin_id' => $originId,
                    'destination_id' => (int) $alamat->rajaongkir_destination_id,
                    'berat_total' => $beratTotal,
                    'services' => $services,
                ],
            ]);
        } catch (RuntimeException $e) {
            return response()->json([
                'status' => 'gagal',
                'code' => '502',
                'message' => $e->getMessage(),
                'data' => null,
            ], 502);
        }
    }
}
