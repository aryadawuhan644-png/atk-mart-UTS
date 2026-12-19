@extends('admin.layout')
@section('title', 'Pengembalian Dana (Refund Manual)')

@section('content')
<div class="bg-white rounded-2xl border border-slate-200 overflow-hidden">
    <div class="overflow-x-auto">
        <table class="w-full text-sm text-left">
            <thead class="bg-slate-50 text-xs text-slate-500 uppercase">
                <tr>
                    <th class="px-4 py-3">Pesanan</th>
                    <th class="px-4 py-3">Pembeli & Rekening Tujuan</th>
                    <th class="px-4 py-3">Nominal</th>
                    <th class="px-4 py-3">Alasan</th>
                    <th class="px-4 py-3">Status</th>
                    <th class="px-4 py-3">Tindakan Pengelola</th>
                </tr>
            </thead>
            <tbody class="divide-y divide-slate-100">
                @forelse ($refunds as $rf)
                    <tr>
                        <td class="px-4 py-3">
                            <div class="font-medium">{{ $rf->pesanan?->nomor_pesanan ?? '-' }}</div>
                            <div class="text-xs text-slate-500">{{ $rf->pembayaran?->metodePembayaran?->nama ?? '-' }}</div>
                        </td>
                        <td class="px-4 py-3">
                            <div class="font-medium">{{ $rf->atas_nama }}</div>
                            <div class="text-xs text-slate-500">{{ $rf->bank_tujuan }} • {{ $rf->nomor_rekening }}</div>
                        </td>
                        <td class="px-4 py-3 font-semibold">Rp {{ number_format($rf->nominal, 0, ',', '.') }}</td>
                        <td class="px-4 py-3 text-xs">{{ $rf->alasan }}</td>
                        <td class="px-4 py-3">
                            <span class="font-semibold">{{ strtoupper($rf->status) }}</span>
                            @if ($rf->referensi_transfer)
                                <div class="text-xs text-slate-500">Ref: {{ $rf->referensi_transfer }}</div>
                            @endif
                            @if ($rf->alasan_penolakan)
                                <div class="text-xs text-red-600">{{ $rf->alasan_penolakan }}</div>
                            @endif
                        </td>
                        <td class="px-4 py-3 space-y-2">
                            @if ($rf->status === 'menunggu_persetujuan')
                                <form method="POST" action="{{ route('admin.refund.proses', $rf->id) }}" class="inline">
                                    @csrf
                                    <button type="submit" class="px-2.5 py-1 rounded-lg bg-slate-900 text-white text-xs">Setujui (Proses)</button>
                                </form>
                                <form method="POST" action="{{ route('admin.refund.tolak', $rf->id) }}" class="flex gap-1 mt-1">
                                    @csrf
                                    <input name="alasan_penolakan" placeholder="Alasan penolakan" required class="rounded-lg border border-slate-300 px-2 py-1 text-xs">
                                    <button type="submit" class="px-2.5 py-1 rounded-lg bg-red-600 text-white text-xs">Tolak</button>
                                </form>
                            @elseif ($rf->status === 'diproses')
                                <form method="POST" action="{{ route('admin.refund.selesai', $rf->id) }}" enctype="multipart/form-data" class="space-y-1">
                                    @csrf
                                    <input name="referensi_transfer" placeholder="No. Referensi Transfer" required class="w-full rounded-lg border border-slate-300 px-2 py-1 text-xs">
                                    <input name="bukti_transfer" type="file" accept="image/jpeg,image/png,image/webp,application/pdf" required class="w-full text-xs">
                                    <button type="submit" class="px-2.5 py-1 rounded-lg bg-emerald-600 text-white text-xs font-semibold">Konfirmasi Dana Dikembalikan</button>
                                </form>
                            @else
                                <span class="text-xs text-slate-400">Selesai</span>
                            @endif
                        </td>
                    </tr>
                @empty
                    <tr><td colspan="6" class="px-4 py-6 text-center text-slate-400">Belum ada pengajuan pengembalian dana.</td></tr>
                @endforelse
            </tbody>
        </table>
    </div>
    <div class="p-4">{{ $refunds->links() }}</div>
</div>
@endsection
