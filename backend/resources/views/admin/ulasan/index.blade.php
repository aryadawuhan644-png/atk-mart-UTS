@extends('admin.layout')

@section('title', 'Manajemen Ulasan Produk')

@section('content')
<div>
    <h1 class="text-2xl font-bold text-slate-900">Manajemen Ulasan Produk</h1>
    <p class="text-sm text-slate-500 mt-1">Pantau rating pembeli dan moderasi ulasan produk ATK Mart.</p>
</div>

@if(isset($stats))
<div class="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-4">
    <div class="bg-white rounded-2xl border border-slate-200 shadow-sm p-5 flex items-center justify-between">
        <div>
            <div class="text-xs font-medium text-slate-500 uppercase tracking-wider">Total Ulasan</div>
            <div class="text-2xl font-bold text-slate-900 mt-1">{{ $stats['total'] }}</div>
        </div>
        <div class="w-11 h-11 rounded-xl bg-blue-50 text-blue-600 flex items-center justify-center">
            <svg class="w-6 h-6" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M8 10h.01M12 10h.01M16 10h.01M9 16H5a2 2 0 01-2-2V6a2 2 0 012-2h14a2 2 0 012 2v8a2 2 0 01-2 2h-5l-5 5v-5z"/></svg>
        </div>
    </div>
    <div class="bg-white rounded-2xl border border-slate-200 shadow-sm p-5 flex items-center justify-between">
        <div>
            <div class="text-xs font-medium text-slate-500 uppercase tracking-wider">Rata-rata Rating</div>
            <div class="text-2xl font-bold text-amber-500 mt-1">{{ number_format($stats['rata_rata'], 1) }} ★</div>
        </div>
        <div class="w-11 h-11 rounded-xl bg-amber-50 text-amber-500 flex items-center justify-center">
            <svg class="w-6 h-6" fill="currentColor" viewBox="0 0 20 20"><path d="M9.049 2.927c.3-.921 1.603-.921 1.902 0l1.07 3.292a1 1 0 00.95.69h3.462c.969 0 1.371 1.24.588 1.81l-2.8 2.034a1 1 0 00-.364 1.118l1.07 3.292c.3.921-.755 1.688-1.54 1.118l-2.8-2.034a1 1 0 00-1.175 0l-2.8 2.034c-.784.57-1.838-.197-1.539-1.118l1.07-3.292a1 1 0 00-.364-1.118L2.98 8.72c-.783-.57-.38-1.81.588-1.81h3.461a1 1 0 00.951-.69l1.07-3.292z"/></svg>
        </div>
    </div>
    <div class="bg-white rounded-2xl border border-slate-200 shadow-sm p-5 flex items-center justify-between">
        <div>
            <div class="text-xs font-medium text-slate-500 uppercase tracking-wider">Ulasan Bintang 5</div>
            <div class="text-2xl font-bold text-emerald-600 mt-1">{{ $stats['bintang_5'] }}</div>
        </div>
        <div class="w-11 h-11 rounded-xl bg-emerald-50 text-emerald-600 flex items-center justify-center">
            <svg class="w-6 h-6" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M5 13l4 4L19 7"/></svg>
        </div>
    </div>
    <div class="bg-white rounded-2xl border border-slate-200 shadow-sm p-5 flex items-center justify-between">
        <div>
            <div class="text-xs font-medium text-slate-500 uppercase tracking-wider">Disembunyikan</div>
            <div class="text-2xl font-bold text-slate-600 mt-1">{{ $stats['disembunyikan'] }}</div>
        </div>
        <div class="w-11 h-11 rounded-xl bg-slate-100 text-slate-500 flex items-center justify-center">
            <svg class="w-6 h-6" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M13.875 18.825A10.05 10.05 0 0112 19c-4.478 0-8.268-2.943-9.543-7a9.97 9.97 0 011.563-3.029m5.858.908a3 3 0 114.243 4.243M9.878 9.878l4.242 4.242M9.88 9.88l-3.29-3.29m7.532 7.532l3.29 3.29M3 3l3.59 3.59m0 0A9.953 9.953 0 0112 5c4.478 0 8.268 2.943 9.543 7a10.025 10.025 0 01-4.132 5.411m0 0L21 21"/></svg>
        </div>
    </div>
</div>
@endif

<div class="bg-white rounded-2xl border border-slate-200 shadow-sm p-4">
    <form method="GET" action="{{ route('admin.ulasan.index') }}" class="flex flex-col md:flex-row items-stretch md:items-center gap-3">
        <div class="relative flex-1">
            <span class="absolute inset-y-0 left-3 flex items-center text-slate-400">
                <svg class="w-4 h-4" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M21 21l-6-6m2-5a7 7 0 11-14 0 7 7 0 0114 0z"/></svg>
            </span>
            <input type="text" name="q" value="{{ request('q') }}" placeholder="Cari produk, pembeli, atau isi ulasan..."
                   class="w-full pl-9 pr-3.5 py-2 rounded-xl border border-slate-300 text-sm focus:border-blue-500 focus:outline-none">
        </div>
        <div class="w-full md:w-48">
            <select name="rating" class="w-full px-3.5 py-2 rounded-xl border border-slate-300 text-sm bg-white focus:border-blue-500 focus:outline-none">
                <option value="">Semua Rating</option>
                @for($r = 5; $r >= 1; $r--)
                    <option value="{{ $r }}" @selected((int) request('rating') === $r)>{{ $r }} Bintang</option>
                @endfor
            </select>
        </div>
        <div class="flex items-center gap-2">
            <button type="submit" class="px-4 py-2 rounded-xl bg-blue-600 hover:bg-blue-700 text-white text-sm font-semibold transition">
                Filter
            </button>
            <a href="{{ route('admin.ulasan.index') }}" class="px-4 py-2 rounded-xl border border-slate-300 bg-white hover:bg-slate-50 text-slate-700 text-sm font-medium transition">
                Reset
            </a>
        </div>
    </form>
</div>

<div class="bg-white rounded-2xl border border-slate-200 shadow-sm overflow-hidden">
    <div class="overflow-x-auto">
        <table class="w-full text-left border-collapse">
            <thead>
                <tr class="bg-slate-50 border-b border-slate-200 text-xs font-semibold text-slate-500 uppercase tracking-wider">
                    <th class="px-5 py-3.5">Produk &amp; Pembeli</th>
                    <th class="px-5 py-3.5">Rating</th>
                    <th class="px-5 py-3.5">Ulasan</th>
                    <th class="px-5 py-3.5">Foto</th>
                    <th class="px-5 py-3.5">Tanggal</th>
                    <th class="px-5 py-3.5">Status</th>
                    <th class="px-5 py-3.5 text-right">Aksi</th>
                </tr>
            </thead>
            <tbody class="divide-y divide-slate-100 text-sm">
                @forelse($ulasan as $u)
                <tr class="hover:bg-slate-50/70 transition">
                    <td class="px-5 py-4">
                        <div class="font-semibold text-slate-900">{{ $u->produk?->nama ?? '-' }}</div>
                        <div class="text-xs text-slate-500 mt-0.5">Oleh: {{ $u->pelanggan?->nama ?? 'Pembeli' }}</div>
                    </td>
                    <td class="px-5 py-4 whitespace-nowrap">
                        <span class="text-amber-400 text-base leading-none">
                            @for($i = 1; $i <= 5; $i++)
                                {{ $i <= $u->rating ? '★' : '☆' }}
                            @endfor
                        </span>
                        <span class="text-xs text-slate-500 ml-1">({{ $u->rating }})</span>
                    </td>
                    <td class="px-5 py-4 text-slate-700 max-w-xs">{{ $u->komentar ?: '-' }}</td>
                    <td class="px-5 py-4">
                        @if($u->fotos->isNotEmpty())
                            <div class="flex items-center gap-1.5">
                                @foreach($u->fotos->take(3) as $f)
                                    <img src="{{ $f->url }}" alt="Foto ulasan" class="w-9 h-9 rounded-lg object-cover border border-slate-200">
                                @endforeach
                            </div>
                        @else
                            <span class="text-slate-400 text-xs">-</span>
                        @endif
                    </td>
                    <td class="px-5 py-4 whitespace-nowrap text-xs text-slate-500">{{ $u->created_at?->format('d/m/Y H:i') }}</td>
                    <td class="px-5 py-4 whitespace-nowrap">
                        @if($u->status_moderasi === 'disetujui')
                            <span class="inline-flex items-center px-2.5 py-1 rounded-full text-xs font-semibold bg-emerald-50 text-emerald-700 border border-emerald-200">Disetujui</span>
                        @else
                            <span class="inline-flex items-center px-2.5 py-1 rounded-full text-xs font-semibold bg-slate-100 text-slate-600 border border-slate-200">Disembunyikan</span>
                        @endif
                    </td>
                    <td class="px-5 py-4 whitespace-nowrap text-right">
                        <form method="POST" action="{{ route('admin.ulasan.moderate', $u) }}" class="inline">
                            @csrf
                            @method('PATCH')
                            <input type="hidden" name="status_moderasi" value="{{ $u->status_moderasi === 'disetujui' ? 'disembunyikan' : 'disetujui' }}">
                            <button type="submit"
                                    class="px-3 py-1.5 rounded-lg border text-xs font-medium transition {{ $u->status_moderasi === 'disetujui' ? 'border-amber-200 bg-amber-50 hover:bg-amber-100 text-amber-700' : 'border-emerald-200 bg-emerald-50 hover:bg-emerald-100 text-emerald-700' }}">
                                {{ $u->status_moderasi === 'disetujui' ? 'Sembunyikan' : 'Setujui' }}
                            </button>
                        </form>
                    </td>
                </tr>
                @empty
                <tr><td colspan="7" class="px-5 py-12 text-center text-slate-500 text-sm">Belum ada ulasan produk.</td></tr>
                @endforelse
            </tbody>
        </table>
    </div>
    @if($ulasan->hasPages())
    <div class="px-5 py-3 border-t border-slate-100 bg-white">{{ $ulasan->links() }}</div>
    @endif
</div>
@endsection
