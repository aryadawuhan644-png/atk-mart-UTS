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
            'item_ids' => ['nullable', 'array'],
            'item_ids.*' => ['integer'],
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

        $itemsQuery = Keranjang::with('produk')->where('pelanggan_id', $pelanggan->id);
        if (!empty($validated['item_ids'])) {
            $itemsQuery->whereIn('id', $validated['item_ids']);
        }
        $items = $itemsQuery->get();

        if ($items->isEmpty()) {
            return response()->json([
                'status' => 'gagal',
                'code' => '422',
                'message' => 'Keranjang belanja kosong',
                'data' => null,
            ], 422);
        }

        try {
            $beratTotal = $this->rajaOngkir->cartWeightGrams($items);
        } catch (RuntimeException $e) {
            return response()->json([
                'status' => 'gagal',
                'code' => '422',
                'message' => $e->getMessage(),
                'data' => null,
            ], 422);
        }

        try {
            $resolved = $this->rajaOngkir->resolveAddressDestination($alamat);
            $destinationId = $resolved['destination_id'];
            $originId = $this->rajaOngkir->resolveStoreOriginId();
            $courier = $validated['courier'] ?? 'jne:pos:tiki:sicepat:jnt';
            $services = $this->rajaOngkir->calculateDomesticCost(
                $originId,
                $destinationId,
                $beratTotal,
                $courier
            );

            return response()->json([
                'status' => 'sukses',
                'code' => '200',
                'message' => 'Perhitungan ongkir berhasil',
                'data' => [
                    'origin_id' => $originId,
                    'destination_id' => $destinationId,
                    'destination_source' => $resolved['source'],
                    'latitude' => $resolved['latitude'],
                    'longitude' => $resolved['longitude'],
                    'geocoded' => $resolved['geocoded'],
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
