@extends('admin.layout')

@section('title', $voucher ? 'Edit Voucher' : 'Tambah Voucher')

@section('content')
<div class="flex items-center justify-between">
    <div>
        <a href="{{ route('admin.vouchers.index') }}" class="text-sm text-blue-600 hover:underline">&larr; Kembali ke Daftar Voucher</a>
        <h1 class="text-2xl font-bold text-slate-900 mt-1">{{ $voucher ? 'Edit Voucher: ' . $voucher->kode : 'Tambah Voucher Baru' }}</h1>
    </div>
</div>

<div class="bg-white rounded-2xl border border-slate-200 shadow-sm p-6">
    <form method="POST" action="{{ $voucher ? route('admin.vouchers.update', $voucher) : route('admin.vouchers.store') }}" class="space-y-5">
        @csrf
        @if($voucher)
            @method('PUT')
        @endif

        <div class="grid grid-cols-1 md:grid-cols-3 gap-4">
            <div>
                <label class="block text-sm font-medium text-slate-700 mb-1">Kode Voucher *</label>
                <input type="text" name="kode" value="{{ old('kode', $voucher?->kode) }}" required
                       class="w-full rounded-xl border border-slate-300 px-3.5 py-2 text-sm uppercase focus:border-blue-500 focus:outline-none">
            </div>
            <div class="md:col-span-2">
                <label class="block text-sm font-medium text-slate-700 mb-1">Nama Voucher *</label>
                <input type="text" name="nama" value="{{ old('nama', $voucher?->nama) }}" required
                       class="w-full rounded-xl border border-slate-300 px-3.5 py-2 text-sm focus:border-blue-500 focus:outline-none">
            </div>
        </div>

        <div>
            <label class="block text-sm font-medium text-slate-700 mb-1">Deskripsi</label>
            <textarea name="deskripsi" rows="2" class="w-full rounded-xl border border-slate-300 px-3.5 py-2 text-sm focus:border-blue-500 focus:outline-none">{{ old('deskripsi', $voucher?->deskripsi) }}</textarea>
        </div>

        <div class="grid grid-cols-1 md:grid-cols-3 gap-4">
            <div>
                <label class="block text-sm font-medium text-slate-700 mb-1">Jenis Diskon *</label>
                <select name="jenis_diskon" required class="w-full rounded-xl border border-slate-300 px-3.5 py-2 text-sm bg-white focus:border-blue-500 focus:outline-none">
                    <option value="nominal" @selected(old('jenis_diskon', $voucher?->jenis_diskon) === 'nominal')>Nominal (Rp)</option>
                    <option value="persentase" @selected(old('jenis_diskon', $voucher?->jenis_diskon) === 'persentase')>Persentase (%)</option>
                </select>
            </div>
            <div>
                <label class="block text-sm font-medium text-slate-700 mb-1">Nilai Diskon *</label>
                <input type="number" name="nilai_diskon" min="1" value="{{ old('nilai_diskon', $voucher?->nilai_diskon) }}" required
                       class="w-full rounded-xl border border-slate-300 px-3.5 py-2 text-sm focus:border-blue-500 focus:outline-none">
            </div>
            <div>
                <label class="block text-sm font-medium text-slate-700 mb-1">Maksimal Potongan (untuk %)</label>
                <input type="number" name="maksimal_potongan" min="1" value="{{ old('maksimal_potongan', $voucher?->maksimal_potongan) }}"
                       class="w-full rounded-xl border border-slate-300 px-3.5 py-2 text-sm focus:border-blue-500 focus:outline-none">
            </div>
        </div>

        <div class="grid grid-cols-1 md:grid-cols-3 gap-4">
            <div>
                <label class="block text-sm font-medium text-slate-700 mb-1">Minimum Pembelian (Rp)</label>
                <input type="number" name="minimum_pembelian" min="0" value="{{ old('minimum_pembelian', $voucher?->minimum_pembelian ?? 0) }}"
                       class="w-full rounded-xl border border-slate-300 px-3.5 py-2 text-sm focus:border-blue-500 focus:outline-none">
            </div>
            <div>
                <label class="block text-sm font-medium text-slate-700 mb-1">Kuota Total (kosong = tanpa batas)</label>
                <input type="number" name="kuota_total" min="1" value="{{ old('kuota_total', $voucher?->kuota_total) }}"
                       class="w-full rounded-xl border border-slate-300 px-3.5 py-2 text-sm focus:border-blue-500 focus:outline-none">
            </div>
            <div>
                <label class="block text-sm font-medium text-slate-700 mb-1">Batas per Pembeli *</label>
                <input type="number" name="batas_per_pembeli" min="1" value="{{ old('batas_per_pembeli', $voucher?->batas_per_pembeli ?? 1) }}" required
                       class="w-full rounded-xl border border-slate-300 px-3.5 py-2 text-sm focus:border-blue-500 focus:outline-none">
            </div>
        </div>

        <div class="grid grid-cols-1 md:grid-cols-2 gap-4">
            <div>
                <label class="block text-sm font-medium text-slate-700 mb-1">Tanggal Mulai</label>
                <input type="datetime-local" name="tanggal_mulai" value="{{ old('tanggal_mulai', $voucher?->tanggal_mulai?->format('Y-m-d\TH:i')) }}"
                       class="w-full rounded-xl border border-slate-300 px-3.5 py-2 text-sm focus:border-blue-500 focus:outline-none">
            </div>
            <div>
                <label class="block text-sm font-medium text-slate-700 mb-1">Tanggal Kedaluwarsa</label>
                <input type="datetime-local" name="tanggal_berakhir" value="{{ old('tanggal_berakhir', $voucher?->tanggal_berakhir?->format('Y-m-d\TH:i')) }}"
                       class="w-full rounded-xl border border-slate-300 px-3.5 py-2 text-sm focus:border-blue-500 focus:outline-none">
            </div>
        </div>

        <div class="flex items-center gap-2">
            <input type="checkbox" name="aktif" value="1" id="aktifCheck" @checked(old('aktif', $voucher?->aktif ?? true))
                   class="h-4 w-4 rounded border-slate-300 text-blue-600 focus:ring-blue-500">
            <label for="aktifCheck" class="text-sm font-medium text-slate-700">Voucher Aktif</label>
        </div>

        <div>
            <button type="submit" class="px-5 py-2.5 rounded-xl bg-blue-600 hover:bg-blue-700 text-white text-sm font-semibold shadow-sm transition">
                Simpan Voucher
            </button>
        </div>
    </form>
</div>
@endsection
