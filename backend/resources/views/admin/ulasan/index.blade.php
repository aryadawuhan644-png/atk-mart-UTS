@extends('admin.layout')

@section('title', 'Moderasi Ulasan Produk - ATK Mart Admin')

@section('content')
<div class="mb-4">
    <h4 class="fw-bold mb-1">Moderasi Ulasan Produk</h4>
    <p class="text-muted mb-0">Kelola visibilitas ulasan dan rating pembeli.</p>
</div>

<div class="card border-0 shadow-sm">
    <div class="table-responsive">
        <table class="table table-hover align-middle mb-0">
            <thead class="table-light">
                <tr>
                    <th>Produk</th>
                    <th>Pembeli</th>
                    <th>Rating</th>
                    <th>Komentar</th>
                    <th>Foto</th>
                    <th>Status</th>
                    <th class="text-end">Aksi</th>
                </tr>
            </thead>
            <tbody>
                @forelse($ulasan as $u)
                <tr>
                    <td>{{ $u->produk?->nama ?? '-' }}</td>
                    <td>{{ $u->pelanggan?->nama ?? '-' }}</td>
                    <td><span class="badge bg-warning text-dark">{{ $u->rating }} ★</span></td>
                    <td>{{ \Illuminate\Support\Str::limit($u->komentar ?? '-', 80) }}</td>
                    <td>{{ $u->fotos->count() }}</td>
                    <td>
                        <span class="badge {{ $u->status_moderasi === 'disetujui' ? 'bg-success' : 'bg-secondary' }}">
                            {{ $u->status_moderasi }}
                        </span>
                    </td>
                    <td class="text-end">
                        <form method="POST" action="{{ route('admin.ulasan.moderate', $u) }}" class="d-inline">
                            @csrf
                            @method('PATCH')
                            <input type="hidden" name="status_moderasi" value="{{ $u->status_moderasi === 'disetujui' ? 'disembunyikan' : 'disetujui' }}">
                            <button type="submit" class="btn btn-sm {{ $u->status_moderasi === 'disetujui' ? 'btn-outline-warning' : 'btn-outline-success' }}">
                                {{ $u->status_moderasi === 'disetujui' ? 'Sembunyikan' : 'Setujui' }}
                            </button>
                        </form>
                    </td>
                </tr>
                @empty
                <tr><td colspan="7" class="text-center py-4 text-muted">Belum ada ulasan produk.</td></tr>
                @endforelse
            </tbody>
        </table>
    </div>
    @if($ulasan->hasPages())
    <div class="card-footer bg-white">{{ $ulasan->links() }}</div>
    @endif
</div>
@endsection
