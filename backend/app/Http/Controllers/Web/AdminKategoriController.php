<?php

namespace App\Http\Controllers\Web;

use App\Http\Controllers\Api\ProdukController as ApiProdukController;
use App\Http\Controllers\Controller;
use App\Models\Kategori;
use App\Models\Produk;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\Rule;
use Illuminate\View\View;

class AdminKategoriController extends Controller
{
    public function index(Request $request): View
    {
        $q = trim((string) $request->query('q', ''));

        $query = Kategori::withCount('produks')->orderBy('nama');
        if ($q !== '') {
            $query->where('nama', 'like', '%' . $q . '%');
        }

        $kategoris = $query->get();
        $totalKategori = Kategori::count();

        return view('admin.kategori.index', compact('kategoris', 'q', 'totalKategori'));
    }

    public function store(Request $request): RedirectResponse
    {
        $validated = $request->validate([
            'nama' => ['required', 'string', 'max:80', Rule::unique('kategoris', 'nama')],
        ], [
            'nama.required' => 'Nama kategori wajib diisi.',
            'nama.unique' => 'Nama kategori sudah terdaftar.',
        ]);

        Kategori::create(['nama' => trim($validated['nama'])]);
        Cache::forget(ApiProdukController::KATEGORI_CACHE_KEY);

        return redirect()->route('admin.kategori.index')
            ->with('success', 'Kategori berhasil ditambahkan.');
    }

    public function update(Request $request, Kategori $kategori): RedirectResponse
    {
        $validated = $request->validate([
            'nama' => ['required', 'string', 'max:80', Rule::unique('kategoris', 'nama')->ignore($kategori->id)],
        ], [
            'nama.required' => 'Nama kategori wajib diisi.',
            'nama.unique' => 'Nama kategori sudah digunakan.',
        ]);

        $oldName = $kategori->nama;
        $newName = trim($validated['nama']);

        DB::transaction(function () use ($kategori, $oldName, $newName) {
            $kategori->update(['nama' => $newName]);
            if ($oldName !== $newName) {
                Produk::where('kategori', $oldName)->update(['kategori' => $newName]);
            }
        });

        Cache::forget(ApiProdukController::KATEGORI_CACHE_KEY);

        return redirect()->route('admin.kategori.index')
            ->with('success', 'Kategori berhasil diperbarui.');
    }

    public function destroy(Kategori $kategori): RedirectResponse
    {
        $usedCount = Produk::where('kategori', $kategori->nama)->count();
        if ($usedCount > 0) {
            return back()->withErrors([
                'kategori' => "Kategori '{$kategori->nama}' masih digunakan oleh {$usedCount} produk. Pindahkan produk terlebih dahulu sebelum menghapus kategori.",
            ]);
        }

        $kategori->delete();
        Cache::forget(ApiProdukController::KATEGORI_CACHE_KEY);

        return redirect()->route('admin.kategori.index')
            ->with('success', 'Kategori berhasil dihapus.');
    }
}
