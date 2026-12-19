<?php

namespace App\Http\Controllers\Web;

use App\Http\Controllers\Api\KatalogPromosiController;
use App\Http\Controllers\Api\ProdukController as ApiProdukController;
use App\Http\Controllers\Controller;
use App\Models\PesananDetail;
use App\Models\Produk;
use App\Services\ProductImageService;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\DB;
use Illuminate\View\View;

class AdminProdukController extends Controller
{
    public function index(Request $request): View
    {
        $q = trim((string) $request->query('q', ''));
        $kategori = trim((string) $request->query('kategori', ''));

        $query = Produk::query()->orderByDesc('created_at')->orderByDesc('id');
        if ($q !== '') {
            $query->where('nama', 'like', "%{$q}%");
        }
        if ($kategori !== '') {
            $query->where('kategori', $kategori);
        }

        $produk = $query->paginate(12)->withQueryString();
        $kategoris = \App\Models\Kategori::orderBy('nama')->pluck('nama');

        return view('admin.produk.index', compact('produk', 'kategoris', 'q', 'kategori'));
    }

    public function store(Request $request): RedirectResponse
    {
        $data = $request->validate([
            'nama' => ['required', 'string', 'max:150'],
            'kategori' => ['required', 'string', 'max:80', \Illuminate\Validation\Rule::exists('kategoris', 'nama')],
            'harga' => ['required', 'integer', 'min:0'],
            'stok' => ['required', 'integer', 'min:0'],
            'berat_gram' => ['required', 'integer', 'min:1'],
            'deskripsi' => ['nullable', 'string'],
            'gambar' => ['nullable', 'image', 'mimes:jpeg,jpg,png,webp', 'max:2048'],
            'tersedia' => ['nullable', 'boolean'],
            'pre_order' => ['nullable', 'boolean'],
        ]);

        $gambarPath = null;
        if ($request->hasFile('gambar')) {
            $processed = app(ProductImageService::class)->processAndStore($request->file('gambar'));
            $gambarPath = $processed['main'];
        }

        try {
            Produk::create([
                'nama' => $data['nama'],
                'kategori' => $data['kategori'],
                'harga' => $data['harga'],
                'stok' => $data['stok'],
                'berat' => $data['berat_gram'],
                'deskripsi' => $data['deskripsi'] ?? null,
                'gambar' => $gambarPath,
                'tersedia' => $request->boolean('tersedia', true),
                'pre_order' => $request->boolean('pre_order', false),
            ]);
        } catch (\Throwable $e) {
            if ($gambarPath) {
                ProductImageService::deleteStoredImage($gambarPath);
            }
            throw $e;
        }

        ApiProdukController::syncProductImagesCache();
        Cache::forget(KatalogPromosiController::CACHE_KEY);

        return redirect()->route('admin.produk.index')->with('success', 'Produk berhasil ditambahkan.');
    }

    public function update(Request $request, int $id): RedirectResponse
    {
        $produk = Produk::findOrFail($id);

        $data = $request->validate([
            'nama' => ['required', 'string', 'max:150'],
            'kategori' => ['required', 'string', 'max:80', \Illuminate\Validation\Rule::exists('kategoris', 'nama')],
            'harga' => ['required', 'integer', 'min:0'],
            'stok' => ['required', 'integer', 'min:0'],
            'berat_gram' => ['nullable', 'integer', 'min:1'],
            'deskripsi' => ['nullable', 'string'],
            'gambar' => ['nullable', 'image', 'mimes:jpeg,jpg,png,webp', 'max:2048'],
        ]);

        $oldGambar = $produk->gambar;
        $newGambar = $oldGambar;
        $uploadedNewGambar = null;
        if ($request->hasFile('gambar')) {
            $processed = app(ProductImageService::class)->processAndStore($request->file('gambar'));
            $newGambar = $processed['main'];
            $uploadedNewGambar = $newGambar;
        }

        try {
            $produk->update([
                'nama' => $data['nama'],
                'kategori' => $data['kategori'],
                'harga' => $data['harga'],
                'stok' => $data['stok'],
                'berat' => $data['berat_gram'] ?? $produk->berat,
                'deskripsi' => $data['deskripsi'] ?? null,
                'gambar' => $newGambar,
                'tersedia' => $request->boolean('tersedia', true),
                'pre_order' => $request->boolean('pre_order'),
            ]);
        } catch (\Throwable $e) {
            if ($uploadedNewGambar) {
                ProductImageService::deleteStoredImage($uploadedNewGambar);
            }
            throw $e;
        }

        if ($uploadedNewGambar !== null && $oldGambar && ProductImageService::normalizePath($uploadedNewGambar) !== ProductImageService::normalizePath($oldGambar)) {
            ProductImageService::deleteStoredImage($oldGambar);
        }

        ApiProdukController::syncProductImagesCache();
        Cache::forget(KatalogPromosiController::CACHE_KEY);

        return redirect()->route('admin.produk.index')->with('success', 'Produk berhasil diperbarui.');
    }

    public function destroy(int $id): RedirectResponse
    {
        $produk = Produk::findOrFail($id);
        $hasOrders = PesananDetail::where('produk_id', $produk->id)->exists();

        if ($hasOrders) {
            $produk->update(['tersedia' => false]);
            ApiProdukController::syncProductImagesCache();
            Cache::forget(KatalogPromosiController::CACHE_KEY);
            return redirect()->route('admin.produk.index')
                ->with('success', 'Produk terhubung dengan transaksi lama sehingga dinonaktifkan (tidak dihapus).');
        }

        $oldGambar = $produk->gambar;
        $produk->delete();

        if ($oldGambar) {
            ProductImageService::deleteStoredImage($oldGambar);
        }

        ApiProdukController::syncProductImagesCache();
        Cache::forget(KatalogPromosiController::CACHE_KEY);

        return redirect()->route('admin.produk.index')->with('success', 'Produk berhasil dihapus.');
    }

    public function kategori(): View
    {
        $kategoris = Produk::select('kategori', DB::raw('COUNT(*) as jumlah_produk'))
            ->groupBy('kategori')
            ->orderBy('kategori')
            ->get();

        return view('admin.kategori.index', compact('kategoris'));
    }

    public function stok(Request $request): View
    {
        $filter = (string) $request->query('filter', 'semua');
        $query = Produk::query()->orderBy('stok', 'asc');

        if ($filter === 'menipis') {
            $query->where('stok', '>', 0)->where('stok', '<=', 5);
        } elseif ($filter === 'habis') {
            $query->where('stok', '<=', 0);
        }

        $produk = $query->paginate(15)->withQueryString();

        return view('admin.stok.index', compact('produk', 'filter'));
    }

    public function adjustStok(Request $request, int $id): RedirectResponse
    {
        $data = $request->validate([
            'jenis' => ['required', 'in:tambah,kurangi'],
            'jumlah' => ['required', 'integer', 'min:1'],
            'alasan' => ['required', 'string', 'max:255'],
        ]);

        return DB::transaction(function () use ($id, $data) {
            $produk = Produk::where('id', $id)->lockForUpdate()->firstOrFail();
            $stokBaru = $data['jenis'] === 'tambah'
                ? $produk->stok + (int) $data['jumlah']
                : $produk->stok - (int) $data['jumlah'];

            if ($stokBaru < 0) {
                return back()->withErrors(['stok' => 'Stok tidak boleh menjadi negatif.']);
            }

            $produk->update(['stok' => $stokBaru]);

            return redirect()->route('admin.stok.index')
                ->with('success', "Stok {$produk->nama} diperbarui menjadi {$stokBaru} ({$data['alasan']}).");
        });
    }
}
