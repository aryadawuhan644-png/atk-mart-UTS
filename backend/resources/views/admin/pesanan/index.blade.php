@extends('admin.layout')
@section('title', 'Manajemen Pesanan')

@section('content')
<form method="GET" class="flex flex-wrap gap-3">
    <input name="q" value="{{ $q }}" placeholder="Cari nomor pesanan / penerima..." class="rounded-xl border border-slate-300 bg-white px-3.5 py-2 text-sm">
    <select name="status" class="rounded-xl border border-slate-300 bg-white px-3.5 py-2 text-sm">
        <option value="">Semua Status Proses</option>
        @foreach (['menunggu_pembayaran', 'menunggu_konfirmasi', 'diproses', 'dikirim', 'selesai', 'dibatalkan'] as $st)
            <option value="{{ $st }}" {{ $status === $st ? 'selected' : '' }}>{{ strtoupper($st) }}</option>
        @endforeach
    </select>
    <button type="submit" class="rounded-xl bg-slate-900 text-white px-4 py-2 text-sm">Filter</button>
</form>

<div class="bg-white rounded-2xl border border-slate-200 overflow-hidden">
    <div class="overflow-x-auto">
        <table class="w-full text-sm text-left">
            <thead class="bg-slate-50 text-xs text-slate-500 uppercase">
                <tr>
                    <th class="px-4 py-3">Nomor Pesanan</th>
                    <th class="px-4 py-3">Penerima</th>
                    <th class="px-4 py-3">Metode</th>
                    <th class="px-4 py-3">Status Bayar</th>
                    <th class="px-4 py-3">Status Proses</th>
                    <th class="px-4 py-3">Total</th>
                    <th class="px-4 py-3">Aksi</th>
                </tr>
            </thead>
            <tbody class="divide-y divide-slate-100">
                @forelse ($pesanan as $p)
                    <tr>
                        <td class="px-4 py-3 font-medium">{{ $p->nomor_pesanan }}</td>
                        <td class="px-4 py-3">{{ $p->nama_penerima }}</td>
                        <td class="px-4 py-3">{{ $p->metodePembayaran?->nama ?? '-' }}</td>
                        @php
                            $isRefunded = ($p->status_pembayaran ?? '') === 'direfund' || ($p->pembayaran?->status_refund ?? '') === 'berhasil';
                        @endphp
                        <td class="px-4 py-3 font-semibold">{{ $isRefunded ? 'REFUND BERHASIL' : strtoupper($p->status_pembayaran ?? 'belum_dibayar') }}</td>
                        <td class="px-4 py-3">{{ $isRefunded ? 'REFUND BERHASIL' : strtoupper($p->status) }}</td>
                        <td class="px-4 py-3">Rp {{ number_format($p->total, 0, ',', '.') }}</td>
                        <td class="px-4 py-3">
                            <a href="{{ route('admin.pesanan.show', $p->id) }}" class="text-blue-600 hover:underline text-xs font-semibold">Detail</a>
                        </td>
                    </tr>
                @empty
                    <tr><td colspan="7" class="px-4 py-6 text-center text-slate-400">Belum ada pesanan.</td></tr>
                @endforelse
            </tbody>
        </table>
    </div>
    <div class="p-4">{{ $pesanan->links() }}</div>
</div>
@endsection
