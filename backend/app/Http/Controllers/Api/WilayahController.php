<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

class WilayahController extends Controller
{
    /**
     * Ambil seluruh kecamatan di Kota Malang dari tabel Laravolt Indonesia.
     */
    public function kecamatanMalang(): JsonResponse
    {
        $kota = DB::table('indonesia_cities')
            ->where('name', 'KOTA MALANG')
            ->first();

        if (!$kota) {
            return response()->json([
                'status' => 'gagal',
                'code' => '404',
                'message' => 'Data Kota Malang tidak ditemukan',
                'data' => [],
            ], 404);
        }

        $kecamatan = DB::table('indonesia_districts')
            ->where('city_code', $kota->code)
            ->orderBy('name')
            ->get(['code', 'name']);

        return response()->json([
            'status' => 'sukses',
            'code' => '200',
            'message' => 'Daftar kecamatan Kota Malang',
            'data' => [
                'provinsi' => 'JAWA TIMUR',
                'kota' => 'KOTA MALANG',
                'kecamatan' => $kecamatan,
            ],
        ]);
    }

    /**
     * Ambil kelurahan sesuai kecamatan Kota Malang yang dipilih.
     */
    public function kelurahanMalang(Request $request): JsonResponse
    {
        $districtCode = (string) $request->query('district_code', '');
        if ($districtCode === '') {
            return response()->json([
                'status' => 'gagal',
                'code' => '422',
                'message' => 'Parameter district_code wajib diisi',
                'data' => [],
            ], 422);
        }

        $kota = DB::table('indonesia_cities')->where('name', 'KOTA MALANG')->first();
        $district = DB::table('indonesia_districts')
            ->where('code', $districtCode)
            ->where('city_code', $kota?->code ?? '')
            ->first();

        if (!$district) {
            return response()->json([
                'status' => 'gagal',
                'code' => '422',
                'message' => 'Kecamatan harus berada di wilayah Kota Malang',
                'data' => [],
            ], 422);
        }

        $kelurahan = DB::table('indonesia_villages')
            ->where('district_code', $districtCode)
            ->orderBy('name')
            ->get(['code', 'name']);

        return response()->json([
            'status' => 'sukses',
            'code' => '200',
            'message' => 'Daftar kelurahan di ' . $district->name,
            'data' => $kelurahan,
        ]);
    }
}
