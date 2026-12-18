<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\PesananDetail;
use App\Models\Produk;
use App\Models\PromoBanner;
use App\Models\Voucher;
use Illuminate\Http\JsonResponse;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\DB;

class KatalogPromosiController extends Controller
{
    public const CACHE_KEY = 'katalog:promosi:v1';

    public function index(): JsonResponse
    {
        $buildPayload = function (): array {
            $terlarisRows = PesananDetail::query()
                ->join('pesanan', 'pesanan_detail.pesanan_id', '=', 'pesanan.id')
                ->join('produk', 'pesanan_detail.produk_id', '=', 'produk.id')
                ->where('produk.tersedia', true)
                ->whereIn('pesanan.status', ['selesai', 'dibayar', 'diproses', 'dikirim'])
                ->select('produk.id', DB::raw('SUM(pesanan_detail.jumlah) as total_terjual'))
                ->groupBy('produk.id')
                ->orderByDesc('total_terjual')
                ->limit(10)
                ->get();

            $terlarisIds = $terlarisRows->pluck('id')->all();
            $terlarisMap = Produk::whereIn('id', $terlarisIds)->get()->keyBy('id');
            $produkTerlaris = collect($terlarisRows)
                ->map(function ($row) use ($terlarisMap) {
                    $p = $terlarisMap->get($row->id);
                    if (!$p) {
                        return null;
                    }
                    $gambarUrl = $p->gambar ? url("/api/produk/{$p->id}/gambar") : null;

                    return [
                        'id' => (int) $p->id,
                        'nama' => (string) $p->nama,
                        'kategori' => (string) $p->kategori,
                        'harga' => (int) $p->harga,
                        'stok' => (int) $p->stok,
                        'tersedia' => (bool) $p->tersedia,
                        'pre_order' => (bool) $p->pre_order,
                        'gambar' => $gambarUrl,
                        'gambar_url' => $gambarUrl,
                        'total_terjual' => (int) $row->total_terjual,
                    ];
                })
                ->filter()
                ->values()
                ->all();

            $produkTerbaru = Produk::where('tersedia', true)
                ->orderByDesc('created_at')
                ->orderByDesc('id')
                ->limit(10)
                ->get()
                ->map(function (Produk $p) {
                    $gambarUrl = $p->gambar ? url("/api/produk/{$p->id}/gambar") : null;

                    return [
                        'id' => (int) $p->id,
                        'nama' => (string) $p->nama,
                        'kategori' => (string) $p->kategori,
                        'harga' => (int) $p->harga,
                        'stok' => (int) $p->stok,
                        'tersedia' => (bool) $p->tersedia,
                        'pre_order' => (bool) $p->pre_order,
                        'gambar' => $gambarUrl,
                        'gambar_url' => $gambarUrl,
                    ];
                })
                ->values()
                ->all();

            $vouchers = Voucher::availableForBuyer()
                ->orderByDesc('id')
                ->limit(10)
                ->get()
                ->map(fn (Voucher $v) => [
                    'id' => (int) $v->id,
                    'kode' => (string) $v->kode,
                    'nama' => (string) $v->nama,
                    'deskripsi' => $v->deskripsi,
                    'jenis_diskon' => (string) $v->jenis_diskon,
                    'nilai_diskon' => (int) $v->nilai_diskon,
                    'maksimal_potongan' => $v->maksimal_potongan !== null ? (int) $v->maksimal_potongan : null,
                    'minimum_pembelian' => (int) $v->minimum_pembelian,
                    'tanggal_berakhir' => $v->tanggal_berakhir?->toIso8601String(),
                ])
                ->values()
                ->all();

            $banners = PromoBanner::where('aktif', true)
                ->orderBy('urutan')
                ->orderByDesc('id')
                ->get()
                ->map(fn (PromoBanner $b) => [
                    'id' => (int) $b->id,
                    'judul' => (string) $b->judul,
                    'deskripsi' => $b->deskripsi,
                    'gambar_url' => $b->gambar_url,
                    'urutan' => (int) $b->urutan,
                ])
                ->values()
                ->all();

            return [
                'produk_terlaris' => $produkTerlaris,
                'produk_terbaru' => $produkTerbaru,
                'vouchers' => $vouchers,
                'banners' => $banners,
            ];
        };

        $data = app()->environment('testing')
            ? $buildPayload()
            : Cache::remember(self::CACHE_KEY, now()->addSeconds(120), $buildPayload);

        return response()->json([
            'status' => 'sukses',
            'code' => '200',
            'message' => 'Data promosi katalog berhasil diambil',
            'data' => $data,
        ]);
    }
}
