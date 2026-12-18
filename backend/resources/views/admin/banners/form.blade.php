@extends('admin.layout')

@section('title', $banner ? 'Edit Banner Promosi' : 'Tambah Banner Promosi')

@section('content')
<div>
    <a href="{{ route('admin.banners.index') }}" class="text-sm text-blue-600 hover:underline">&larr; Kembali ke Daftar Banner</a>
    <h1 class="text-2xl font-bold text-slate-900 mt-1">{{ $banner ? 'Edit Banner Promosi' : 'Tambah Banner Promosi' }}</h1>
</div>

<div class="bg-white rounded-2xl border border-slate-200 shadow-sm p-6">
    <form method="POST" enctype="multipart/form-data" action="{{ $banner ? route('admin.banners.update', $banner) : route('admin.banners.store') }}">
        @csrf
        @if($banner)
            @method('PUT')
        @endif

        <div class="grid grid-cols-1 lg:grid-cols-12 gap-6">
            <div class="lg:col-span-7 space-y-4">
                <div>
                    <label class="block text-sm font-medium text-slate-700 mb-1">Judul Banner *</label>
                    <input type="text" name="judul" value="{{ old('judul', $banner?->judul) }}" required
                           class="w-full rounded-xl border border-slate-300 px-3.5 py-2 text-sm focus:border-blue-500 focus:outline-none">
                </div>
                <div>
                    <label class="block text-sm font-medium text-slate-700 mb-1">Deskripsi</label>
                    <textarea name="deskripsi" rows="3"
                              class="w-full rounded-xl border border-slate-300 px-3.5 py-2 text-sm focus:border-blue-500 focus:outline-none">{{ old('deskripsi', $banner?->deskripsi) }}</textarea>
                </div>
                <div class="grid grid-cols-1 sm:grid-cols-2 gap-4">
                    <div>
                        <label class="block text-sm font-medium text-slate-700 mb-1">Urutan Tampil</label>
                        <input type="number" name="urutan" min="0" value="{{ old('urutan', $banner?->urutan ?? 0) }}"
                               class="w-full rounded-xl border border-slate-300 px-3.5 py-2 text-sm focus:border-blue-500 focus:outline-none">
                    </div>
                    <div class="flex items-end pb-2">
                        <label class="inline-flex items-center gap-2 cursor-pointer">
                            <input type="checkbox" name="aktif" value="1" @checked(old('aktif', $banner?->aktif ?? true))
                                   class="h-4 w-4 rounded border-slate-300 text-blue-600 focus:ring-blue-500">
                            <span class="text-sm font-medium text-slate-700">Banner Aktif</span>
                        </label>
                    </div>
                </div>
                <div>
                    <label class="block text-sm font-medium text-slate-700 mb-1">Gambar Banner {{ $banner ? '(opsional saat edit)' : '*' }}</label>
                    <input type="file" name="gambar" id="bannerFileInput" accept="image/*" {{ $banner ? '' : 'required' }}
                           class="w-full rounded-xl border border-slate-300 px-3 py-2 text-sm bg-white">
                </div>
                <div class="pt-2">
                    <button type="submit" class="px-5 py-2.5 rounded-xl bg-blue-600 hover:bg-blue-700 text-white text-sm font-semibold shadow-sm transition">
                        Simpan Banner
                    </button>
                </div>
            </div>

            <div class="lg:col-span-5">
                <label class="block text-sm font-medium text-slate-700 mb-2">Preview Banner (16:9)</label>
                <div class="aspect-video rounded-2xl bg-slate-100 border border-dashed border-slate-300 overflow-hidden flex items-center justify-center">
                    <img id="bannerPreviewImg" src="{{ $banner ? $banner->gambar_url : '' }}" alt="Preview"
                         class="w-full h-full object-cover {{ $banner ? '' : 'hidden' }}">
                    <span id="bannerPreviewPlaceholder" class="text-xs text-slate-400 {{ $banner ? 'hidden' : '' }}">Belum ada gambar dipilih</span>
                </div>
            </div>
        </div>
    </form>
</div>

<script>
document.getElementById('bannerFileInput')?.addEventListener('change', function (e) {
    const file = e.target.files?.[0];
    if (!file) return;
    const reader = new FileReader();
    reader.onload = function (ev) {
        const img = document.getElementById('bannerPreviewImg');
        const ph = document.getElementById('bannerPreviewPlaceholder');
        if (img && ev.target?.result) {
            img.src = ev.target.result;
            img.classList.remove('hidden');
            ph?.classList.add('hidden');
        }
    };
    reader.readAsDataURL(file);
});
</script>
@endsection
