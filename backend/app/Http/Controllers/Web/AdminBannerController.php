<?php

namespace App\Http\Controllers\Web;

use App\Http\Controllers\Api\KatalogPromosiController;
use App\Http\Controllers\Controller;
use App\Models\PromoBanner;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Storage;
use Illuminate\View\View;

class AdminBannerController extends Controller
{
    public function index(): View
    {
        $banners = PromoBanner::orderBy('urutan')->orderByDesc('id')->paginate(12);
        $stats = [
            'total' => PromoBanner::count(),
            'aktif' => PromoBanner::where('aktif', true)->count(),
            'nonaktif' => PromoBanner::where('aktif', false)->count(),
        ];

        return view('admin.banners.index', compact('banners', 'stats'));
    }

    public function create(): View
    {
        return view('admin.banners.form', ['banner' => null]);
    }

    public function store(Request $request): RedirectResponse
    {
        $validated = $request->validate([
            'judul' => 'required|string|max:150',
            'deskripsi' => 'nullable|string|max:1000',
            'gambar' => 'required|image|mimes:jpg,jpeg,png,webp|max:2048',
            'urutan' => 'nullable|integer|min:0',
            'aktif' => 'nullable|boolean',
        ]);

        $path = $request->file('gambar')->store('banners', 'public');

        PromoBanner::create([
            'judul' => $validated['judul'],
            'deskripsi' => $validated['deskripsi'] ?? null,
            'gambar' => $path,
            'urutan' => (int) ($validated['urutan'] ?? 0),
            'aktif' => $request->boolean('aktif', true),
        ]);

        Cache::forget(KatalogPromosiController::CACHE_KEY);

        return redirect()->route('admin.banners.index')
            ->with('success', 'Banner promosi berhasil ditambahkan.');
    }

    public function edit(PromoBanner $banner): View
    {
        return view('admin.banners.form', compact('banner'));
    }

    public function update(Request $request, PromoBanner $banner): RedirectResponse
    {
        $validated = $request->validate([
            'judul' => 'required|string|max:150',
            'deskripsi' => 'nullable|string|max:1000',
            'gambar' => 'nullable|image|mimes:jpg,jpeg,png,webp|max:2048',
            'urutan' => 'nullable|integer|min:0',
            'aktif' => 'nullable|boolean',
        ]);

        $path = $banner->gambar;
        if ($request->hasFile('gambar')) {
            $newPath = $request->file('gambar')->store('banners', 'public');
            if ($path) {
                Storage::disk('public')->delete($path);
            }
            $path = $newPath;
        }

        $banner->update([
            'judul' => $validated['judul'],
            'deskripsi' => $validated['deskripsi'] ?? null,
            'gambar' => $path,
            'urutan' => (int) ($validated['urutan'] ?? 0),
            'aktif' => $request->boolean('aktif', true),
        ]);

        Cache::forget(KatalogPromosiController::CACHE_KEY);

        return redirect()->route('admin.banners.index')
            ->with('success', 'Banner promosi berhasil diperbarui.');
    }

    public function toggle(PromoBanner $banner): RedirectResponse
    {
        $banner->update(['aktif' => !$banner->aktif]);
        Cache::forget(KatalogPromosiController::CACHE_KEY);

        return back()->with('success', 'Status banner promosi berhasil diperbarui.');
    }

    public function destroy(PromoBanner $banner): RedirectResponse
    {
        if ($banner->gambar) {
            Storage::disk('public')->delete($banner->gambar);
        }
        $banner->delete();
        Cache::forget(KatalogPromosiController::CACHE_KEY);

        return redirect()->route('admin.banners.index')
            ->with('success', 'Banner promosi berhasil dihapus.');
    }
}
