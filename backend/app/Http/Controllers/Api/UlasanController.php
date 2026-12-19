<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\PesananDetail;
use App\Models\UlasanFoto;
use App\Models\UlasanProduk;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Storage;

class UlasanController extends Controller
{
    public function indexByProduk(Request $request, int $produkId): JsonResponse
    {
        $baseQuery = UlasanProduk::where('produk_id', $produkId)
            ->where('status_moderasi', UlasanProduk::STATUS_DISETUJUI);

        $totalUlasan = (clone $baseQuery)->count();
        $ratingRataRata = $totalUlasan > 0
            ? round((float) (clone $baseQuery)->avg('rating'), 2)
            : 0.0;

        $query = (clone $baseQuery)->with(['pelanggan', 'fotos'])->latest('id');

        if ($request->filled('rating')) {
            $ratingFilter = (int) $request->query('rating');
            if ($ratingFilter >= 1 && $ratingFilter <= 5) {
                $query->where('rating', $ratingFilter);
            }
        }

        if ($request->boolean('with_photo')) {
            $query->has('fotos');
        }

        $paginated = $query->paginate((int) $request->query('per_page', 10));

        $items = collect($paginated->items())->map(fn (UlasanProduk $u) => [
            'id' => (int) $u->id,
            'produk_id' => (int) $u->produk_id,
            'rating' => (int) $u->rating,
            'komentar' => $u->komentar,
            'nama_pembeli' => $u->pelanggan?->nama ?? 'Pembeli',
            'fotos' => $u->fotos->map(fn (UlasanFoto $f) => [
                'id' => (int) $f->id,
                'url' => $f->url,
            ])->values(),
            'created_at' => $u->created_at?->toIso8601String(),
        ])->values();

        return response()->json([
            'status' => 'sukses',
            'code' => '200',
            'message' => 'Daftar ulasan produk berhasil diambil',
            'data' => [
                'summary' => [
                    'rating_rata_rata' => $ratingRataRata,
                    'total_ulasan' => $totalUlasan,
                ],
                'items' => $items,
                'pagination' => [
                    'current_page' => $paginated->currentPage(),
                    'last_page' => $paginated->lastPage(),
                    'per_page' => $paginated->perPage(),
                    'total' => $paginated->total(),
                ],
            ],
        ]);
    }

    public function store(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'pesanan_detail_id' => 'required|integer|exists:pesanan_detail,id',
            'rating' => 'required|integer|min:1|max:5',
            'komentar' => 'nullable|string|max:2000',
            'fotos' => 'nullable|array|max:5',
            'fotos.*' => 'image|mimes:jpg,jpeg,png,webp|max:2048',
        ]);

        $pelangganId = (int) $request->attributes->get('auth_pelanggan_id', $request->attributes->get('pelanggan_id', 0));

        $detail = PesananDetail::with('pesanan')->find((int) $validated['pesanan_detail_id']);
        if (!$detail || !$detail->pesanan || (int) $detail->pesanan->pelanggan_id !== $pelangganId) {
            return response()->json([
                'status' => 'gagal',
                'code' => '403',
                'message' => 'Anda tidak berhak mengulas item pesanan ini.',
                'data' => null,
            ], 403);
        }

        if ($detail->pesanan->status !== 'selesai') {
            return response()->json([
                'status' => 'gagal',
                'code' => '422',
                'message' => 'Ulasan hanya dapat diberikan setelah pesanan selesai.',
                'data' => null,
            ], 422);
        }

        if (UlasanProduk::where('pesanan_detail_id', $detail->id)->exists()) {
            return response()->json([
                'status' => 'gagal',
                'code' => '409',
                'message' => 'Item pesanan ini sudah pernah diulas.',
                'data' => null,
            ], 409);
        }

        $ulasan = DB::transaction(function () use ($request, $validated, $detail, $pelangganId) {
            $u = UlasanProduk::create([
                'produk_id' => (int) $detail->produk_id,
                'pelanggan_id' => $pelangganId,
                'pesanan_id' => (int) $detail->pesanan_id,
                'pesanan_detail_id' => (int) $detail->id,
                'rating' => (int) $validated['rating'],
                'komentar' => $validated['komentar'] ?? null,
                'status_moderasi' => UlasanProduk::STATUS_DISETUJUI,
            ]);

            if ($request->hasFile('fotos')) {
                foreach ($request->file('fotos') as $file) {
                    $path = $file->store('ulasan', 'public');
                    UlasanFoto::create([
                        'ulasan_produk_id' => $u->id,
                        'path' => $path,
                    ]);
                }
            }

            return $u->load('fotos');
        });

        return response()->json([
            'status' => 'sukses',
            'code' => '201',
            'message' => 'Ulasan berhasil disimpan',
            'data' => [
                'id' => (int) $ulasan->id,
                'produk_id' => (int) $ulasan->produk_id,
                'rating' => (int) $ulasan->rating,
                'komentar' => $ulasan->komentar,
                'fotos' => $ulasan->fotos->map(fn (UlasanFoto $f) => [
                    'id' => (int) $f->id,
                    'url' => $f->url,
                ])->values(),
            ],
        ], 201);
    }

    public function update(Request $request, int $ulasanId): JsonResponse
    {
        $validated = $request->validate([
            'rating' => 'required|integer|min:1|max:5',
            'komentar' => 'nullable|string|max:2000',
            'hapus_foto_ids' => 'nullable|array',
            'hapus_foto_ids.*' => 'integer',
            'fotos' => 'nullable|array|max:5',
            'fotos.*' => 'image|mimes:jpg,jpeg,png,webp|max:2048',
        ]);

        $pelangganId = (int) $request->attributes->get('auth_pelanggan_id', $request->attributes->get('pelanggan_id', 0));

        $ulasan = UlasanProduk::with('fotos')->find($ulasanId);
        if (!$ulasan) {
            return response()->json([
                'status' => 'gagal',
                'code' => '404',
                'message' => 'Ulasan tidak ditemukan.',
                'data' => null,
            ], 404);
        }

        if ((int) $ulasan->pelanggan_id !== $pelangganId) {
            return response()->json([
                'status' => 'gagal',
                'code' => '403',
                'message' => 'Anda tidak berhak mengubah ulasan ini.',
                'data' => null,
            ], 403);
        }

        $hapusIds = array_map('intval', $validated['hapus_foto_ids'] ?? []);
        $remainingCount = $ulasan->fotos->whereNotIn('id', $hapusIds)->count();
        $newCount = $request->hasFile('fotos') ? count($request->file('fotos')) : 0;

        if ($remainingCount + $newCount > 5) {
            return response()->json([
                'status' => 'gagal',
                'code' => '422',
                'message' => 'Maksimal 5 foto per ulasan.',
                'data' => null,
            ], 422);
        }

        DB::transaction(function () use ($request, $validated, $ulasan, $hapusIds) {
            $ulasan->update([
                'rating' => (int) $validated['rating'],
                'komentar' => $validated['komentar'] ?? null,
            ]);

            if (!empty($hapusIds)) {
                $toDelete = UlasanFoto::where('ulasan_produk_id', $ulasan->id)
                    ->whereIn('id', $hapusIds)
                    ->get();
                foreach ($toDelete as $foto) {
                    Storage::disk('public')->delete($foto->path);
                    $foto->delete();
                }
            }

            if ($request->hasFile('fotos')) {
                foreach ($request->file('fotos') as $file) {
                    $path = $file->store('ulasan', 'public');
                    UlasanFoto::create([
                        'ulasan_produk_id' => $ulasan->id,
                        'path' => $path,
                    ]);
                }
            }
        });

        $ulasan->refresh()->load('fotos');

        return response()->json([
            'status' => 'sukses',
            'code' => '200',
            'message' => 'Ulasan berhasil diperbarui',
            'data' => [
                'id' => (int) $ulasan->id,
                'produk_id' => (int) $ulasan->produk_id,
                'rating' => (int) $ulasan->rating,
                'komentar' => $ulasan->komentar,
                'fotos' => $ulasan->fotos->map(fn (UlasanFoto $f) => [
                    'id' => (int) $f->id,
                    'url' => $f->url,
                ])->values(),
            ],
        ]);
    }
}
