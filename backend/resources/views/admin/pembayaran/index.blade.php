@extends('admin.layout')
@section('title', 'Manajemen Pembayaran')

@section('content')
<form method="GET" class="flex gap-3">
    <select name="status" class="rounded-xl border border-slate-300 bg-white px-3.5 py-2 text-sm">
        <option value="">Semua Status</option>
        @foreach (['menunggu_pembayaran', 'dibayar', 'kedaluwarsa', 'ditolak', 'gagal'] as $st)
            <option value="{{ $st }}" {{ $status === $st ? 'selected' : '' }}>{{ strtoupper($st) }}</option>
        @endforeach
    </select>
    <button type="submit" class="rounded-xl bg-slate-900 text-white px-4 py-2 text-sm">Filter</button>
</form>

<div class="bg-white rounded-2xl border border-slate-200 overflow-hidden">
    <div class="overflow-x-auto">
        <table class="w-full text-sm text-left">
            <thead class="bg-slate-50 text-xs text-slate-500 uppercase">
                <tr>
                    <th class="px-4 py-3">Pesanan</th>
                    <th class="px-4 py-3">Referensi</th>
                    <th class="px-4 py-3">Metode</th>
                    <th class="px-4 py-3">Nominal</th>
                    <th class="px-4 py-3">Status</th>
                    <th class="px-4 py-3">Percobaan</th>
                    <th class="px-4 py-3">Aksi</th>
                </tr>
            </thead>
            <tbody class="divide-y divide-slate-100">
                @forelse ($pembayaran as $pay)
                    <tr>
                        <td class="px-4 py-3 font-medium">{{ $pay->pesanan?->nomor_pesanan ?? '-' }}</td>
                        <td class="px-4 py-3 text-xs">{{ $pay->referensi_transaksi }}</td>
                        <td class="px-4 py-3">
                            {{ $pay->metodePembayaran?->nama ?? '-' }}
                            @if ($pay->va_bank)
                                <span class="text-xs text-slate-500">({{ $pay->va_bank }} {{ $pay->va_number }})</span>
                            @endif
                        </td>
                        <td class="px-4 py-3">Rp {{ number_format($pay->nominal, 0, ',', '.') }}</td>
                        <td class="px-4 py-3 font-semibold">{{ strtoupper($pay->status) }}</td>
                        <td class="px-4 py-3">{{ $pay->jumlah_percobaan }}/3 {{ $pay->terkunci ? '(TERKUNCI)' : '' }}</td>
                        <td class="px-4 py-3 space-y-1">
                            @php $kode = $pay->metodePembayaran?->kode ?? ''; @endphp
                            @if (in_array($kode, ['cod', 'tunai_di_tempat'], true) && $pay->status !== 'dibayar')
                                <form method="POST" action="{{ route('admin.pembayaran.cod', $pay->id) }}" class="inline">
                                    @csrf @method('PATCH')
                                    <input type="hidden" name="status" value="dibayar">
                                    <button type="submit" class="px-2.5 py-1 rounded-lg bg-emerald-600 text-white text-xs">Konfirmasi COD</button>
                                </form>
                            @elseif (!in_array($kode, ['cod', 'tunai_di_tempat'], true))
                                <span class="text-xs text-slate-400">Otomatis via Webhook Midtrans</span>
                            @endif

                            @if ($pay->terkunci || $pay->status === 'gagal')
                                <form method="POST" action="{{ route('admin.pembayaran.pulihkan', $pay->id) }}" class="flex gap-1 mt-1">
                                    @csrf
                                    <input name="catatan" placeholder="Alasan pemulihan" required class="rounded-lg border border-slate-300 px-2 py-1 text-xs">
                                    <button type="submit" class="px-2.5 py-1 rounded-lg bg-slate-900 text-white text-xs">Pulihkan</button>
                                </form>
                            @endif
                        </td>
                    </tr>
                @empty
                    <tr><td colspan="7" class="px-4 py-6 text-center text-slate-400">Belum ada data pembayaran.</td></tr>
                @endforelse
            </tbody>
        </table>
    </div>
    <div class="p-4">{{ $pembayaran->links() }}</div>
</div>
@endsection
