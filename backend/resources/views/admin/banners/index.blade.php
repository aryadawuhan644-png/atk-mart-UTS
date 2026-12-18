@extends('admin.layout')

@section('title', 'Manajemen Banner Promosi')

@section('content')
<div class="flex flex-wrap items-center justify-between gap-4">
    <div>
        <h1 class="text-2xl font-bold text-slate-900">Manajemen Banner Promosi</h1>
        <p class="text-sm text-slate-500 mt-1">Kelola banner iklan yang tampil pada carousel katalog pembeli.</p>
    </div>
    <a href="{{ route('admin.banners.create') }}"
       class="inline-flex items-center gap-2 px-4 py-2.5 rounded-xl bg-blue-600 hover:bg-blue-700 text-white text-sm font-semibold shadow-sm transition">
        <span>+ Tambah Banner</span>
    </a>
</div>

@if(isset($stats))
<div class="grid grid-cols-1 sm:grid-cols-3 gap-4">
    <div class="bg-white rounded-2xl border border-slate-200 shadow-sm p-5 flex items-center justify-between">
        <div>
            <div class="text-xs font-medium text-slate-500 uppercase tracking-wider">Total Banner</div>
            <div class="text-2xl font-bold text-slate-900 mt-1">{{ $stats['total'] }}</div>
        </div>
        <div class="w-11 h-11 rounded-xl bg-blue-50 text-blue-600 flex items-center justify-center">
            <svg class="w-6 h-6" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M4 16l4.586-4.586a2 2 0 012.828 0L16 16m-2-2l1.586-1.586a2 2 0 012.828 0L20 14m-6-6h.01M6 20h12a2 2 0 002-2V6a2 2 0 00-2-2H6a2 2 0 00-2 2v12a2 2 0 002 2z"/></svg>
        </div>
    </div>
    <div class="bg-white rounded-2xl border border-slate-200 shadow-sm p-5 flex items-center justify-between">
        <div>
            <div class="text-xs font-medium text-slate-500 uppercase tracking-wider">Banner Aktif</div>
            <div class="text-2xl font-bold text-emerald-600 mt-1">{{ $stats['aktif'] }}</div>
        </div>
        <div class="w-11 h-11 rounded-xl bg-emerald-50 text-emerald-600 flex items-center justify-center">
            <svg class="w-6 h-6" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M9 12l2 2 4-4m6 2a9 9 0 11-18 0 9 9 0 0118 0z"/></svg>
        </div>
    </div>
    <div class="bg-white rounded-2xl border border-slate-200 shadow-sm p-5 flex items-center justify-between">
        <div>
            <div class="text-xs font-medium text-slate-500 uppercase tracking-wider">Banner Nonaktif</div>
            <div class="text-2xl font-bold text-slate-600 mt-1">{{ $stats['nonaktif'] }}</div>
        </div>
        <div class="w-11 h-11 rounded-xl bg-slate-100 text-slate-500 flex items-center justify-center">
            <svg class="w-6 h-6" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M18.364 18.364A9 9 0 005.636 5.636m12.728 12.728A9 9 0 015.636 5.636m12.728 12.728L5.636 5.636"/></svg>
        </div>
    </div>
</div>
@endif

@if($banners->isEmpty())
<div class="bg-white rounded-2xl border border-slate-200 shadow-sm p-12 text-center">
    <div class="text-slate-500 text-sm mb-3">Belum ada banner promosi.</div>
    <a href="{{ route('admin.banners.create') }}"
       class="inline-flex items-center px-4 py-2 rounded-xl bg-blue-600 hover:bg-blue-700 text-white text-xs font-semibold transition">
        + Tambah Banner Pertama
    </a>
</div>
@else
<div class="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-5">
    @foreach($banners as $b)
    <div class="bg-white rounded-2xl border border-slate-200 shadow-sm overflow-hidden flex flex-col">
        <div class="aspect-video bg-slate-100 overflow-hidden">
            <img src="{{ $b->gambar_url }}" alt="{{ $b->judul }}" class="w-full h-full object-cover">
        </div>
        <div class="p-5 flex-1 flex flex-col">
            <div class="flex items-start justify-between gap-2 mb-2">
                <h3 class="font-bold text-slate-900 text-base leading-snug">{{ $b->judul }}</h3>
                @if($b->aktif)
                    <span class="inline-flex items-center px-2.5 py-0.5 rounded-full text-xs font-semibold bg-emerald-50 text-emerald-700 border border-emerald-200 shrink-0">Aktif</span>
                @else
                    <span class="inline-flex items-center px-2.5 py-0.5 rounded-full text-xs font-semibold bg-slate-100 text-slate-600 border border-slate-200 shrink-0">Nonaktif</span>
                @endif
            </div>
            @if($b->deskripsi)
                <p class="text-xs text-slate-500 mb-3">{{ \Illuminate\Support\Str::limit($b->deskripsi, 85) }}</p>
            @endif
            <div class="text-xs text-slate-500 mb-4">Urutan tampil: <span class="font-semibold text-slate-800">#{{ $b->urutan }}</span></div>
            <div class="mt-auto flex items-center gap-2">
                <a href="{{ route('admin.banners.edit', $b) }}"
                   class="flex-1 text-center px-3 py-1.5 rounded-lg border border-blue-200 bg-blue-50 hover:bg-blue-100 text-blue-700 text-xs font-semibold transition">
                    Edit
                </a>
                <form action="{{ route('admin.banners.toggle', $b) }}" method="POST" class="flex-1">
                    @csrf
                    @method('PATCH')
                    <button type="submit"
                            class="w-full px-3 py-1.5 rounded-lg border text-xs font-semibold transition {{ $b->aktif ? 'border-amber-200 bg-amber-50 hover:bg-amber-100 text-amber-700' : 'border-emerald-200 bg-emerald-50 hover:bg-emerald-100 text-emerald-700' }}">
                        {{ $b->aktif ? 'Nonaktifkan' : 'Aktifkan' }}
                    </button>
                </form>
                <form action="{{ route('admin.banners.destroy', $b) }}" method="POST" onsubmit="return confirm('Hapus banner ini?')">
                    @csrf
                    @method('DELETE')
                    <button type="submit"
                            class="px-3 py-1.5 rounded-lg border border-rose-200 bg-rose-50 hover:bg-rose-100 text-rose-700 text-xs font-semibold transition">
                        Hapus
                    </button>
                </form>
            </div>
        </div>
    </div>
    @endforeach
</div>
@if($banners->hasPages())
<div class="mt-4">{{ $banners->links() }}</div>
@endif
@endif
@endsection
