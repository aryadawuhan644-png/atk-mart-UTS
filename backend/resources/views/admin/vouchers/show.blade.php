@extends('admin.layout')

@section('title', 'Detail Voucher ' . $voucher->kode . ' - ATK Mart Admin')

@section('content')
<div class="mb-4">
    <a href="{{ route('admin.vouchers.index') }}" class="text-decoration-none">&larr; Kembali ke Daftar Voucher</a>
    <h4 class="fw-bold mt-2">Detail Voucher: <span class="badge bg-dark">{{ $voucher->kode }}</span></h4>
</div>

<div class="card border-0 shadow-sm mb-4">
    <div class="card-body">
        <div class="row g-3">
            <div class="col-md-6"><strong>Nama:</strong> {{ $voucher->nama }}</div>
            <div class="col-md-6"><strong>Status:</strong> {{ $voucher->aktif ? 'Aktif' : 'Nonaktif' }}</div>
            <div class="col-md-6"><strong>Diskon:</strong> {{ $voucher->jenis_diskon === 'persentase' ? $voucher->nilai_diskon . '%' : 'Rp ' . number_format($voucher->nilai_diskon, 0, ',', '.') }}</div>
            <div class="col-md-6"><strong>Kuota Terpakai:</strong> {{ $voucher->kuota_terpakai }} / {{ $voucher->kuota_total ?? '∞' }}</div>
        </div>
    </div>
</div>

<div class="card border-0 shadow-sm">
    <div class="card-header bg-white fw-bold">Riwayat Penggunaan Voucher</div>
    <div class="table-responsive">
        <table class="table table-sm align-middle mb-0">
            <thead class="table-light">
                <tr>
                    <th>Waktu</th>
                    <th>Pembeli</th>
                    <th>Nomor Pesanan</th>
                    <th>Nilai Diskon</th>
                    <th>Status</th>
                </tr>
            </thead>
            <tbody>
                @forelse($usages as $u)
                <tr>
                    <td>{{ $u->created_at?->format('d/m/Y H:i') }}</td>
                    <td>{{ $u->pelanggan?->nama ?? '-' }}</td>
                    <td>{{ $u->pesanan?->nomor_pesanan ?? '-' }}</td>
                    <td>Rp {{ number_format($u->nilai_diskon, 0, ',', '.') }}</td>
                    <td><span class="badge {{ $u->status === 'digunakan' ? 'bg-success' : 'bg-secondary' }}">{{ $u->status }}</span></td>
                </tr>
                @empty
                <tr><td colspan="5" class="text-center py-3 text-muted">Belum ada penggunaan.</td></tr>
                @endforelse
            </tbody>
        </table>
    </div>
</div>
@endsection
