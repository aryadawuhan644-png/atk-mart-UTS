@extends('admin.layout')

@section('title', 'Manajemen Voucher')

@section('content')
<div class="flex flex-wrap items-center justify-between gap-4">
    <div>
        <h1 class="text-2xl font-bold text-slate-900">Manajemen Voucher &amp; Kode Promo</h1>
        <p class="text-sm text-slate-500 mt-1">Kelola kode promo potongan harga produk untuk pembeli ATK Mart.</p>
    </div>
    <a href="{{ route('admin.vouchers.create') }}"
       class="inline-flex items-center gap-2 px-4 py-2.5 rounded-xl bg-blue-600 hover:bg-blue-700 text-white text-sm font-semibold shadow-sm transition">
        <span>+ Tambah Voucher</span>
    </a>
</div>

@if(isset($stats))
<div class="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-4">
    <div class="bg-white rounded-2xl border border-slate-200 shadow-sm p-5 flex items-center justify-between">
        <div>
            <div class="text-xs font-medium text-slate-500 uppercase tracking-wider">Total Voucher</div>
            <div class="text-2xl font-bold text-slate-900 mt-1">{{ $stats['total'] }}</div>
        </div>
        <div class="w-11 h-11 rounded-xl bg-blue-50 text-blue-600 flex items-center justify-center">
            <svg class="w-6 h-6" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M15 5v2m0 4v2m0 4v2M5 5a2 2 0 00-2 2v3a2 2 0 110 4v3a2 2 0 002 2h14a2 2 0 002-2v-3a2 2 0 110-4V7a2 2 0 00-2-2H5z"/></svg>
        </div>
    </div>
    <div class="bg-white rounded-2xl border border-slate-200 shadow-sm p-5 flex items-center justify-between">
        <div>
            <div class="text-xs font-medium text-slate-500 uppercase tracking-wider">Voucher Aktif</div>
            <div class="text-2xl font-bold text-emerald-600 mt-1">{{ $stats['aktif'] }}</div>
        </div>
        <div class="w-11 h-11 rounded-xl bg-emerald-50 text-emerald-600 flex items-center justify-center">
            <svg class="w-6 h-6" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M9 12l2 2 4-4m6 2a9 9 0 11-18 0 9 9 0 0118 0z"/></svg>
        </div>
    </div>
    <div class="bg-white rounded-2xl border border-slate-200 shadow-sm p-5 flex items-center justify-between">
        <div>
            <div class="text-xs font-medium text-slate-500 uppercase tracking-wider">Voucher Nonaktif</div>
            <div class="text-2xl font-bold text-slate-600 mt-1">{{ $stats['nonaktif'] }}</div>
        </div>
        <div class="w-11 h-11 rounded-xl bg-slate-100 text-slate-500 flex items-center justify-center">
            <svg class="w-6 h-6" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M18.364 18.364A9 9 0 005.636 5.636m12.728 12.728A9 9 0 015.636 5.636m12.728 12.728L5.636 5.636"/></svg>
        </div>
    </div>
    <div class="bg-white rounded-2xl border border-slate-200 shadow-sm p-5 flex items-center justify-between">
        <div>
            <div class="text-xs font-medium text-slate-500 uppercase tracking-wider">Kedaluwarsa</div>
            <div class="text-2xl font-bold text-rose-600 mt-1">{{ $stats['kedaluwarsa'] }}</div>
        </div>
        <div class="w-11 h-11 rounded-xl bg-rose-50 text-rose-600 flex items-center justify-center">
            <svg class="w-6 h-6" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M12 8v4l3 3m6-3a9 9 0 11-18 0 9 9 0 0118 0z"/></svg>
        </div>
    </div>
</div>
@endif

<div class="bg-white rounded-2xl border border-slate-200 shadow-sm overflow-hidden">
    <div class="overflow-x-auto">
        <table class="w-full text-left border-collapse">
            <thead>
                <tr class="bg-slate-50 border-b border-slate-200 text-xs font-semibold text-slate-500 uppercase tracking-wider">
                    <th class="px-5 py-3.5">Kode</th>
                    <th class="px-5 py-3.5">Nama Voucher</th>
                    <th class="px-5 py-3.5">Diskon</th>
                    <th class="px-5 py-3.5">Min. Belanja</th>
                    <th class="px-5 py-3.5">Kuota</th>
                    <th class="px-5 py-3.5">Masa Berlaku</th>
                    <th class="px-5 py-3.5">Status</th>
                    <th class="px-5 py-3.5 text-right">Aksi</th>
                </tr>
            </thead>
            <tbody class="divide-y divide-slate-100 text-sm">
                @forelse($vouchers as $v)
                <tr class="hover:bg-slate-50/70 transition">
                    <td class="px-5 py-4 whitespace-nowrap">
                        <span class="inline-flex items-center px-2.5 py-1 rounded-lg bg-slate-100 border border-slate-200 font-mono text-xs font-bold text-slate-800">
                            {{ $v->kode }}
                        </span>
                    </td>
                    <td class="px-5 py-4">
                        <div class="font-semibold text-slate-900">{{ $v->nama }}</div>
                        @if($v->deskripsi)
                            <div class="text-xs text-slate-500 mt-0.5">{{ \Illuminate\Support\Str::limit($v->deskripsi, 50) }}</div>
                        @endif
                    </td>
                    <td class="px-5 py-4 whitespace-nowrap">
                        @if($v->jenis_diskon === 'persentase')
                            <span class="font-semibold text-blue-600">{{ $v->nilai_diskon }}%</span>
                            @if($v->maksimal_potongan)
                                <div class="text-xs text-slate-500">Maks Rp {{ number_format($v->maksimal_potongan, 0, ',', '.') }}</div>
                            @endif
                        @else
                            <span class="font-semibold text-blue-600">Rp {{ number_format($v->nilai_diskon, 0, ',', '.') }}</span>
                        @endif
                    </td>
                    <td class="px-5 py-4 whitespace-nowrap text-slate-700">
                        Rp {{ number_format($v->minimum_pembelian, 0, ',', '.') }}
                    </td>
                    <td class="px-5 py-4 whitespace-nowrap">
                        <span class="font-semibold text-slate-900">{{ $v->kuota_terpakai }}</span>
                        <span class="text-slate-400">/ {{ $v->kuota_total ?? '∞' }}</span>
                    </td>
                    <td class="px-5 py-4 whitespace-nowrap text-xs text-slate-500">
                        {{ $v->tanggal_mulai ? $v->tanggal_mulai->format('d/m/Y') : 'Sekarang' }}
                        –
                        {{ $v->tanggal_berakhir ? $v->tanggal_berakhir->format('d/m/Y') : 'Selamanya' }}
                    </td>
                    <td class="px-5 py-4 whitespace-nowrap">
                        @if($v->aktif)
                            <span class="inline-flex items-center px-2.5 py-1 rounded-full text-xs font-semibold bg-emerald-50 text-emerald-700 border border-emerald-200">Aktif</span>
                        @else
                            <span class="inline-flex items-center px-2.5 py-1 rounded-full text-xs font-semibold bg-slate-100 text-slate-600 border border-slate-200">Nonaktif</span>
                        @endif
                    </td>
                    <td class="px-5 py-4 whitespace-nowrap text-right">
                        <div class="inline-flex items-center gap-1.5">
                            <a href="{{ route('admin.vouchers.show', $v) }}" title="Lihat Detail"
                               class="px-2.5 py-1.5 rounded-lg border border-slate-200 bg-white hover:bg-slate-50 text-slate-700 text-xs font-medium transition">
                                Detail
                            </a>
                            <a href="{{ route('admin.vouchers.edit', $v) }}" title="Edit Voucher"
                               class="px-2.5 py-1.5 rounded-lg border border-blue-200 bg-blue-50 hover:bg-blue-100 text-blue-700 text-xs font-medium transition">
                                Edit
                            </a>
                            <form action="{{ route('admin.vouchers.toggle', $v) }}" method="POST" class="inline">
                                @csrf
                                @method('PATCH')
                                <button type="submit" title="{{ $v->aktif ? 'Nonaktifkan' : 'Aktifkan' }}"
                                        class="px-2.5 py-1.5 rounded-lg border text-xs font-medium transition {{ $v->aktif ? 'border-amber-200 bg-amber-50 hover:bg-amber-100 text-amber-700' : 'border-emerald-200 bg-emerald-50 hover:bg-emerald-100 text-emerald-700' }}">
                                    {{ $v->aktif ? 'Nonaktifkan' : 'Aktifkan' }}
                                </button>
                            </form>
                        </div>
                    </td>
                </tr>
                @empty
                <tr>
                    <td colspan="8" class="px-5 py-12 text-center">
                        <div class="text-slate-500 text-sm mb-3">Belum ada voucher yang dibuat.</div>
                        <a href="{{ route('admin.vouchers.create') }}"
                           class="inline-flex items-center px-4 py-2 rounded-xl bg-blue-600 hover:bg-blue-700 text-white text-xs font-semibold transition">
                            + Buat Voucher Pertama
                        </a>
                    </td>
                </tr>
                @endforelse
            </tbody>
        </table>
    </div>
    @if($vouchers->hasPages())
    <div class="px-5 py-3 border-t border-slate-100 bg-white">
        {{ $vouchers->links() }}
    </div>
    @endif
</div>
@endsection
