<?php

namespace App\Http\Controllers\Web;

use App\Http\Controllers\Controller;
use App\Models\UlasanProduk;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Illuminate\View\View;

class AdminUlasanController extends Controller
{
    public function index(Request $request): View
    {
        $query = UlasanProduk::with(['produk', 'pelanggan', 'fotos'])->latest('id');

        if ($request->filled('q')) {
            $q = trim((string) $request->query('q'));
            $query->where(function ($sub) use ($q) {
                $sub->where('komentar', 'like', "%{$q}%")
                    ->orWhereHas('produk', fn ($p) => $p->where('nama', 'like', "%{$q}%"))
                    ->orWhereHas('pelanggan', fn ($c) => $c->where('nama', 'like', "%{$q}%"));
            });
        }

        if ($request->filled('rating')) {
            $rating = (int) $request->query('rating');
            if ($rating >= 1 && $rating <= 5) {
                $query->where('rating', $rating);
            }
        }

        $ulasan = $query->paginate(15)->withQueryString();
        $total = UlasanProduk::count();
        $stats = [
            'total' => $total,
            'rata_rata' => $total > 0 ? round((float) UlasanProduk::avg('rating'), 1) : 0.0,
            'bintang_5' => UlasanProduk::where('rating', 5)->count(),
            'disembunyikan' => UlasanProduk::where('status_moderasi', UlasanProduk::STATUS_DISEMBUNYIKAN)->count(),
        ];

        return view('admin.ulasan.index', compact('ulasan', 'stats'));
    }

    public function moderate(Request $request, UlasanProduk $ulasan): RedirectResponse
    {
        $validated = $request->validate([
            'status_moderasi' => 'required|in:disetujui,disembunyikan',
        ]);

        $ulasan->update(['status_moderasi' => $validated['status_moderasi']]);

        return back()->with('success', 'Status moderasi ulasan berhasil diperbarui.');
    }
}
