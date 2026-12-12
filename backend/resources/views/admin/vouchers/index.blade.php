@extends('admin.layout')

@section('title', 'Manajemen Voucher - ATK Mart Admin')

@section('content')
<div class="d-flex justify-content-between align-items-center mb-4">
    <div>
        <h4 class="fw-bold mb-1">Manajemen Voucher & Kode Promo</h4>
        <p class="text-muted mb-0">Kelola voucher potongan harga produk untuk pembeli ATK Mart.</p>
    </div>
    <a href="{{ route('admin.vouchers.create') }}" class="btn btn-primary">+ Tambah Voucher</a>
</div>

<div class="card border-0 shadow-sm">
    <div class="table-responsive">
        <table class="table table-hover align-middle mb-0">
            <thead class="table-light">
                <tr>
                    <th>Kode</th>
                    <th>Nama</th>
                    <th>Diskon</th>
                    <th>Min. Belanja</th>
                    <th>Kuota</th>
                    <th>Masa Berlaku</th>
                    <th>Status</th>
                    <th class="text-end">Aksi</th>
                </tr>
            </thead>
            <tbody>
                @forelse($vouchers as $v)
                <tr>
                    <td><span class="badge bg-dark font-monospace">{{ $v->kode }}</span></td>
                    <td>{{ $v->nama }}</td>
                    <td>
                        @if($v->jenis_diskon === 'persentase')
                            {{ $v->nilai_diskon }}%
                            @if($v->maksimal_potongan)
                                <small class="text-muted">(Maks Rp {{ number_format($v->maksimal_potongan, 0, ',', '.') }})</small>
                            @endif
                        @else
                            Rp {{ number_format($v->nilai_diskon, 0, ',', '.') }}
                        @endif
                    </td>
                    <td>Rp {{ number_format($v->minimum_pembelian, 0, ',', '.') }}</td>
                    <td>{{ $v->kuota_terpakai }} / {{ $v->kuota_total ?? '∞' }}</td>
                    <td>
                        <small>
                            {{ $v->tanggal_mulai ? $v->tanggal_mulai->format('d/m/Y H:i') : 'Sekarang' }}
                            s/d
                            {{ $v->tanggal_berakhir ? $v->tanggal_berakhir->format('d/m/Y H:i') : 'Selamanya' }}
                        </small>
                    </td>
                    <td>
                        <span class="badge {{ $v->aktif ? 'bg-success' : 'bg-secondary' }}">
                            {{ $v->aktif ? 'Aktif' : 'Nonaktif' }}
                        </span>
                    </td>
                    <td class="text-end">
                        <a href="{{ route('admin.vouchers.show', $v) }}" class="btn btn-sm btn-outline-info">Detail</a>
                        <a href="{{ route('admin.vouchers.edit', $v) }}" class="btn btn-sm btn-outline-primary">Edit</a>
                        <form action="{{ route('admin.vouchers.toggle', $v) }}" method="POST" class="d-inline">
                            @csrf
                            @method('PATCH')
                            <button type="submit" class="btn btn-sm {{ $v->aktif ? 'btn-outline-warning' : 'btn-outline-success' }}">
                                {{ $v->aktif ? 'Nonaktifkan' : 'Aktifkan' }}
                            </button>
                        </form>
                    </td>
                </tr>
                @empty
                <tr>
                    <td colspan="8" class="text-center py-4 text-muted">Belum ada voucher.</td>
                </tr>
                @endforelse
            </tbody>
        </table>
    </div>
    @if($vouchers->hasPages())
    <div class="card-footer bg-white">
        {{ $vouchers->links() }}
    </div>
    @endif
</div>
@endsection
