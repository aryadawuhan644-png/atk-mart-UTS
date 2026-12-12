<!DOCTYPE html>
<html lang="id">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>@yield('title', 'Dashboard Pengelola') — ATK Mart Aoen</title>
    <script src="https://cdn.tailwindcss.com"></script>
    @stack('styles')
</head>
<body class="bg-slate-50 text-slate-800 antialiased">
<div class="min-h-screen flex">
    <!-- Sidebar -->
    <aside id="sidebar" class="w-64 bg-slate-900 text-slate-100 flex-shrink-0 hidden md:flex flex-col">
        <div class="p-5 border-b border-slate-800">
            <div class="text-lg font-bold tracking-tight">ATK Mart Aoen</div>
            <div class="text-xs text-slate-400">Belanja Cerdas, Berkualitas!</div>
        </div>
        <nav class="flex-1 p-3 space-y-1 text-sm">
            @php
                $nav = [
                    ['route' => 'admin.dashboard', 'label' => 'Dashboard', 'match' => 'admin.dashboard'],
                    ['route' => 'admin.produk.index', 'label' => 'Produk', 'match' => 'admin.produk.*'],
                    ['route' => 'admin.kategori.index', 'label' => 'Kategori', 'match' => 'admin.kategori.*'],
                    ['route' => 'admin.stok.index', 'label' => 'Persediaan / Stok', 'match' => 'admin.stok.*'],
                    ['route' => 'admin.pesanan.index', 'label' => 'Pesanan', 'match' => 'admin.pesanan.*'],
                    ['route' => 'admin.pembayaran.index', 'label' => 'Pembayaran', 'match' => 'admin.pembayaran.*'],
                    ['route' => 'admin.refund.index', 'label' => 'Pengembalian Dana', 'match' => 'admin.refund.*'],
                    ['route' => 'admin.pengiriman.index', 'label' => 'Pengiriman', 'match' => 'admin.pengiriman.*'],
                    ['route' => 'admin.laporan', 'label' => 'Laporan', 'match' => 'admin.laporan*'],
                    ['route' => 'admin.pengaturan-toko.index', 'label' => 'Pengaturan Toko', 'match' => 'admin.pengaturan-toko.*'],
                    ['route' => 'admin.vouchers.index', 'label' => 'Voucher & Promo', 'match' => 'admin.vouchers.*'],
                    ['route' => 'admin.ulasan.index', 'label' => 'Ulasan Produk', 'match' => 'admin.ulasan.*'],
                    ['route' => 'admin.banners.index', 'label' => 'Banner Promosi', 'match' => 'admin.banners.*'],
                    ['route' => 'admin.profil', 'label' => 'Pengaturan Profil', 'match' => 'admin.profil*'],
                ];
            @endphp
            @foreach ($nav as $item)
                <a href="{{ route($item['route']) }}"
                   class="block px-3.5 py-2.5 rounded-xl transition {{ request()->routeIs($item['match']) ? 'bg-white text-slate-900 font-semibold' : 'text-slate-300 hover:bg-slate-800 hover:text-white' }}">
                    {{ $item['label'] }}
                </a>
            @endforeach
        </nav>
        <div class="p-3 border-t border-slate-800">
            <form method="POST" action="{{ route('logout') }}">
                @csrf
                <button type="submit" class="w-full text-left px-3.5 py-2.5 rounded-xl text-sm text-red-300 hover:bg-slate-800 hover:text-red-200 transition">
                    Logout
                </button>
            </form>
        </div>
    </aside>

    <!-- Main Content -->
    <div class="flex-1 flex flex-col min-w-0">
        <header class="bg-white border-b border-slate-200 px-6 py-3.5 flex items-center justify-between">
            <div class="flex items-center gap-3">
                <button type="button" onclick="document.getElementById('sidebar').classList.toggle('hidden')"
                        class="md:hidden px-2.5 py-1.5 rounded-lg border border-slate-300 text-sm">
                    Menu
                </button>
                <h2 class="text-lg font-semibold text-slate-900">@yield('title', 'Dashboard')</h2>
            </div>
            <div class="text-sm text-slate-600">
                {{ auth()->user()->name ?? 'Pengelola' }}
            </div>
        </header>

        <main class="flex-1 p-6 space-y-6">
            @if (session('success'))
                <div class="rounded-xl bg-emerald-50 border border-emerald-200 px-4 py-3 text-sm text-emerald-800">
                    {{ session('success') }}
                </div>
            @endif
            @if ($errors->any())
                <div class="rounded-xl bg-red-50 border border-red-200 px-4 py-3 text-sm text-red-700">
                    {{ $errors->first() }}
                </div>
            @endif

            @yield('content')
        </main>
    </div>
</div>
@stack('scripts')
</body>
</html>
