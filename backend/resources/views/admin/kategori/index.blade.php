@extends('admin.layout')

@section('title', 'Manajemen Kategori Produk')

@section('content')
<div class="flex flex-wrap items-center justify-between gap-4">
    <div>
        <h1 class="text-2xl font-bold text-slate-900">Manajemen Kategori Produk</h1>
        <p class="text-sm text-slate-500 mt-1">Kelola daftar kategori produk resmi yang digunakan pada katalog dan form produk.</p>
    </div>
    <button type="button" onclick="document.getElementById('addKategoriPanel').classList.toggle('hidden')"
            class="inline-flex items-center gap-2 px-4 py-2.5 rounded-xl bg-blue-600 hover:bg-blue-700 text-white text-sm font-semibold shadow-sm transition">
        <span>+ Tambah Kategori</span>
    </button>
</div>

<div id="addKategoriPanel" class="bg-white rounded-2xl border border-slate-200 shadow-sm p-5 {{ old('nama') ? '' : '' }}">
    <h3 class="text-sm font-semibold text-slate-900 mb-3">Tambah Kategori Baru</h3>
    <form method="POST" action="{{ route('admin.kategori.store') }}" class="flex flex-col sm:flex-row gap-3">
        @csrf
        <input type="text" name="nama" value="{{ old('nama') }}" placeholder="Contoh: Perlengkapan Sekolah" required
               class="flex-1 rounded-xl border border-slate-300 px-3.5 py-2 text-sm focus:border-blue-500 focus:outline-none">
        <button type="submit"
                class="px-5 py-2 rounded-xl bg-slate-900 hover:bg-slate-800 text-white text-sm font-semibold transition">
            Simpan Kategori
        </button>
    </form>
</div>

<div class="bg-white rounded-2xl border border-slate-200 shadow-sm p-4">
    <form method="GET" action="{{ route('admin.kategori.index') }}" class="flex flex-col sm:flex-row gap-3">
        <input type="text" name="q" value="{{ $q ?? '' }}" placeholder="Cari nama kategori..."
               class="flex-1 rounded-xl border border-slate-300 px-3.5 py-2 text-sm focus:border-blue-500 focus:outline-none">
        <div class="flex items-center gap-2">
            <button type="submit" class="px-4 py-2 rounded-xl bg-blue-600 hover:bg-blue-700 text-white text-sm font-semibold transition">Cari</button>
            <a href="{{ route('admin.kategori.index') }}" class="px-4 py-2 rounded-xl border border-slate-300 bg-white hover:bg-slate-50 text-slate-700 text-sm font-medium transition">Reset</a>
        </div>
    </form>
</div>

<div class="bg-white rounded-2xl border border-slate-200 shadow-sm overflow-hidden">
    <div class="overflow-x-auto">
        <table class="w-full text-left border-collapse">
            <thead>
                <tr class="bg-slate-50 border-b border-slate-200 text-xs font-semibold text-slate-500 uppercase tracking-wider">
                    <th class="px-5 py-3.5">Nama Kategori</th>
                    <th class="px-5 py-3.5">Jumlah Produk</th>
                    <th class="px-5 py-3.5 text-right">Aksi</th>
                </tr>
            </thead>
            <tbody class="divide-y divide-slate-100 text-sm">
                @forelse ($kategoris as $k)
                <tr class="hover:bg-slate-50/70 transition">
                    <td class="px-5 py-4 font-semibold text-slate-900">{{ $k->nama }}</td>
                    <td class="px-5 py-4">
                        <span class="inline-flex items-center px-2.5 py-1 rounded-full text-xs font-semibold {{ $k->produks_count > 0 ? 'bg-blue-50 text-blue-700 border border-blue-200' : 'bg-slate-100 text-slate-600 border border-slate-200' }}">
                            {{ $k->produks_count }} Produk
                        </span>
                    </td>
                    <td class="px-5 py-4 text-right">
                        <div class="inline-flex items-center gap-2">
                            <details class="inline-block text-left">
                                <summary class="cursor-pointer list-none px-3 py-1.5 rounded-lg border border-blue-200 bg-blue-50 hover:bg-blue-100 text-blue-700 text-xs font-semibold transition">
                                    Edit
                                </summary>
                                <form method="POST" action="{{ route('admin.kategori.update', $k->id) }}"
                                      class="mt-2 p-3 bg-slate-50 rounded-xl border border-slate-200 flex items-center gap-2 w-64">
                                    @csrf
                                    @method('PUT')
                                    <input type="text" name="nama" value="{{ $k->nama }}" required
                                           class="flex-1 rounded-lg border border-slate-300 px-2.5 py-1 text-xs">
                                    <button type="submit" class="px-3 py-1 rounded-lg bg-slate-900 text-white text-xs font-semibold">Simpan</button>
                                </form>
                            </details>
                            <form method="POST" action="{{ route('admin.kategori.destroy', $k->id) }}"
                                  onsubmit="return confirm('Hapus kategori {{ $k->nama }}?')" class="inline">
                                @csrf
                                @method('DELETE')
                                <button type="submit"
                                        class="px-3 py-1.5 rounded-lg border border-rose-200 bg-rose-50 hover:bg-rose-100 text-rose-700 text-xs font-semibold transition">
                                    Hapus
                                </button>
                            </form>
                        </div>
                    </td>
                </tr>
                @empty
                <tr>
                    <td colspan="3" class="px-5 py-12 text-center text-slate-500 text-sm">Belum ada kategori produk.</td>
                </tr>
                @endforelse
            </tbody>
        </table>
    </div>
</div>
@endsection
