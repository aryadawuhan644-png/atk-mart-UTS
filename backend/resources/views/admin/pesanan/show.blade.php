@extends('admin.layout')
@section('title', 'Detail Pesanan ' . $pesanan->nomor_pesanan)

@section('content')
<div class="grid grid-cols-1 lg:grid-cols-3 gap-6">
    <div class="lg:col-span-2 space-y-6">
        <div class="bg-white p-5 rounded-2xl border border-slate-200 space-y-2 text-sm">
            <div class="font-semibold text-base mb-2">Informasi Pengiriman & Pembayaran</div>
            <div>Penerima: <strong>{{ $pesanan->nama_penerima }}</strong></div>
            <div>Alamat: {{ $pesanan->alamat }}, {{ $pesanan->kota }}</div>
            <div>Kurir: {{ $pesanan->kurir?->nama ?? trim(strtoupper((string) $pesanan->rajaongkir_courier) . ' ' . (string) $pesanan->rajaongkir_service) ?: '-' }}</div>
            <div>Metode Pembayaran: {{ $pesanan->metodePembayaran?->nama ?? '-' }}</div>
            @php
                $isRefunded = ($pesanan->status_pembayaran ?? '') === 'direfund' || ($pesanan->pembayaran?->status_refund ?? '') === 'berhasil';
            @endphp
            <div>Status Pembayaran: <strong>{{ $isRefunded ? 'REFUND BERHASIL' : strtoupper($pesanan->status_pembayaran ?? 'belum_dibayar') }}</strong></div>
            <div>Status Proses: <strong>{{ $isRefunded ? 'REFUND BERHASIL' : strtoupper($pesanan->status) }}</strong></div>
        </div>

        <div class="bg-white rounded-2xl border border-slate-200 overflow-hidden">
            <div class="px-5 py-4 border-b border-slate-200 font-semibold">Item Pesanan</div>
            <table class="w-full text-sm text-left">
                <thead class="bg-slate-50 text-xs text-slate-500 uppercase">
                    <tr>
                        <th class="px-4 py-3">Produk</th>
                        <th class="px-4 py-3">Harga</th>
                        <th class="px-4 py-3">Jumlah</th>
                        <th class="px-4 py-3">Subtotal</th>
                    </tr>
                </thead>
                <tbody class="divide-y divide-slate-100">
                    @foreach ($pesanan->detail as $d)
                        <tr>
                            <td class="px-4 py-3">{{ $d->nama_produk }}</td>
                            <td class="px-4 py-3">Rp {{ number_format($d->harga_satuan, 0, ',', '.') }}</td>
                            <td class="px-4 py-3">{{ $d->jumlah }}</td>
                            <td class="px-4 py-3">Rp {{ number_format($d->subtotal, 0, ',', '.') }}</td>
                        </tr>
                    @endforeach
                </tbody>
            </table>
            <div class="p-4 bg-slate-50 text-sm text-right space-y-1">
                <div>Subtotal: Rp {{ number_format($pesanan->subtotal, 0, ',', '.') }}</div>
                <div>Ongkir: Rp {{ number_format($pesanan->ongkos_kirim, 0, ',', '.') }}</div>
                <div class="font-bold text-base">Total: Rp {{ number_format($pesanan->total, 0, ',', '.') }}</div>
            </div>
        </div>
    </div>

    <div class="space-y-6">
        <div class="bg-white p-5 rounded-2xl border border-slate-200">
            <div class="font-semibold mb-3">Perbarui Status Proses</div>
            @php
                $kodeMetode = $pesanan->metodePembayaran?->kode ?? '';
                $isCod = in_array($kodeMetode, ['cod', 'tunai_di_tempat'], true);
                $belumLunasNonCod = !$isCod && ($pesanan->status_pembayaran ?? 'belum_dibayar') !== 'dibayar';
                $nextMap = [
                    'menunggu_pembayaran' => ['dibatalkan'],
                    'menunggu_konfirmasi' => ['diproses', 'dibatalkan'],
                    'diproses' => ['dikirim', 'dibatalkan'],
                    'dikirim' => ['selesai'],
                ];
                $allowedNext = $nextMap[$pesanan->status] ?? [];
                if ($belumLunasNonCod) {
                    $allowedNext = array_values(array_filter($allowedNext, fn ($s) => $s === 'dibatalkan'));
                }
                if ($isRefunded) {
                    $allowedNext = [];
                }
            @endphp
            @if ($isRefunded)
                <div class="mb-3 rounded-xl bg-teal-50 border border-teal-200 px-3 py-2 text-xs text-teal-800">
                    Transaksi ini sudah selesai direfund (<strong>REFUND BERHASIL</strong>). Tidak ada aksi lanjutan.
                </div>
            @elseif ($belumLunasNonCod)
                <div class="mb-3 rounded-xl bg-amber-50 border border-amber-200 px-3 py-2 text-xs text-amber-800">
                    Pesanan belum dibayar. Menunggu pembayaran terverifikasi sebelum dapat diproses, dikirim, atau diselesaikan.
                </div>
            @endif
            @if (count($allowedNext) > 0)
                <form method="POST" action="{{ route('admin.pesanan.status', $pesanan->id) }}" class="space-y-3">
                    @csrf @method('PATCH')
                    <select name="status" class="w-full rounded-xl border border-slate-300 px-3 py-2 text-sm">
                        @foreach ($allowedNext as $st)
                            <option value="{{ $st }}">{{ strtoupper($st) }}</option>
                        @endforeach
                    </select>
                    <input name="catatan" placeholder="Catatan / nomor resi" class="w-full rounded-xl border border-slate-300 px-3 py-2 text-sm">
                    <button type="submit" class="w-full rounded-xl bg-slate-900 text-white py-2 text-sm font-semibold">Simpan Status</button>
                </form>
            @else
                <div class="text-xs text-slate-500">Tidak ada transisi status lanjutan yang tersedia.</div>
            @endif
        </div>

        <div class="bg-white p-5 rounded-2xl border border-slate-200">
            <div class="font-semibold mb-3">Riwayat Status Pesanan</div>
            <div class="space-y-2 text-xs">
                @forelse ($pesanan->riwayatStatus as $r)
                    <div class="border-l-2 border-slate-300 pl-3 py-1">
                        <div class="font-semibold">{{ strtoupper($r->status_baru) }} ({{ $r->aktor }})</div>
                        <div class="text-slate-500">{{ $r->catatan }}</div>
                        <div class="text-slate-400">{{ $r->created_at }}</div>
                    </div>
                @empty
                    <div class="text-slate-400">Belum ada riwayat.</div>
                @endforelse
            </div>
        </div>
    </div>
</div>
@endsection
