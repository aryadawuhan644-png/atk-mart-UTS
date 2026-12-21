<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Produk;
use App\Models\Wishlist;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class WishlistController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        $pelangganId = (int) $request->attributes->get('auth_pelanggan_id', $request->attributes->get('pelanggan_id', 0));

        $items = Wishlist::with('produk')
            ->where('pelanggan_id', $pelangganId)
            ->latest('id')
            ->get()
            ->filter(fn (Wishlist $w) => $w->produk !== null)
            ->map(function (Wishlist $w) {
                $p = $w->produk;
                $gambarUrl = $p->gambar ? url("/api/produk/{$p->id}/gambar") : null;

                return [
                    'id' => (int) $w->id,
                    'produk_id' => (int) $p->id,
                    'created_at' => $w->created_at?->toIso8601String(),
                    'produk' => [
                        'id' => (int) $p->id,
                        'nama' => (string) $p->nama,
                        'kategori' => (string) $p->kategori,
                        'harga' => (int) $p->harga,
                        'stok' => (int) $p->stok,
                        'tersedia' => (bool) $p->tersedia,
                        'pre_order' => (bool) $p->pre_order,
                        'gambar' => $gambarUrl,
                        'gambar_url' => $gambarUrl,
                    ],
                ];
            })
            ->values();

        return response()->json([
            'status' => 'sukses',
            'code' => '200',
            'message' => 'Daftar favorit berhasil diambil',
            'data' => $items,
        ]);
    }

    public function store(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'produk_id' => 'required|integer|exists:produk,id',
        ]);

        $pelangganId = (int) $request->attributes->get('auth_pelanggan_id', $request->attributes->get('pelanggan_id', 0));
        $produkId = (int) $validated['produk_id'];

        $wishlist = Wishlist::firstOrCreate([
            'pelanggan_id' => $pelangganId,
            'produk_id' => $produkId,
        ]);

        $isNew = $wishlist->wasRecentlyCreated;

        return response()->json([
            'status' => 'sukses',
            'code' => $isNew ? '201' : '200',
            'message' => $isNew ? 'Produk ditambahkan ke favorit' : 'Produk sudah ada di favorit',
            'data' => [
                'id' => (int) $wishlist->id,
                'produk_id' => (int) $wishlist->produk_id,
            ],
        ], $isNew ? 201 : 200);
    }

    public function destroy(Request $request, int $produkId): JsonResponse
    {
        $pelangganId = (int) $request->attributes->get('auth_pelanggan_id', $request->attributes->get('pelanggan_id', 0));

        Wishlist::where('pelanggan_id', $pelangganId)
            ->where('produk_id', $produkId)
            ->delete();

        return response()->json([
            'status' => 'sukses',
            'code' => '200',
            'message' => 'Produk dihapus dari favorit',
            'data' => [
                'produk_id' => $produkId,
            ],
        ]);
    }
}
