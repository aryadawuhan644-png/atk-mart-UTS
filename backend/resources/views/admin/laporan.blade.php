@extends('admin.layout')
@section('title', 'Laporan Penjualan')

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
    <button type="submit" class="px-4 py-2 rounded-xl bg-slate-900 text-white text-sm font-medium">Terapkan</button>
    <a href="{{ route('admin.laporan.export', ['dari' => $from, 'sampai' => $to]) }}" class="px-4 py-2 rounded-xl border border-slate-300 text-sm font-medium">Ekspor CSV</a>
</form>

<div class="grid grid-cols-1 sm:grid-cols-3 gap-4">
    <div class="bg-white p-5 rounded-2xl border border-slate-200">
        <div class="text-xs text-slate-500">Total Pendapatan Lunas</div>
        <div class="text-2xl font-bold mt-1">Rp {{ number_format($ringkasan['total_pendapatan'], 0, ',', '.') }}</div>
    </div>
    <div class="bg-white p-5 rounded-2xl border border-slate-200">
        <div class="text-xs text-slate-500">Transaksi Lunas</div>
        <div class="text-2xl font-bold mt-1">{{ $ringkasan['jumlah_lunas'] }}</div>
    </div>
    <div class="bg-white p-5 rounded-2xl border border-slate-200">
        <div class="text-xs text-slate-500">Pesanan Dibatalkan</div>
        <div class="text-2xl font-bold mt-1">{{ $ringkasan['jumlah_dibatalkan'] }}</div>
    </div>
</div>

<div class="bg-white rounded-2xl border border-slate-200 overflow-hidden">
    <div class="overflow-x-auto">
        <table class="w-full text-sm text-left">
            <thead class="bg-slate-50 text-xs text-slate-500 uppercase">
                <tr>
                    <th class="px-4 py-3">Nomor Pesanan</th>
                    <th class="px-4 py-3">Tanggal</th>
                    <th class="px-4 py-3">Penerima</th>
                    <th class="px-4 py-3">Metode</th>
                    <th class="px-4 py-3">Total</th>
                </tr>
            </thead>
            <tbody class="divide-y divide-slate-100">
                @forelse ($transaksiLunas as $t)
                    <tr>
                        <td class="px-4 py-3 font-medium">{{ $t->nomor_pesanan }}</td>
                        <td class="px-4 py-3">{{ $t->created_at?->format('Y-m-d H:i') }}</td>
                        <td class="px-4 py-3">{{ $t->nama_penerima }}</td>
                        <td class="px-4 py-3">{{ $t->metodePembayaran?->nama ?? '-' }}</td>
                        <td class="px-4 py-3 font-semibold">Rp {{ number_format($t->total, 0, ',', '.') }}</td>
                    </tr>
                @empty
                    <tr><td colspan="5" class="px-4 py-6 text-center text-slate-400">Tidak ada transaksi lunas pada periode ini.</td></tr>
                @endforelse
            </tbody>
        </table>
    </div>
</div>
@endsection
