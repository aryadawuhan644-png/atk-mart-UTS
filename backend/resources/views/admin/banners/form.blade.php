@extends('admin.layout')

@section('title', ($banner ? 'Edit Banner' : 'Tambah Banner') . ' - ATK Mart Admin')

@section('content')
<div class="mb-4">
    <a href="{{ route('admin.banners.index') }}" class="text-decoration-none">&larr; Kembali ke Daftar Banner</a>
    <h4 class="fw-bold mt-2">{{ $banner ? 'Edit Banner Promosi' : 'Tambah Banner Promosi' }}</h4>
</div>

<div class="card border-0 shadow-sm">
    <div class="card-body">
        <form method="POST" enctype="multipart/form-data" action="{{ $banner ? route('admin.banners.update', $banner) : route('admin.banners.store') }}">
            @csrf
            @if($banner)
                @method('PUT')
            @endif

            <div class="mb-3">
                <label class="form-label">Judul Banner *</label>
                <input type="text" name="judul" class="form-control" value="{{ old('judul', $banner?->judul) }}" required>
            </div>
            <div class="mb-3">
                <label class="form-label">Deskripsi</label>
                <textarea name="deskripsi" class="form-control" rows="2">{{ old('deskripsi', $banner?->deskripsi) }}</textarea>
            </div>
            <div class="mb-3">
                <label class="form-label">Gambar Banner {{ $banner ? '(opsional saat edit)' : '*' }}</label>
                <input type="file" name="gambar" class="form-control" accept="image/*" {{ $banner ? '' : 'required' }}>
            </div>
            <div class="mb-3">
                <label class="form-label">Urutan Tampil</label>
                <input type="number" name="urutan" class="form-control" min="0" value="{{ old('urutan', $banner?->urutan ?? 0) }}">
            </div>
            <div class="form-check mb-4">
                <input class="form-check-input" type="checkbox" name="aktif" value="1" id="aktifCheck" @checked(old('aktif', $banner?->aktif ?? true))>
                <label class="form-check-label" for="aktifCheck">Banner Aktif</label>
            </div>
            <button type="submit" class="btn btn-primary">Simpan Banner</button>
        </form>
    </div>
</div>
@endsection
