@extends('admin.layout')

@section('title', 'Banner Promosi - ATK Mart Admin')

@section('content')
<div class="d-flex justify-content-between align-items-center mb-4">
    <div>
        <h4 class="fw-bold mb-1">Banner Promosi</h4>
        <p class="text-muted mb-0">Kelola banner iklan pada halaman katalog pembeli.</p>
    </div>
    <a href="{{ route('admin.banners.create') }}" class="btn btn-primary">+ Tambah Banner</a>
</div>

<div class="card border-0 shadow-sm">
    <div class="table-responsive">
        <table class="table table-hover align-middle mb-0">
            <thead class="table-light">
                <tr>
                    <th>Urutan</th>
                    <th>Gambar</th>
                    <th>Judul</th>
                    <th>Status</th>
                    <th class="text-end">Aksi</th>
                </tr>
            </thead>
            <tbody>
                @forelse($banners as $b)
                <tr>
                    <td>{{ $b->urutan }}</td>
                    <td><img src="{{ $b->gambar_url }}" alt="{{ $b->judul }}" style="height:48px;width:96px;object-fit:cover;border-radius:6px;"></td>
                    <td>
                        <div class="fw-semibold">{{ $b->judul }}</div>
                        @if($b->deskripsi)
                            <small class="text-muted">{{ \Illuminate\Support\Str::limit($b->deskripsi, 60) }}</small>
                        @endif
                    </td>
                    <td>
                        <span class="badge {{ $b->aktif ? 'bg-success' : 'bg-secondary' }}">{{ $b->aktif ? 'Aktif' : 'Nonaktif' }}</span>
                    </td>
                    <td class="text-end">
                        <a href="{{ route('admin.banners.edit', $b) }}" class="btn btn-sm btn-outline-primary">Edit</a>
                        <form action="{{ route('admin.banners.toggle', $b) }}" method="POST" class="d-inline">
                            @csrf
                            @method('PATCH')
                            <button type="submit" class="btn btn-sm {{ $b->aktif ? 'btn-outline-warning' : 'btn-outline-success' }}">
                                {{ $b->aktif ? 'Nonaktifkan' : 'Aktifkan' }}
                            </button>
                        </form>
                        <form action="{{ route('admin.banners.destroy', $b) }}" method="POST" class="d-inline" onsubmit="return confirm('Hapus banner ini?')">
                            @csrf
                            @method('DELETE')
                            <button type="submit" class="btn btn-sm btn-outline-danger">Hapus</button>
                        </form>
                    </td>
                </tr>
                @empty
                <tr><td colspan="5" class="text-center py-4 text-muted">Belum ada banner promosi.</td></tr>
                @endforelse
            </tbody>
        </table>
    </div>
    @if($banners->hasPages())
    <div class="card-footer bg-white">{{ $banners->links() }}</div>
    @endif
</div>
@endsection
