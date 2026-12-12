<?php

namespace App\Http\Controllers\Web;

use App\Http\Controllers\Controller;
use App\Models\UlasanProduk;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Illuminate\View\View;

class AdminUlasanController extends Controller
{
    public function index(): View
    {
        $ulasan = UlasanProduk::with(['produk', 'pelanggan', 'fotos'])
            ->latest('id')
            ->paginate(15);

        return view('admin.ulasan.index', compact('ulasan'));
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
