@extends('admin.layout')
@section('title', 'Kategori Produk')

@section('content')
<div class="bg-white rounded-2xl border border-slate-200 overflow-hidden">
    <table class="w-full text-sm text-left">
        <thead class="bg-slate-50 text-xs text-slate-500 uppercase">
            <tr>
                <th class="px-4 py-3">Kategori</th>
                <th class="px-4 py-3">Jumlah Produk</th>
            </tr>
        </thead>
        <tbody class="divide-y divide-slate-100">
            @forelse ($kategoris as $k)
                <tr>
                    <td class="px-4 py-3 font-medium">{{ $k->kategori ?? 'Tanpa Kategori' }}</td>
                    <td class="px-4 py-3">{{ $k->jumlah_produk }}</td>
                </tr>
            @empty
                <tr><td colspan="2" class="px-4 py-6 text-center text-slate-400">Belum ada kategori.</td></tr>
            @endforelse
        </tbody>
    </table>
</div>
@endsection
