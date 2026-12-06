@extends('admin.layout')
@section('title', 'Persediaan / Stok')

@section('content')
<div class="flex gap-2">
    <a href="{{ route('admin.stok.index', ['filter' => 'semua']) }}" class="px-3.5 py-2 rounded-xl text-sm {{ $filter === 'semua' ? 'bg-slate-900 text-white' : 'bg-white border border-slate-300' }}">Semua</a>
    <a href="{{ route('admin.stok.index', ['filter' => 'menipis']) }}" class="px-3.5 py-2 rounded-xl text-sm {{ $filter === 'menipis' ? 'bg-slate-900 text-white' : 'bg-white border border-slate-300' }}">Stok Menipis (&le; 5)</a>
    <a href="{{ route('admin.stok.index', ['filter' => 'habis']) }}" class="px-3.5 py-2 rounded-xl text-sm {{ $filter === 'habis' ? 'bg-slate-900 text-white' : 'bg-white border border-slate-300' }}">Stok Habis</a>
</div>

<div class="bg-white rounded-2xl border border-slate-200 overflow-hidden">
    <div class="overflow-x-auto">
        <table class="w-full text-sm text-left">
            <thead class="bg-slate-50 text-xs text-slate-500 uppercase">
                <tr>
                    <th class="px-4 py-3">Produk</th>
                    <th class="px-4 py-3">Stok Saat Ini</th>
                    <th class="px-4 py-3">Penyesuaian Stok</th>
                </tr>
            </thead>
            <tbody class="divide-y divide-slate-100">
                @foreach ($produk as $p)
                    <tr>
                        <td class="px-4 py-3 font-medium">{{ $p->nama }}</td>
                        <td class="px-4 py-3 font-semibold">{{ $p->stok }}</td>
                        <td class="px-4 py-3">
                            <form method="POST" action="{{ route('admin.stok.adjust', $p->id) }}" class="flex flex-wrap gap-2">
                                @csrf
                                <select name="jenis" class="rounded-lg border border-slate-300 px-2 py-1 text-xs">
                                    <option value="tambah">Tambah</option>
                                    <option value="kurangi">Kurangi</option>
                                </select>
                                <input name="jumlah" type="number" min="1" placeholder="Qty" required class="w-20 rounded-lg border border-slate-300 px-2 py-1 text-xs">
                                <input name="alasan" placeholder="Alasan wajib" required class="rounded-lg border border-slate-300 px-2 py-1 text-xs">
                                <button type="submit" class="px-3 py-1 rounded-lg bg-slate-900 text-white text-xs">Simpan</button>
                            </form>
                        </td>
                    </tr>
                @endforeach
            </tbody>
        </table>
    </div>
    <div class="p-4">{{ $produk->links() }}</div>
</div>
@endsection
