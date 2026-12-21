<?php

namespace App\Http\Controllers\Web;

use App\Http\Controllers\Controller;
use App\Models\Pembayaran;
use App\Models\Pesanan;
use App\Models\PesananDetail;
use App\Models\Produk;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use Illuminate\View\View;
use Symfony\Component\HttpFoundation\StreamedResponse;

class AdminDashboardController extends Controller
{
    public function index(Request $request): View
    {
        $from = $request->query('dari');
        $to = $request->query('sampai');

        $pesananQuery = Pesanan::query();
        if ($from) {
            $pesananQuery->whereDate('created_at', '>=', $from);
        }
        if ($to) {
            $pesananQuery->whereDate('created_at', '<=', $to);
        }

        $stats = [
            'total_produk' => Produk::count(),
            'stok_menipis' => Produk::where('stok', '>', 0)->where('stok', '<=', 5)->count(),
            'stok_habis' => Produk::where('stok', '<=', 0)->count(),
            'total_pesanan' => (clone $pesananQuery)->count(),
            'menunggu_konfirmasi' => (clone $pesananQuery)->where('status', 'menunggu_konfirmasi')->count(),
            'diproses' => (clone $pesananQuery)->where('status', 'diproses')->count(),
            'transaksi_berhasil' => (clone $pesananQuery)->where('status_pembayaran', 'dibayar')->where('status', '!=', 'dibatalkan')->count(),
            'pendapatan' => (int) (clone $pesananQuery)->where('status_pembayaran', 'dibayar')->where('status', '!=', 'dibatalkan')->sum('total'),
        ];

        $pesananTerbaru = Pesanan::with(['metodePembayaran', 'pembayaran'])
            ->orderBy('created_at', 'desc')
            ->limit(8)
            ->get();

        $produkTerlaris = PesananDetail::select('nama_produk', DB::raw('SUM(jumlah) as total_terjual'), DB::raw('SUM(subtotal) as total_omzet'))
            ->groupBy('nama_produk')
            ->orderByDesc('total_terjual')
            ->limit(5)
            ->get();

        $ringkasanMetode = Pembayaran::select('metode_pembayaran_id', DB::raw('COUNT(*) as jumlah'), DB::raw('SUM(nominal) as total_nominal'))
            ->with('metodePembayaran')
            ->where('status', 'dibayar')
            ->groupBy('metode_pembayaran_id')
            ->get();

        return view('admin.dashboard', compact('stats', 'pesananTerbaru', 'produkTerlaris', 'ringkasanMetode', 'from', 'to'));
    }

    public function laporan(Request $request): View
    {
        $from = $request->query('dari', now()->startOfMonth()->toDateString());
        $to = $request->query('sampai', now()->toDateString());

        $baseQuery = Pesanan::with(['metodePembayaran', 'pembayaran'])
            ->whereDate('created_at', '>=', $from)
            ->whereDate('created_at', '<=', $to);

        $transaksiLunas = (clone $baseQuery)
            ->where('status_pembayaran', 'dibayar')
            ->where('status', '!=', 'dibatalkan')
            ->orderByDesc('created_at')
            ->get();

        $ringkasan = [
            'total_pendapatan' => (int) $transaksiLunas->sum('total'),
            'jumlah_lunas' => $transaksiLunas->count(),
            'jumlah_dibatalkan' => (clone $baseQuery)->where('status', 'dibatalkan')->count(),
            'total_pesanan' => (clone $baseQuery)->count(),
        ];

        return view('admin.laporan', compact('transaksiLunas', 'ringkasan', 'from', 'to'));
    }

    public function exportLaporanCsv(Request $request): StreamedResponse
    {
        $from = $request->query('dari', now()->startOfMonth()->toDateString());
        $to = $request->query('sampai', now()->toDateString());

        $rows = Pesanan::with('metodePembayaran')
            ->whereDate('created_at', '>=', $from)
            ->whereDate('created_at', '<=', $to)
            ->where('status_pembayaran', 'dibayar')
            ->where('status', '!=', 'dibatalkan')
            ->orderByDesc('created_at')
            ->get();

        return response()->streamDownload(function () use ($rows) {
            $out = fopen('php://output', 'w');
            fputcsv($out, ['Nomor Pesanan', 'Tanggal', 'Penerima', 'Metode Pembayaran', 'Status Pesanan', 'Total']);
            foreach ($rows as $r) {
                fputcsv($out, [
                    $r->nomor_pesanan,
                    $r->created_at?->format('Y-m-d H:i:s'),
                    $r->nama_penerima,
                    $r->metodePembayaran?->nama ?? '-',
                    $r->status,
                    $r->total,
                ]);
            }
            fclose($out);
        }, "laporan-atk-mart-{$from}-sd-{$to}.csv");
    }

    public function profil(): View
    {
        return view('admin.profil', ['user' => Auth::guard('web')->user()]);
    }

    public function updateProfil(Request $request): RedirectResponse
    {
        $user = Auth::guard('web')->user();

        $validated = $request->validate([
            'name' => ['required', 'string', 'max:120'],
            'email' => ['required', 'email', 'max:150', 'unique:users,email,' . $user->id],
            'current_password' => ['nullable', 'string'],
            'password' => ['nullable', 'string', 'min:8', 'confirmed'],
        ]);

        if (!empty($validated['password'])) {
            if (empty($validated['current_password']) || !Hash::check($validated['current_password'], $user->password)) {
                return back()->withErrors(['current_password' => 'Password saat ini tidak sesuai.']);
            }
            $user->password = Hash::make($validated['password']);
        }

        $user->name = $validated['name'];
        $user->email = $validated['email'];
        $user->save();

        return back()->with('success', 'Profil pengelola berhasil diperbarui.');
    }
}
