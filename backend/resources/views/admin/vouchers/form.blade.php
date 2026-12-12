@extends('admin.layout')

@section('title', ($voucher ? 'Edit Voucher' : 'Tambah Voucher') . ' - ATK Mart Admin')

@section('content')
<div class="mb-4">
    <a href="{{ route('admin.vouchers.index') }}" class="text-decoration-none">&larr; Kembali ke Daftar Voucher</a>
    <h4 class="fw-bold mt-2">{{ $voucher ? 'Edit Voucher: ' . $voucher->kode : 'Tambah Voucher Baru' }}</h4>
</div>

<div class="card border-0 shadow-sm">
    <div class="card-body">
        <form method="POST" action="{{ $voucher ? route('admin.vouchers.update', $voucher) : route('admin.vouchers.store') }}">
            @csrf
            @if($voucher)
                @method('PUT')
            @endif

            <div class="row g-3">
                <div class="col-md-4">
                    <label class="form-label">Kode Voucher *</label>
                    <input type="text" name="kode" class="form-control text-uppercase" value="{{ old('kode', $voucher?->kode) }}" required>
                </div>
                <div class="col-md-8">
                    <label class="form-label">Nama Voucher *</label>
                    <input type="text" name="nama" class="form-control" value="{{ old('nama', $voucher?->nama) }}" required>
                </div>
                <div class="col-12">
                    <label class="form-label">Deskripsi</label>
                    <textarea name="deskripsi" class="form-control" rows="2">{{ old('deskripsi', $voucher?->deskripsi) }}</textarea>
                </div>
                <div class="col-md-4">
                    <label class="form-label">Jenis Diskon *</label>
                    <select name="jenis_diskon" class="form-select" required>
                        <option value="nominal" @selected(old('jenis_diskon', $voucher?->jenis_diskon) === 'nominal')>Nominal (Rp)</option>
                        <option value="persentase" @selected(old('jenis_diskon', $voucher?->jenis_diskon) === 'persentase')>Persentase (%)</option>
                    </select>
                </div>
                <div class="col-md-4">
                    <label class="form-label">Nilai Diskon *</label>
                    <input type="number" name="nilai_diskon" class="form-control" min="1" value="{{ old('nilai_diskon', $voucher?->nilai_diskon) }}" required>
                </div>
                <div class="col-md-4">
                    <label class="form-label">Maksimal Potongan (untuk %)</label>
                    <input type="number" name="maksimal_potongan" class="form-control" min="1" value="{{ old('maksimal_potongan', $voucher?->maksimal_potongan) }}">
                </div>
                <div class="col-md-4">
                    <label class="form-label">Minimum Pembelian (Rp)</label>
                    <input type="number" name="minimum_pembelian" class="form-control" min="0" value="{{ old('minimum_pembelian', $voucher?->minimum_pembelian ?? 0) }}">
                </div>
                <div class="col-md-4">
                    <label class="form-label">Kuota Total (kosong = tanpa batas)</label>
                    <input type="number" name="kuota_total" class="form-control" min="1" value="{{ old('kuota_total', $voucher?->kuota_total) }}">
                </div>
                <div class="col-md-4">
                    <label class="form-label">Batas per Pembeli *</label>
                    <input type="number" name="batas_per_pembeli" class="form-control" min="1" value="{{ old('batas_per_pembeli', $voucher?->batas_per_pembeli ?? 1) }}" required>
                </div>
                <div class="col-md-6">
                    <label class="form-label">Tanggal Mulai</label>
                    <input type="datetime-local" name="tanggal_mulai" class="form-control" value="{{ old('tanggal_mulai', $voucher?->tanggal_mulai?->format('Y-m-d\TH:i')) }}">
                </div>
                <div class="col-md-6">
                    <label class="form-label">Tanggal Kedaluwarsa</label>
                    <input type="datetime-local" name="tanggal_berakhir" class="form-control" value="{{ old('tanggal_berakhir', $voucher?->tanggal_berakhir?->format('Y-m-d\TH:i')) }}">
                </div>
                <div class="col-12">
                    <div class="form-check">
                        <input class="form-check-input" type="checkbox" name="aktif" value="1" id="aktifCheck" @checked(old('aktif', $voucher?->aktif ?? true))>
                        <label class="form-check-label" for="aktifCheck">Voucher Aktif</label>
                    </div>
                </div>
            </div>

            <div class="mt-4">
                <button type="submit" class="btn btn-primary">Simpan Voucher</button>
            </div>
        </form>
    </div>
</div>
@endsection
