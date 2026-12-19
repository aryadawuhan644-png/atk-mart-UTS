@extends('admin.layout')
@section('title', 'Pengiriman RajaOngkir V2')

@section('content')
<div class="grid grid-cols-1 md:grid-cols-3 gap-4">
    <div class="bg-white p-5 rounded-2xl border border-slate-200">
        <div class="text-xs text-slate-500">Status Koneksi RajaOngkir V2</div>
        <div class="text-lg font-bold mt-1 {{ $rajaOngkirConfigured ? 'text-emerald-600' : 'text-red-600' }}">
            {{ $rajaOngkirConfigured ? 'TERHUBUNG' : 'BELUM KONFIGURASI' }}
        </div>
        <div class="text-xs text-slate-500 mt-1">{{ $baseUrl }}</div>
    </div>
    <div class="bg-white p-5 rounded-2xl border border-slate-200">
        <div class="text-xs text-slate-500">Origin Pengiriman Toko</div>
        <div class="text-lg font-bold mt-1">ID {{ $originId ?? '-' }}</div>
        <div class="text-xs text-slate-500 mt-1">Pandanmulyo, Tajinan, Kab. Malang</div>
    </div>
    <div class="bg-white p-5 rounded-2xl border border-slate-200">
        <div class="text-xs text-slate-500">Sumber Tarif Checkout</div>
        <div class="text-lg font-bold mt-1">RajaOngkir API (Real-Time)</div>
        <div class="text-xs text-slate-500 mt-1">Berdasarkan tujuan & berat total gram</div>
    </div>
</div>

<div class="bg-white rounded-2xl border border-slate-200 overflow-hidden">
    <div class="px-5 py-4 border-b border-slate-200 font-semibold">Riwayat Pengiriman Pesanan (Snapshot Ongkir)</div>
    <div class="overflow-x-auto">
        <table class="w-full text-sm text-left">
            <thead class="bg-slate-50 text-xs text-slate-500 uppercase">
                <tr>
                    <th class="px-4 py-3">Nomor Pesanan</th>
                    <th class="px-4 py-3">Penerima</th>
                    <th class="px-4 py-3">Tujuan</th>
                    <th class="px-4 py-3">Kurir / Layanan</th>
                    <th class="px-4 py-3">Ongkir Tersimpan</th>
                    <th class="px-4 py-3">Status</th>
                </tr>
            </thead>
            <tbody class="divide-y divide-slate-100">
                @forelse ($pesananPengiriman as $p)
                    <tr>
                        <td class="px-4 py-3 font-medium">
                            <a href="{{ route('admin.pesanan.show', $p->id) }}" class="text-blue-600 hover:underline">{{ $p->nomor_pesanan }}</a>
                        </td>
                        <td class="px-4 py-3">{{ $p->nama_penerima }}</td>
                        <td class="px-4 py-3 text-xs">{{ $p->kota }}</td>
                        <td class="px-4 py-3">{{ strtoupper($p->rajaongkir_courier ?? $p->kurir?->nama ?? '-') }} {{ $p->rajaongkir_service ?? '' }}</td>
                        <td class="px-4 py-3 font-semibold">Rp {{ number_format($p->ongkos_kirim, 0, ',', '.') }}</td>
                        <td class="px-4 py-3">{{ strtoupper($p->status) }}</td>
                    </tr>
                @empty
                    <tr><td colspan="6" class="px-4 py-6 text-center text-slate-400">Belum ada data pengiriman pesanan.</td></tr>
                @endforelse
            </tbody>
        </table>
    </div>
</div>
@endsection
