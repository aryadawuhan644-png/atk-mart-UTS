<?php

use App\Http\Controllers\Api\AlamatController;
use App\Http\Controllers\Api\AuthController;
use App\Http\Controllers\Api\CheckoutController;
use App\Http\Controllers\Api\DeviceTokenController;
use App\Http\Controllers\Api\KeranjangController;
use App\Http\Controllers\Api\KurirController;
use App\Http\Controllers\Api\NotificationController;
use App\Http\Controllers\Api\OngkirController;
use App\Http\Controllers\Api\PembayaranController;
use App\Http\Controllers\Api\PesananController;
use App\Http\Controllers\Api\ProdukController;
use App\Http\Controllers\Api\StoreLocationController;
use App\Http\Controllers\Api\WilayahController;
use Illuminate\Support\Facades\Route;

/*
|--------------------------------------------------------------------------
| API Routes - ATK Mart (14 Endpoint Wajib PRD)
|--------------------------------------------------------------------------
*/

// Endpoint Publik: Autentikasi, Katalog, dan Kurir
Route::post('/register', [AuthController::class, 'register']);
Route::post('/login', [AuthController::class, 'login']);
Route::post('/auth/google', [AuthController::class, 'googleLogin'])
    ->middleware('throttle:20,1');
Route::post('/refresh', [AuthController::class, 'refresh']);
Route::get('/produk', [ProdukController::class, 'index']);
Route::get('/kategori', [ProdukController::class, 'kategori']);
Route::get('/produk/{id}/gambar', [ProdukController::class, 'gambar']);
Route::get('/produk/{id}', [ProdukController::class, 'show']);
Route::get('/produk/{id}/rekomendasi', [ProdukController::class, 'rekomendasi']);
Route::get('/produk/{produkId}/ulasan', [\App\Http\Controllers\Api\UlasanController::class, 'indexByProduk']);
Route::get('/katalog/promosi', [\App\Http\Controllers\Api\KatalogPromosiController::class, 'index']);
Route::get('/kurir', [KurirController::class, 'index']);
Route::get('/wilayah/malang/kecamatan', [WilayahController::class, 'kecamatanMalang']);
Route::get('/wilayah/malang/kelurahan', [WilayahController::class, 'kelurahanMalang']);
Route::get('/wilayah/provinces', [WilayahController::class, 'provinces']);
Route::get('/wilayah/cities', [WilayahController::class, 'cities']);
Route::get('/wilayah/districts', [WilayahController::class, 'districts']);
Route::get('/wilayah/villages', [WilayahController::class, 'villages']);
Route::get('/store-location', [StoreLocationController::class, 'show']);
Route::get('/ongkir/destination', [OngkirController::class, 'searchDestination']);

// Endpoint Autentikasi JWT (utama) & Sanctum (kompatibilitas): Profil, Alamat, & Logout
Route::middleware(['auth:api,sanctum'])->group(function () {
    Route::post('/logout', [AuthController::class, 'logout']);
    Route::get('/me', [AuthController::class, 'me']);

    Route::get('/alamat', [AlamatController::class, 'index']);
    Route::post('/alamat', [AlamatController::class, 'store']);
    Route::put('/alamat/{id}', [AlamatController::class, 'update']);
    Route::delete('/alamat/{id}', [AlamatController::class, 'destroy']);
    Route::patch('/alamat/{id}/default', [AlamatController::class, 'setDefault']);
    Route::get('/alamat/{id}/delivery-range', [AlamatController::class, 'deliveryRange']);
    Route::post('/ongkir/calculate', [OngkirController::class, 'calculate']);

    // Notification Center (Pengguna Login: Pembeli & Pengelola)
    Route::get('/notifications', [NotificationController::class, 'index']);
    Route::get('/notifications/unread-count', [NotificationController::class, 'unreadCount']);
    Route::patch('/notifications/read-all', [NotificationController::class, 'markAllAsRead']);
    Route::get('/notifications/{id}', [NotificationController::class, 'show'])->whereNumber('id');
    Route::patch('/notifications/{id}/read', [NotificationController::class, 'markAsRead'])->whereNumber('id');

    // Device Tokens FCM (Pengguna Login)
    Route::post('/device-tokens', [DeviceTokenController::class, 'store']);
    Route::delete('/device-tokens', [DeviceTokenController::class, 'destroy']);
});

// Endpoint dengan Autentikasi (Sanctum + Fallback Token Statis)
Route::middleware(['auth.statis'])->group(function () {
    Route::get('/wilayah/reverse-geocode', [WilayahController::class, 'reverseGeocode'])
        ->middleware('throttle:30,1');
    // Pengelola: Kelola Produk CRUD
    Route::middleware(['role:pengelola'])->group(function () {
        Route::post('/produk', [ProdukController::class, 'store']);
        Route::put('/produk/{id}', [ProdukController::class, 'update']);
        Route::delete('/produk/{id}', [ProdukController::class, 'destroy']);
        Route::delete('/produk/{id}/gambar', [ProdukController::class, 'hapusGambar']);
    });

    // Pembeli: Keranjang & Checkout
    Route::middleware(['role:pembeli'])->group(function () {
        Route::get('/keranjang', [KeranjangController::class, 'index']);
        Route::post('/keranjang', [KeranjangController::class, 'store']);
        Route::put('/keranjang/{id}', [KeranjangController::class, 'update']);
        Route::delete('/keranjang/{id}', [KeranjangController::class, 'destroy']);
        Route::post('/checkout', [CheckoutController::class, 'store']);
        Route::get('/vouchers', [\App\Http\Controllers\Api\VoucherController::class, 'index']);
        Route::get('/vouchers/history', [\App\Http\Controllers\Api\VoucherController::class, 'history']);
        Route::post('/vouchers/validate', [\App\Http\Controllers\Api\VoucherController::class, 'validateCode']);
        Route::get('/wishlist', [\App\Http\Controllers\Api\WishlistController::class, 'index']);
        Route::post('/wishlist', [\App\Http\Controllers\Api\WishlistController::class, 'store']);
        Route::delete('/wishlist/{produkId}', [\App\Http\Controllers\Api\WishlistController::class, 'destroy']);
        Route::post('/ulasan', [\App\Http\Controllers\Api\UlasanController::class, 'store']);
        Route::put('/ulasan/{ulasanId}', [\App\Http\Controllers\Api\UlasanController::class, 'update']);
        Route::post('/ulasan/{ulasanId}', [\App\Http\Controllers\Api\UlasanController::class, 'update']);
    });

    // Pesanan: Riwayat, Rincian, dan Pembaruan Status (Pembeli & Pengelola)
    Route::get('/pesanan', [PesananController::class, 'index']);
    Route::get('/pesanan/{id}', [PesananController::class, 'show']);
    Route::post('/pesanan/{id}/batal', [PesananController::class, 'cancel']);
    Route::patch('/pesanan/{id}/status', [PesananController::class, 'updateStatus']);

    // Pembayaran (Pembeli & Pengelola)
    Route::get('/pembayaran/rekening', [PembayaranController::class, 'rekening']);
    Route::get('/pesanan/{pesananId}/pembayaran', [PembayaranController::class, 'show']);
    Route::post('/pesanan/{pesananId}/pembayaran/upload-bukti', [PembayaranController::class, 'uploadBukti']);
    Route::post('/pesanan/{pesananId}/pembayaran/konfirmasi', [PembayaranController::class, 'konfirmasi']);
    Route::post('/pesanan/{pesananId}/pembayaran/qris', [PembayaranController::class, 'createQris']);
    Route::post('/pesanan/{pesananId}/pembayaran/va', [PembayaranController::class, 'createVa']);
    Route::post('/pesanan/{pesananId}/pembayaran/sync', [PembayaranController::class, 'syncStatus']);
    Route::post('/pesanan/{pesananId}/refund', [PembayaranController::class, 'ajukanRefund']);
    Route::get('/pembayaran/{id}/bukti', [PembayaranController::class, 'downloadBukti']);

    // Manajemen Pembayaran (Pengelola)
    Route::get('/admin/pembayaran', [PembayaranController::class, 'adminIndex']);
    Route::post('/admin/pembayaran/{id}/verifikasi', [PembayaranController::class, 'verifikasi']);
    Route::post('/admin/pembayaran/{id}/pulihkan', [PembayaranController::class, 'pulihkan']);
    Route::patch('/admin/pembayaran/{id}/cod-status', [PembayaranController::class, 'updateCodStatus']);
});

// Webhook Pembayaran QRIS (Publik, diverifikasi dengan signature)
Route::post('/webhooks/qris', [PembayaranController::class, 'webhookQris']);
