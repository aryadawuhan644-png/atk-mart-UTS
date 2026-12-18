<?php

use App\Http\Controllers\Web\AdminAuthController;
use App\Http\Controllers\Web\AdminDashboardController;
use App\Http\Controllers\Web\AdminOrderController;
use App\Http\Controllers\Web\AdminProdukController;
use App\Http\Controllers\Web\AdminStoreSettingController;
use Illuminate\Support\Facades\Route;

Route::get('/', function () {
    $user = \Illuminate\Support\Facades\Auth::guard('web')->user();
    if ($user && ($user->role ?? '') === 'pengelola') {
        return redirect()->route('admin.dashboard');
    }
    return redirect()->route('login');
});

Route::get('/login', [AdminAuthController::class, 'showLogin'])->name('login');
Route::post('/login', [AdminAuthController::class, 'login'])->name('login.attempt');

Route::post('/logout', [AdminAuthController::class, 'logout'])
    ->middleware('auth')
    ->name('logout');

Route::middleware(['auth', 'pengelola.web'])
    ->prefix('admin')
    ->name('admin.')
    ->group(function () {
        Route::get('/dashboard', [AdminDashboardController::class, 'index'])->name('dashboard');

        // Produk & Kategori
        Route::get('/produk', [AdminProdukController::class, 'index'])->name('produk.index');
        Route::post('/produk', [AdminProdukController::class, 'store'])->name('produk.store');
        Route::put('/produk/{id}', [AdminProdukController::class, 'update'])->name('produk.update');
        Route::delete('/produk/{id}', [AdminProdukController::class, 'destroy'])->name('produk.destroy');
        Route::get('/kategori', [\App\Http\Controllers\Web\AdminKategoriController::class, 'index'])->name('kategori.index');
        Route::post('/kategori', [\App\Http\Controllers\Web\AdminKategoriController::class, 'store'])->name('kategori.store');
        Route::put('/kategori/{kategori}', [\App\Http\Controllers\Web\AdminKategoriController::class, 'update'])->name('kategori.update');
        Route::delete('/kategori/{kategori}', [\App\Http\Controllers\Web\AdminKategoriController::class, 'destroy'])->name('kategori.destroy');

        // Persediaan / Stok
        Route::get('/stok', [AdminProdukController::class, 'stok'])->name('stok.index');
        Route::post('/stok/{id}/adjust', [AdminProdukController::class, 'adjustStok'])->name('stok.adjust');

        // Pesanan
        Route::get('/pesanan', [AdminOrderController::class, 'pesanan'])->name('pesanan.index');
        Route::get('/pesanan/{id}', [AdminOrderController::class, 'detailPesanan'])->name('pesanan.show');
        Route::patch('/pesanan/{id}/status', [AdminOrderController::class, 'updateStatusPesanan'])->name('pesanan.status');

        // Pembayaran (COD konfirmasi & pemulihan; QRIS/VA otomatis via webhook Midtrans)
        Route::get('/pembayaran', [AdminOrderController::class, 'pembayaran'])->name('pembayaran.index');
        Route::patch('/pembayaran/{id}/cod', [AdminOrderController::class, 'konfirmasiCod'])->name('pembayaran.cod');
        Route::post('/pembayaran/{id}/pulihkan', [AdminOrderController::class, 'pulihkanPembayaran'])->name('pembayaran.pulihkan');

        // Pengiriman
        Route::get('/pengiriman', [AdminOrderController::class, 'pengiriman'])->name('pengiriman.index');

        // Pengembalian Dana (Refund Manual)
        Route::get('/refund', [AdminOrderController::class, 'refunds'])->name('refund.index');
        Route::post('/refund/{id}/proses', [AdminOrderController::class, 'prosesRefund'])->name('refund.proses');
        Route::post('/refund/{id}/tolak', [AdminOrderController::class, 'tolakRefund'])->name('refund.tolak');
        Route::post('/refund/{id}/selesai', [AdminOrderController::class, 'selesaikanRefund'])->name('refund.selesai');

        // Laporan & Ekspor CSV
        Route::get('/laporan', [AdminDashboardController::class, 'laporan'])->name('laporan');
        Route::get('/laporan/export', [AdminDashboardController::class, 'exportLaporanCsv'])->name('laporan.export');

        // Pengaturan Lokasi Toko
        Route::get('/pengaturan-toko', [AdminStoreSettingController::class, 'index'])->name('pengaturan-toko.index');
        Route::put('/pengaturan-toko', [AdminStoreSettingController::class, 'update'])->name('pengaturan-toko.update');
        Route::get('/pengaturan-toko/wilayah/provinces', [AdminStoreSettingController::class, 'provinces'])->name('pengaturan-toko.wilayah.provinces');
        Route::get('/pengaturan-toko/wilayah/cities', [AdminStoreSettingController::class, 'cities'])->name('pengaturan-toko.wilayah.cities');
        Route::get('/pengaturan-toko/wilayah/districts', [AdminStoreSettingController::class, 'districts'])->name('pengaturan-toko.wilayah.districts');
        Route::get('/pengaturan-toko/wilayah/villages', [AdminStoreSettingController::class, 'villages'])->name('pengaturan-toko.wilayah.villages');
        Route::get('/pengaturan-toko/reverse-geocode', [AdminStoreSettingController::class, 'reverseGeocode'])->name('pengaturan-toko.reverse-geocode');

        // Profil Pengelola
        Route::get('/profil', [AdminDashboardController::class, 'profil'])->name('profil');
        Route::put('/profil', [AdminDashboardController::class, 'updateProfil'])->name('profil.update');

        // Manajemen Voucher
        Route::get('/vouchers', [\App\Http\Controllers\Web\AdminVoucherController::class, 'index'])->name('vouchers.index');
        Route::get('/vouchers/create', [\App\Http\Controllers\Web\AdminVoucherController::class, 'create'])->name('vouchers.create');
        Route::post('/vouchers', [\App\Http\Controllers\Web\AdminVoucherController::class, 'store'])->name('vouchers.store');
        Route::get('/vouchers/{voucher}', [\App\Http\Controllers\Web\AdminVoucherController::class, 'show'])->name('vouchers.show');
        Route::get('/vouchers/{voucher}/edit', [\App\Http\Controllers\Web\AdminVoucherController::class, 'edit'])->name('vouchers.edit');
        Route::put('/vouchers/{voucher}', [\App\Http\Controllers\Web\AdminVoucherController::class, 'update'])->name('vouchers.update');
        Route::patch('/vouchers/{voucher}/toggle', [\App\Http\Controllers\Web\AdminVoucherController::class, 'toggle'])->name('vouchers.toggle');

        // Moderasi Ulasan Produk
        Route::get('/ulasan', [\App\Http\Controllers\Web\AdminUlasanController::class, 'index'])->name('ulasan.index');
        Route::patch('/ulasan/{ulasan}/moderate', [\App\Http\Controllers\Web\AdminUlasanController::class, 'moderate'])->name('ulasan.moderate');

        // Banner Promosi
        Route::get('/banners', [\App\Http\Controllers\Web\AdminBannerController::class, 'index'])->name('banners.index');
        Route::get('/banners/create', [\App\Http\Controllers\Web\AdminBannerController::class, 'create'])->name('banners.create');
        Route::post('/banners', [\App\Http\Controllers\Web\AdminBannerController::class, 'store'])->name('banners.store');
        Route::get('/banners/{banner}/edit', [\App\Http\Controllers\Web\AdminBannerController::class, 'edit'])->name('banners.edit');
        Route::put('/banners/{banner}', [\App\Http\Controllers\Web\AdminBannerController::class, 'update'])->name('banners.update');
        Route::patch('/banners/{banner}/toggle', [\App\Http\Controllers\Web\AdminBannerController::class, 'toggle'])->name('banners.toggle');
        Route::delete('/banners/{banner}', [\App\Http\Controllers\Web\AdminBannerController::class, 'destroy'])->name('banners.destroy');
    });
