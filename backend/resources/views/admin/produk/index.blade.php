@extends('admin.layout')
@section('title', 'Manajemen Produk')

@section('content')
<div class="bg-white p-5 rounded-2xl border border-slate-200">
    <h3 class="font-semibold mb-3">Tambah Produk Baru</h3>
    <form method="POST" action="{{ route('admin.produk.store') }}" enctype="multipart/form-data" class="grid grid-cols-1 md:grid-cols-6 gap-3">
        @csrf
        <input name="nama" placeholder="Nama produk" required class="md:col-span-2 rounded-xl border border-slate-300 px-3 py-2 text-sm">
        <select name="kategori" required class="rounded-xl border border-slate-300 bg-white px-3 py-2 text-sm">
            <option value="">Pilih Kategori</option>
            @foreach ($kategoris as $k)
                <option value="{{ $k }}" @selected(old('kategori') === $k)>{{ $k }}</option>
            @endforeach
        </select>
        <input name="harga" type="number" min="0" placeholder="Harga (Rp)" required class="rounded-xl border border-slate-300 px-3 py-2 text-sm">
        <input name="stok" type="number" min="0" placeholder="Stok" required class="rounded-xl border border-slate-300 px-3 py-2 text-sm">
        <input name="berat_gram" type="number" min="1" placeholder="Berat (gram)" required class="rounded-xl border border-slate-300 px-3 py-2 text-sm">
        <input name="gambar" type="file" accept="image/jpeg,image/png,image/webp" class="md:col-span-2 rounded-xl border border-slate-300 px-3 py-1.5 text-xs">
        <button type="submit" class="rounded-xl bg-slate-900 text-white px-4 py-2 text-sm font-semibold">Simpan</button>
    </form>
</div>

<form method="GET" class="flex flex-wrap gap-3">
    <input name="q" value="{{ $q }}" placeholder="Cari nama produk..." class="rounded-xl border border-slate-300 bg-white px-3.5 py-2 text-sm">
    <select name="kategori" class="rounded-xl border border-slate-300 bg-white px-3.5 py-2 text-sm">
        <option value="">Semua Kategori</option>
        @foreach ($kategoris as $k)
            <option value="{{ $k }}" {{ $kategori === $k ? 'selected' : '' }}>{{ $k }}</option>
        @endforeach
    </select>
    <button type="submit" class="rounded-xl bg-slate-900 text-white px-4 py-2 text-sm">Cari</button>
</form>

<div class="bg-white rounded-2xl border border-slate-200 overflow-hidden">
    <div class="overflow-x-auto">
        <table class="w-full text-sm text-left">
            <thead class="bg-slate-50 text-xs text-slate-500 uppercase">
                <tr>
                    <th class="px-4 py-3">Gambar</th>
                    <th class="px-4 py-3">Nama</th>
                    <th class="px-4 py-3">Kategori</th>
                    <th class="px-4 py-3">Harga</th>
                    <th class="px-4 py-3">Stok</th>
                    <th class="px-4 py-3">Berat (g)</th>
                    <th class="px-4 py-3">Status</th>
                    <th class="px-4 py-3">Aksi</th>
                </tr>
            </thead>
            <tbody class="divide-y divide-slate-100">
                @forelse ($produk as $item)
                    @php
                        $thumbUrl = \App\Services\ProductImageService::publicUrl($item->gambar, true);
                    @endphp
                    <tr>
                        <td class="px-4 py-3">
                            @if ($thumbUrl)
                                <img
                                    src="{{ $thumbUrl }}"
                                    alt="{{ $item->nama }}"
                                    loading="lazy"
                                    class="h-12 w-12 rounded-lg object-cover border border-slate-200 bg-slate-50"
                                >
                            @else
                                <div class="h-12 w-12 rounded-lg border border-dashed border-slate-300 bg-slate-50 flex items-center justify-center text-[10px] text-slate-400">
                                    No img
                                </div>
                            @endif
                        </td>
                        <td class="px-4 py-3 font-medium">{{ $item->nama }}</td>
                        <td class="px-4 py-3">{{ $item->kategori ?? '-' }}</td>
                        <td class="px-4 py-3">Rp {{ number_format($item->harga, 0, ',', '.') }}</td>
                        <td class="px-4 py-3">{{ $item->stok }}</td>
                        <td class="px-4 py-3">{{ $item->berat ?? '-' }}</td>
                        <td class="px-4 py-3">{{ $item->tersedia ? 'Tersedia' : 'Nonaktif' }}</td>
                        <td class="px-4 py-3 space-y-1">
                            <details class="inline-block">
                                <summary class="cursor-pointer text-xs text-blue-600 hover:underline font-medium">Edit</summary>
                                <form method="POST" action="{{ route('admin.produk.update', $item->id) }}" enctype="multipart/form-data" class="mt-2 p-3 bg-slate-50 rounded-xl border border-slate-200 space-y-2 w-64">
                                    @csrf @method('PUT')
                                    <input name="nama" value="{{ $item->nama }}" required class="w-full rounded-lg border border-slate-300 px-2 py-1 text-xs">
                                    <select name="kategori" required class="w-full rounded-lg border border-slate-300 bg-white px-2 py-1 text-xs">
                                        <option value="">Pilih Kategori</option>
                                        @foreach ($kategoris as $k)
                                            <option value="{{ $k }}" @selected($item->kategori === $k)>{{ $k }}</option>
                                        @endforeach
                                    </select>
                                    <input name="harga" type="number" min="0" value="{{ $item->harga }}" required class="w-full rounded-lg border border-slate-300 px-2 py-1 text-xs">
                                    <input name="stok" type="number" min="0" value="{{ $item->stok }}" required class="w-full rounded-lg border border-slate-300 px-2 py-1 text-xs">
                                    <input name="berat_gram" type="number" min="1" value="{{ $item->berat }}" class="w-full rounded-lg border border-slate-300 px-2 py-1 text-xs" placeholder="Berat (g)">
                                    <input name="gambar" type="file" accept="image/jpeg,image/png,image/webp" class="w-full text-xs">
                                    <button type="submit" class="w-full rounded-lg bg-slate-900 text-white py-1 text-xs font-semibold">Simpan Perubahan</button>
                                </form>
                            </details>
                            <form method="POST" action="{{ route('admin.produk.destroy', $item->id) }}" onsubmit="return confirm('Hapus atau nonaktifkan produk ini?')">
                                @csrf @method('DELETE')
                                <button type="submit" class="text-xs text-red-600 hover:underline">Hapus/Nonaktifkan</button>
                            </form>
                        </td>
                    </tr>
                @empty
                    <tr><td colspan="8" class="px-4 py-6 text-center text-slate-400">Belum ada produk.</td></tr>
                @endforelse
            </tbody>
        </table>
    </div>
    <div class="p-4">{{ $produk->links() }}</div>
</div>
@endsection
