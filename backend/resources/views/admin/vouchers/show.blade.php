@extends('admin.layout')

@section('title', 'Detail Voucher ' . $voucher->kode)

@section('content')
<div>
    <a href="{{ route('admin.vouchers.index') }}" class="text-sm text-blue-600 hover:underline">&larr; Kembali ke Daftar Voucher</a>
    <h1 class="text-2xl font-bold text-slate-900 mt-1">
        Detail Voucher: <span class="font-mono px-2.5 py-1 rounded-lg bg-slate-100 border border-slate-200 text-lg">{{ $voucher->kode }}</span>
    </h1>
</div>

<div class="bg-white rounded-2xl border border-slate-200 shadow-sm p-6 grid grid-cols-1 md:grid-cols-2 gap-4 text-sm">
    <div><span class="text-slate-500">Nama:</span> <span class="font-semibold text-slate-900">{{ $voucher->nama }}</span></div>
    <div><span class="text-slate-500">Status:</span> <span class="font-semibold {{ $voucher->aktif ? 'text-emerald-600' : 'text-slate-600' }}">{{ $voucher->aktif ? 'Aktif' : 'Nonaktif' }}</span></div>
    <div><span class="text-slate-500">Diskon:</span> <span class="font-semibold text-blue-600">{{ $voucher->jenis_diskon === 'persentase' ? $voucher->nilai_diskon . '%' : 'Rp ' . number_format($voucher->nilai_diskon, 0, ',', '.') }}</span></div>
    <div><span class="text-slate-500">Kuota Terpakai:</span> <span class="font-semibold text-slate-900">{{ $voucher->kuota_terpakai }} / {{ $voucher->kuota_total ?? '∞' }}</span></div>
</div>

<div class="bg-white rounded-2xl border border-slate-200 shadow-sm overflow-hidden">
    <div class="px-5 py-4 border-b border-slate-200 font-semibold text-slate-900">Riwayat Penggunaan Voucher</div>
    <div class="overflow-x-auto">
        <table class="w-full text-left border-collapse text-sm">
            <thead>
                <tr class="bg-slate-50 border-b border-slate-200 text-xs font-semibold text-slate-500 uppercase">
                    <th class="px-5 py-3">Waktu</th>
                    <th class="px-5 py-3">Pembeli</th>
                    <th class="px-5 py-3">Nomor Pesanan</th>
                    <th class="px-5 py-3">Nilai Diskon</th>
                    <th class="px-5 py-3">Status</th>
                </tr>
            </thead>
            <tbody class="divide-y divide-slate-100">
                @forelse($usages as $u)
                <tr>
                    <td class="px-5 py-3 text-slate-500">{{ $u->created_at?->format('d/m/Y H:i') }}</td>
                    <td class="px-5 py-3 font-medium text-slate-900">{{ $u->pelanggan?->nama ?? '-' }}</td>
                    <td class="px-5 py-3 font-mono text-xs text-slate-700">{{ $u->pesanan?->nomor_pesanan ?? '-' }}</td>
                    <td class="px-5 py-3 font-semibold text-slate-900">Rp {{ number_format($u->nilai_diskon, 0, ',', '.') }}</td>
                    <td class="px-5 py-3">
                        <span class="inline-flex items-center px-2.5 py-0.5 rounded-full text-xs font-semibold {{ $u->status === 'digunakan' ? 'bg-emerald-50 text-emerald-700' : 'bg-slate-100 text-slate-600' }}">
                            {{ $u->status }}
                        </span>
                    </td>
                </tr>
                @empty
                <tr><td colspan="5" class="px-5 py-8 text-center text-slate-500">Belum ada penggunaan.</td></tr>
                @endforelse
            </tbody>
        </table>
    </div>
</div>
@endsection
