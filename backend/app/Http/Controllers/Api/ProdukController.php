<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\HargaGrosir;
use App\Models\PesananDetail;
use App\Models\Produk;
use App\Services\ProductImageService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Storage;

class ProdukController extends Controller
{
    public const KATEGORI_CACHE_KEY = 'katalog:kategori:v1';
    /**
     * Format data produk sesuai kontrak PRD (Bagian 10.3).
     */
    public static function formatProduk(Produk $produk): array
    {
        return [
            'id' => (int) $produk->id,
            'nama' => (string) $produk->nama,
            'harga' => (int) $produk->harga,
            'kategori' => (string) $produk->kategori,
            'stok' => (int) $produk->stok,
            'tersedia' => (bool) $produk->tersedia,
            'deskripsi' => $produk->deskripsi !== null
                ? (string) $produk->deskripsi
                : null,

            'gambar' => $produk->gambar
                ? url("/api/produk/{$produk->id}/gambar")
                : null,

            'pre_order' => (bool) $produk->pre_order,

            'estimasi_tersedia' => $produk->estimasi_tersedia
                ? (
                    is_string($produk->estimasi_tersedia)
                        ? substr($produk->estimasi_tersedia, 0, 10)
                        : $produk->estimasi_tersedia->format('Y-m-d')
                )
                : null,

            'harga_grosir' => $produk->hargaGrosir->map(function ($g) {
                return [
                    'min_kuantitas' => (int) $g->min_kuantitas,
                    'harga_satuan' => (int) $g->harga_satuan,
                ];
            })->values()->all(),
        ];
    }

    /**
     * Endpoint 1: GET /api/produk
     * Menampilkan daftar produk dengan filter kategori dan pencarian nama/deskripsi.
     */
    public function index(Request $request): JsonResponse
    {
        $query = Produk::with('hargaGrosir');

        if ($request->filled('kategori')) {
            $query->where('kategori', $request->query('kategori'));
        }

        if ($request->filled('cari')) {
            $cari = $request->query('cari');

            $query->where(function ($q) use ($cari) {
                $q->where('nama', 'like', "%{$cari}%")
                    ->orWhere('deskripsi', 'like', "%{$cari}%");
            });
        }

        $produkPaginator = $query
            ->orderBy('id', 'asc')
            ->paginate(max(1, (int) $request->query('per_page', 10)));

        return response()->json([
            'status' => 'sukses',
            'code' => '200',
            'message' => 'Daftar produk berhasil diambil',
            'data' => $produkPaginator->getCollection()
                ->map(fn($p) => self::formatProduk($p))
                ->values()
                ->all(),
            'current_page' => $produkPaginator->currentPage(),
            'per_page' => $produkPaginator->perPage(),
            'total' => $produkPaginator->total(),
            'last_page' => $produkPaginator->lastPage(),
            'has_more_pages' => $produkPaginator->hasMorePages(),
        ], 200);
    }

    /**
     * Endpoint 2: GET /api/produk/{id}
     * Menampilkan detail satu produk.
     */
    public function kategori(): JsonResponse
    {
        $buildKategori = static fn (): array => \App\Models\Kategori::orderBy('nama')
            ->get(['id', 'nama'])
            ->map(fn ($k) => [
                'id' => (int) $k->id,
                'nama' => (string) $k->nama,
            ])
            ->values()
            ->all();

        $kategoris = app()->environment('testing')
            ? $buildKategori()
            : Cache::remember(self::KATEGORI_CACHE_KEY, now()->addSeconds(300), $buildKategori);

        return response()->json([
            'status' => 'sukses',
            'code' => '200',
            'message' => 'Daftar kategori berhasil diambil',
            'data' => $kategoris,
        ]);
    }

    public function show(int $id): JsonResponse
    {
        $produk = Produk::with('hargaGrosir')->find($id);

        if (!$produk) {
            return response()->json([
                'status' => 'gagal',
                'code' => '404',
                'message' => 'Produk tidak ditemukan',
                'data' => null,
            ], 404);
        }

        return response()->json([
            'status' => 'sukses',
            'code' => '200',
            'message' => 'Detail produk berhasil diambil',
            'data' => self::formatProduk($produk),
        ], 200);
    }

    public function rekomendasi(int $id): JsonResponse
    {
        $produk = Produk::find($id);
        if (!$produk) {
            return response()->json([
                'status' => 'gagal',
                'code' => '404',
                'message' => 'Produk tidak ditemukan',
                'data' => null,
            ], 404);
        }

        $limit = 10;
        $selectedIds = [$produk->id];
        $results = collect();

        $baseFilter = fn ($q) => $q->where('tersedia', true)
            ->where(function ($sub) {
                $sub->where('stok', '>', 0)->orWhere('pre_order', true);
            });

        // 1. Kategori yang sama
        $sameCategory = Produk::with('hargaGrosir')
            ->whereNotIn('id', $selectedIds)
            ->where('kategori', $produk->kategori)
            ->tap($baseFilter)
            ->orderByDesc('id')
            ->limit(6)
            ->get();

        foreach ($sameCategory as $item) {
            $results->push($item);
            $selectedIds[] = $item->id;
        }

        // 2. Produk terlaris
        if ($results->count() < $limit) {
            $needed = $limit - $results->count();
            $bestsellerIds = \App\Models\PesananDetail::query()
                ->join('pesanan', 'pesanan_detail.pesanan_id', '=', 'pesanan.id')
                ->join('produk', 'pesanan_detail.produk_id', '=', 'produk.id')
                ->whereNotIn('produk.id', $selectedIds)
                ->where('produk.tersedia', true)
                ->where(function ($sub) {
                    $sub->where('produk.stok', '>', 0)->orWhere('produk.pre_order', true);
                })
                ->whereIn('pesanan.status', ['selesai', 'dibayar', 'diproses', 'dikirim'])
                ->select('produk.id', \Illuminate\Support\Facades\DB::raw('SUM(pesanan_detail.jumlah) as total_terjual'))
                ->groupBy('produk.id')
                ->orderByDesc('total_terjual')
                ->limit($needed)
                ->pluck('produk.id')
                ->all();

            if (!empty($bestsellerIds)) {
                $bestsellers = Produk::with('hargaGrosir')
                    ->whereIn('id', $bestsellerIds)
                    ->get()
                    ->keyBy('id');
                foreach ($bestsellerIds as $bid) {
                    if ($bestsellers->has($bid)) {
                        $results->push($bestsellers->get($bid));
                        $selectedIds[] = $bid;
                    }
                }
            }
        }

        // 3. Produk aktif terbaru lainnya
        if ($results->count() < $limit) {
            $needed = $limit - $results->count();
            $fallback = Produk::with('hargaGrosir')
                ->whereNotIn('id', $selectedIds)
                ->tap($baseFilter)
                ->orderByDesc('id')
                ->limit($needed)
                ->get();
            foreach ($fallback as $item) {
                $results->push($item);
            }
        }

        return response()->json([
            'status' => 'sukses',
            'code' => '200',
            'message' => 'Rekomendasi produk berhasil diambil',
            'data' => $results->take($limit)->map(fn (Produk $p) => self::formatProduk($p))->values(),
        ]);
    }

    /**
     * Endpoint Publik: GET /api/produk/{id}/gambar
     * Mengembalikan file gambar fisik produk melalui API publik dengan header CORS dan Content-Type yang sesuai.
     */
    public static function syncProductImagesCache(): void
    {
        try {
            $rawMap = Produk::whereNotNull('gambar')->pluck('gambar', 'id')->toArray();
            $map = [];
            foreach ($rawMap as $id => $path) {
                $normalized = ProductImageService::normalizePath($path);
                if ($normalized !== null) {
                    $map[$id] = $normalized;
                }
            }
            @file_put_contents(storage_path('framework/product_images.json'), json_encode($map));
        } catch (\Throwable $e) {}
    }

    public function gambar(Request $request, int $id)
    {
        $produk = Produk::find($id);

        if (!$produk || !$produk->gambar) {
            return response()->json([
                'status' => 'gagal',
                'code' => '404',
                'message' => 'Gambar produk tidak ditemukan',
                'data' => null,
            ], 404);
        }

        $normalizedPath = ProductImageService::normalizePath($produk->gambar);

        if (!$normalizedPath || !Storage::disk('public')->exists($normalizedPath)) {
            return response()->json([
                'status' => 'gagal',
                'code' => '404',
                'message' => 'File gambar tidak ditemukan di server',
                'data' => null,
            ], 404);
        }

        $fullPath = Storage::disk('public')->path($normalizedPath);
        $mimeType = Storage::disk('public')->mimeType($normalizedPath) ?: 'image/jpeg';
        $etag = sprintf('%x-%x', filemtime($fullPath), filesize($fullPath));

        $ifNoneMatch = $request->header('If-None-Match');
        if ($ifNoneMatch && trim($ifNoneMatch, '"') === $etag) {
            return response('', 304, [
                'Cache-Control' => 'public, max-age=86400, must-revalidate',
                'ETag' => '"' . $etag . '"',
            ]);
        }

        self::syncProductImagesCache();

        return response()->file($fullPath, [
            'Content-Type' => $mimeType,
            'Cache-Control' => 'public, max-age=86400, must-revalidate',
            'ETag' => '"' . $etag . '"',
        ]);
    }

    /**
     * Endpoint 3: POST /api/produk
     * Menambahkan produk baru (khusus pengelola).
     */
    public function store(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'nama' => 'required|string|max:255',
            'harga' => 'required|integer|min:1',
            'kategori' => 'required|string|max:100',
            'stok' => 'required|integer|min:0',
            'tersedia' => 'nullable|boolean',
            'deskripsi' => 'nullable|string',
            'pre_order' => 'nullable|boolean',
            'estimasi_tersedia' => 'nullable|date',

            'gambar' => 'nullable|image|mimes:jpg,jpeg,png,webp|max:2048',

            'harga_grosir' => 'nullable|array',
            'harga_grosir.*.min_kuantitas' =>
                'required_with:harga_grosir|integer|min:2',
            'harga_grosir.*.harga_satuan' =>
                'required_with:harga_grosir|integer|min:1',
        ]);

        $gambarBaru = null;
        if ($request->hasFile('gambar')) {
            $gambarBaru = $request->file('gambar')->store('produk', 'public');
            if ($gambarBaru === false) {
                return response()->json([
                    'status' => 'gagal',
                    'code' => '500',
                    'message' => 'Gagal menyimpan file gambar produk',
                    'data' => null,
                ], 500);
            }
        }

        try {
            $produk = DB::transaction(function () use ($validated, $gambarBaru) {
                $dataProduk = [
                    'nama' => $validated['nama'],
                    'harga' => $validated['harga'],
                    'kategori' => $validated['kategori'],
                    'stok' => $validated['stok'],
                    'tersedia' => $validated['tersedia'] ?? true,
                    'deskripsi' => $validated['deskripsi'] ?? null,
                    'pre_order' => $validated['pre_order'] ?? false,
                    'estimasi_tersedia' =>
                        $validated['estimasi_tersedia'] ?? null,

                    'gambar' => $gambarBaru,
                ];

                $created = Produk::create($dataProduk);

                if (!empty($validated['harga_grosir'])) {
                    foreach ($validated['harga_grosir'] as $tier) {
                        HargaGrosir::create([
                            'produk_id' => $created->id,
                            'min_kuantitas' => $tier['min_kuantitas'],
                            'harga_satuan' => $tier['harga_satuan'],
                        ]);
                    }
                }

                return $created->fresh('hargaGrosir');
            });
        } catch (\Throwable $e) {
            if ($gambarBaru) {
                ProductImageService::deleteStoredImage($gambarBaru);
            }
            throw $e;
        }

        self::syncProductImagesCache();
        Cache::forget(KatalogPromosiController::CACHE_KEY);

        return response()->json([
            'status' => 'sukses',
            'code' => '201',
            'message' => 'Produk berhasil dibuat',
            'data' => self::formatProduk($produk),
        ], 201);
    }

    /**
     * Endpoint 4: PUT /api/produk/{id}
     * Memperbarui produk (khusus pengelola).
     */
    public function update(Request $request, int $id): JsonResponse
    {
        $produk = Produk::with('hargaGrosir')->find($id);

        if (!$produk) {
            return response()->json([
                'status' => 'gagal',
                'code' => '404',
                'message' => 'Produk tidak ditemukan',
                'data' => null,
            ], 404);
        }

        $validated = $request->validate([
            'nama' => 'sometimes|required|string|max:255',
            'harga' => 'sometimes|required|integer|min:1',
            'kategori' => 'sometimes|required|string|max:100',
            'stok' => 'sometimes|required|integer|min:0',
            'tersedia' => 'sometimes|boolean',
            'deskripsi' => 'nullable|string',
            'pre_order' => 'sometimes|boolean',
            'estimasi_tersedia' => 'nullable|date',

            'gambar' =>
                'sometimes|nullable|image|mimes:jpg,jpeg,png,webp|max:2048',

            'harga_grosir' => 'nullable|array',
            'harga_grosir.*.min_kuantitas' =>
                'required_with:harga_grosir|integer|min:2',
            'harga_grosir.*.harga_satuan' =>
                'required_with:harga_grosir|integer|min:1',
        ]);

        $gambarLama = $produk->gambar;
        $gambarBaru = null;

        $dataProduk = $validated;

        unset($dataProduk['harga_grosir']);
        unset($dataProduk['gambar']);

        if ($request->hasFile('gambar')) {
            $gambarBaru = $request->file('gambar')
                ->store('produk', 'public');

            if ($gambarBaru === false) {
                return response()->json([
                    'status' => 'gagal',
                    'code' => '500',
                    'message' => 'Gagal menyimpan file gambar produk',
                    'data' => null,
                ], 500);
            }

            $dataProduk['gambar'] = $gambarBaru;
        }

        try {
            $updatedProduk = DB::transaction(function () use (
                $produk,
                $validated,
                $dataProduk
            ) {
                $produk->update($dataProduk);

                if (array_key_exists('harga_grosir', $validated)) {
                    $produk->hargaGrosir()->delete();

                    if (!empty($validated['harga_grosir'])) {
                        foreach ($validated['harga_grosir'] as $tier) {
                            HargaGrosir::create([
                                'produk_id' => $produk->id,
                                'min_kuantitas' => $tier['min_kuantitas'],
                                'harga_satuan' => $tier['harga_satuan'],
                            ]);
                        }
                    }
                }

                return $produk->fresh('hargaGrosir');
            });
        } catch (\Throwable $e) {
            if ($gambarBaru) {
                ProductImageService::deleteStoredImage($gambarBaru);
            }
            throw $e;
        }

        if ($gambarBaru && $gambarLama && ProductImageService::normalizePath($gambarBaru) !== ProductImageService::normalizePath($gambarLama)) {
            ProductImageService::deleteStoredImage($gambarLama);
        }

        self::syncProductImagesCache();
        Cache::forget(KatalogPromosiController::CACHE_KEY);

        return response()->json([
            'status' => 'sukses',
            'code' => '200',
            'message' => 'Produk berhasil diperbarui',
            'data' => self::formatProduk($updatedProduk),
        ], 200);
    }

    /**
     * Endpoint 5: DELETE /api/produk/{id}
     * Menghapus produk (khusus pengelola; ditolak 409 bila pada pesanan aktif).
     */
    public function destroy(int $id): JsonResponse
    {
        $produk = Produk::find($id);

        if (!$produk) {
            return response()->json([
                'status' => 'gagal',
                'code' => '404',
                'message' => 'Produk tidak ditemukan',
                'data' => null,
            ], 404);
        }

        // Cek apakah terkait pesanan aktif
        $activeOrderCount = PesananDetail::where('produk_id', $produk->id)
            ->whereHas('pesanan', function ($q) {
                $q->whereNotIn('status', ['selesai', 'dibatalkan']);
            })
            ->count();

        if ($activeOrderCount > 0) {
            return response()->json([
                'status' => 'gagal',
                'code' => '409',
                'message' =>
                    'Produk tidak dapat dihapus karena masih terkait dengan pesanan yang sedang aktif',
                'data' => null,
            ], 409);
        }

        $gambar = $produk->gambar;

        $produk->delete();

        if ($gambar) {
            ProductImageService::deleteStoredImage($gambar);
        }

        self::syncProductImagesCache();
        Cache::forget(KatalogPromosiController::CACHE_KEY);

        return response()->json([
            'status' => 'sukses',
            'code' => '200',
            'message' => 'Produk berhasil dihapus',
            'data' => null,
        ], 200);
    }

    /**
     * Endpoint: DELETE /api/produk/{id}/gambar
     * Menghapus gambar produk (khusus pengelola).
     */
    public function hapusGambar(int $id): JsonResponse
    {
        $produk = Produk::with('hargaGrosir')->find($id);

        if (!$produk) {
            return response()->json([
                'status' => 'gagal',
                'code' => '404',
                'message' => 'Produk tidak ditemukan',
                'data' => null,
            ], 404);
        }

        if ($produk->gambar) {
            $gambarLama = $produk->gambar;

            $produk->gambar = null;
            $produk->save();

            try {
                ProductImageService::deleteStoredImage($gambarLama);
            } catch (\Throwable $e) {
                // Abaikan jika file fisik sudah tidak ada
            }
        }

        self::syncProductImagesCache();
        Cache::forget(KatalogPromosiController::CACHE_KEY);

        return response()->json([
            'status' => 'sukses',
            'code' => '200',
            'message' => 'Gambar produk berhasil dihapus',
            'data' => self::formatProduk($produk->fresh('hargaGrosir')),
        ], 200);
    }
}