@extends('admin.layout')
@section('title', 'Dashboard Utama')

@section('content')
<form method="GET" class="bg-white p-4 rounded-2xl border border-slate-200 flex flex-wrap items-end gap-3">
    <div>
        <label class="block text-xs text-slate-500 mb-1">Dari Tanggal</label>
        <input type="date" name="dari" value="{{ $from }}" class="rounded-xl border border-slate-300 px-3 py-2 text-sm">
    </div>
    <div>
        <label class="block text-xs text-slate-500 mb-1">Sampai Tanggal</label>
        <input type="date" name="sampai" value="{{ $to }}" class="rounded-xl border border-slate-300 px-3 py-2 text-sm">
    </div>
    <button type="submit" class="px-4 py-2 rounded-xl bg-slate-900 text-white text-sm font-medium">Filter</button>
    <a href="{{ route('admin.dashboard') }}" class="px-4 py-2 rounded-xl border border-slate-300 text-sm">Reset</a>
</form>

<div class="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-4">
    <div class="bg-white p-5 rounded-2xl border border-slate-200">
        <div class="text-xs text-slate-500">Pendapatan Lunas</div>
        <div class="text-2xl font-bold mt-1">Rp {{ number_format($stats['pendapatan'], 0, ',', '.') }}</div>
        <div class="text-xs text-emerald-600 mt-1">{{ $stats['transaksi_berhasil'] }} transaksi dibayar</div>
    </div>
    <div class="bg-white p-5 rounded-2xl border border-slate-200">
        <div class="text-xs text-slate-500">Total Pesanan</div>
        <div class="text-2xl font-bold mt-1">{{ $stats['total_pesanan'] }}</div>
        <div class="text-xs text-amber-600 mt-1">{{ $stats['menunggu_konfirmasi'] }} menunggu konfirmasi • {{ $stats['diproses'] }} diproses</div>
    </div>
    <div class="bg-white p-5 rounded-2xl border border-slate-200">
        <div class="text-xs text-slate-500">Total Produk</div>
        <div class="text-2xl font-bold mt-1">{{ $stats['total_produk'] }}</div>
        <div class="text-xs text-red-600 mt-1">{{ $stats['stok_menipis'] }} menipis • {{ $stats['stok_habis'] }} habis</div>
    </div>
    <div class="bg-white p-5 rounded-2xl border border-slate-200">
        <div class="text-xs text-slate-500">Metode Pembayaran Lunas</div>
        <div class="mt-2 space-y-1 text-xs">
            @forelse ($ringkasanMetode as $m)
                <div class="flex justify-between">
                    <span>{{ $m->metodePembayaran?->nama ?? '-' }}</span>
                    <span class="font-semibold">{{ $m->jumlah }}x</span>
                </div>
            @empty
                <div class="text-slate-400">Belum ada pembayaran lunas</div>
            @endforelse
        </div>
    </div>
</div>

<div class="grid grid-cols-1 lg:grid-cols-3 gap-6">
    <div class="lg:col-span-2 bg-white rounded-2xl border border-slate-200 overflow-hidden">
        <div class="px-5 py-4 border-b border-slate-200 font-semibold">Pesanan Terbaru</div>
        <div class="overflow-x-auto">
            <table class="w-full text-sm text-left">
                <thead class="bg-slate-50 text-xs text-slate-500 uppercase">
                    <tr>
                        <th class="px-4 py-3">Nomor</th>
                        <th class="px-4 py-3">Penerima</th>
                        <th class="px-4 py-3">Metode</th>
                        <th class="px-4 py-3">Bayar</th>
                        <th class="px-4 py-3">Proses</th>
                        <th class="px-4 py-3">Total</th>
                    </tr>
                </thead>
                <tbody class="divide-y divide-slate-100">
                    @forelse ($pesananTerbaru as $p)
                        <tr>
                            <td class="px-4 py-3 font-medium">
                                <a href="{{ route('admin.pesanan.show', $p->id) }}" class="text-blue-600 hover:underline">{{ $p->nomor_pesanan }}</a>
                            </td>
                            <td class="px-4 py-3">{{ $p->nama_penerima }}</td>
                            <td class="px-4 py-3">{{ $p->metodePembayaran?->nama ?? '-' }}</td>
                            @php
                                $isRefunded = ($p->status_pembayaran ?? '') === 'direfund' || ($p->pembayaran?->status_refund ?? '') === 'berhasil';
                            @endphp
                            <td class="px-4 py-3">{{ $isRefunded ? 'REFUND BERHASIL' : strtoupper($p->status_pembayaran ?? 'belum_dibayar') }}</td>
                            <td class="px-4 py-3">{{ $isRefunded ? 'REFUND BERHASIL' : strtoupper($p->status) }}</td>
                            <td class="px-4 py-3 font-semibold">Rp {{ number_format($p->total, 0, ',', '.') }}</td>
                        </tr>
                    @empty
                        <tr><td colspan="6" class="px-4 py-6 text-center text-slate-400">Belum ada pesanan.</td></tr>
                    @endforelse
                </tbody>
            </table>
        </div>
    </div>

    <div class="bg-white rounded-2xl border border-slate-200 p-5">
        <div class="font-semibold mb-3">Produk Terlaris</div>
        <div class="space-y-3 text-sm">
            @forelse ($produkTerlaris as $pt)
                <div class="flex justify-between items-center border-b border-slate-100 pb-2">
                    <div>
                        <div class="font-medium">{{ $pt->nama_produk }}</div>
                        <div class="text-xs text-slate-500">Terjual {{ $pt->total_terjual }}</div>
                    </div>
                    <div class="font-semibold">Rp {{ number_format($pt->total_omzet, 0, ',', '.') }}</div>
                </div>
            @empty
                <div class="text-slate-400 text-sm">Belum ada data penjualan.</div>
            @endforelse
        </div>
    </div>
</div>
@endsection
