<?php

namespace Tests\Feature;

use App\Models\Kurir;
use App\Models\MetodePembayaran;
use App\Models\Pelanggan;
use App\Models\Pembayaran;
use App\Models\Pesanan;
use App\Models\Produk;
use App\Models\User;
use App\Models\WilayahAntar;
use Illuminate\Foundation\Testing\DatabaseTransactions;
use Illuminate\Support\Facades\Hash;
use Tests\TestCase;

class AdminWebDashboardTest extends TestCase
{
    use DatabaseTransactions;

    private User $pengelola;
    private User $pembeli;

    private string $pengelolaEmail;
    private string $pembeliEmail;

    protected function setUp(): void
    {
        parent::setUp();

        $suffix = uniqid();
        $this->pengelolaEmail = "pengelola.{$suffix}@atk-mart.test";
        $this->pembeliEmail = "pembeli.{$suffix}@atk-mart.test";

        $this->pengelola = User::create([
            'name' => 'Pengelola ATK Mart',
            'email' => $this->pengelolaEmail,
            'password' => Hash::make('AtkMart@2026!Admin'),
            'role' => 'pengelola',
        ]);

        $this->pembeli = User::create([
            'name' => 'Pembeli Biasa',
            'email' => $this->pembeliEmail,
            'password' => Hash::make('password123'),
            'role' => 'pembeli',
        ]);
    }

    public function test_pengelola_can_login_and_access_dashboard(): void
    {
        $this->get('/login')->assertOk()->assertSee('ATK Mart Aoen');

        $this->post('/login', [
            'email' => $this->pengelolaEmail,
            'password' => 'wrong-password',
        ])->assertRedirect();
        $this->assertGuest();

        $this->post('/login', [
            'email' => $this->pengelolaEmail,
            'password' => 'AtkMart@2026!Admin',
        ])->assertRedirect(route('admin.dashboard'));

        $this->actingAs($this->pengelola, 'web')
            ->get(route('admin.dashboard'))
            ->assertOk()
            ->assertSee('Dashboard Utama');
    }

    public function test_pembeli_and_guest_cannot_access_admin_dashboard(): void
    {
        $this->get(route('admin.dashboard'))->assertRedirect(route('login'));

        $this->post('/login', [
            'email' => $this->pembeliEmail,
            'password' => 'password123',
        ])->assertRedirect();
        $this->assertGuest();

        $this->actingAs($this->pembeli, 'web')
            ->get(route('admin.dashboard'))
            ->assertRedirect(route('login'));
    }

    public function test_pengelola_can_manage_produk_stok_pesanan_pembayaran_and_laporan(): void
    {
        $this->actingAs($this->pengelola, 'web');

        // Produk CRUD
        $this->post(route('admin.produk.store'), [
            'nama' => 'Pulpen Gel Hitam',
            'kategori' => 'Alat Tulis',
            'harga' => 5000,
            'stok' => 10,
            'berat_gram' => 250,
        ])->assertRedirect(route('admin.produk.index'));

        $produk = Produk::where('nama', 'Pulpen Gel Hitam')->firstOrFail();

        // Stok adjustment & negative guard
        $this->post(route('admin.stok.adjust', $produk->id), [
            'jenis' => 'kurangi',
            'jumlah' => 20,
            'alasan' => 'Test negatif',
        ])->assertSessionHasErrors('stok');

        $this->post(route('admin.stok.adjust', $produk->id), [
            'jenis' => 'tambah',
            'jumlah' => 5,
            'alasan' => 'Restok gudang',
        ])->assertRedirect(route('admin.stok.index'));
        $this->assertEquals(15, $produk->fresh()->stok);

        // Pesanan & Pembayaran (QRIS tidak bisa ditandai lunas manual)
        $pel = Pelanggan::create(['nama' => 'Budi']);
        $wil = WilayahAntar::create(['nama' => 'Klojen', 'kota' => 'Kota Malang', 'aktif' => true]);
        $kur = Kurir::create(['nama' => 'JNE', 'aktif' => true]);
        $qris = MetodePembayaran::firstOrCreate(['kode' => 'qris'], ['nama' => 'QRIS']);

        $orderNum = 'ATK-WEB-' . uniqid();
        $pesanan = Pesanan::create([
            'nomor_pesanan' => $orderNum,
            'pelanggan_id' => $pel->id,
            'nama_penerima' => 'Budi',
            'alamat' => 'Jl. Merdeka',
            'kota' => 'Kota Malang',
            'wilayah_id' => $wil->id,
            'kurir_id' => $kur->id,
            'metode_pembayaran_id' => $qris->id,
            'subtotal' => 15000,
            'ongkos_kirim' => 5000,
            'total' => 20000,
            'status' => 'menunggu_konfirmasi',
            'status_pembayaran' => 'menunggu_pembayaran',
        ]);

        $pay = Pembayaran::create([
            'pesanan_id' => $pesanan->id,
            'metode_pembayaran_id' => $qris->id,
            'referensi_transaksi' => $orderNum . '-QR1',
            'nominal' => 20000,
            'status' => 'menunggu_pembayaran',
        ]);

        $this->patch(route('admin.pembayaran.cod', $pay->id), ['status' => 'dibayar'])
            ->assertSessionHasErrors('pembayaran');

        // Edit & delete produk
        $this->put(route('admin.produk.update', $produk->id), [
            'nama' => 'Pulpen Gel Hitam 0.5',
            'kategori' => 'Alat Tulis',
            'harga' => 6000,
            'stok' => 15,
            'tersedia' => 1,
        ])->assertRedirect(route('admin.produk.index'));
        $this->assertEquals('Pulpen Gel Hitam 0.5', $produk->fresh()->nama);

        $this->get(route('admin.kategori.index'))->assertOk()->assertSee('Alat Tulis');
        $this->delete(route('admin.produk.destroy', $produk->id))->assertRedirect(route('admin.produk.index'));
        $this->assertDatabaseMissing('produk', ['id' => $produk->id]);

        // Pesanan belum dibayar tidak boleh diubah menjadi diproses/selesai
        $this->patch(route('admin.pesanan.status', $pesanan->id), [
            'status' => 'diproses',
        ])->assertSessionHasErrors('status');
        $this->assertEquals('menunggu_konfirmasi', $pesanan->fresh()->status);

        // Setelah dibayar, transisi status pesanan & riwayat berhasil
        $pesanan->update(['status_pembayaran' => 'dibayar']);
        $this->get(route('admin.pesanan.index'))->assertOk()->assertSee($orderNum);
        $this->get(route('admin.pesanan.show', $pesanan->id))->assertOk()->assertSee($orderNum);
        $this->patch(route('admin.pesanan.status', $pesanan->id), [
            'status' => 'diproses',
            'catatan' => 'Sedang dikemas',
        ])->assertRedirect();
        $this->assertEquals('diproses', $pesanan->fresh()->status);
        $this->assertDatabaseHas('riwayat_status_pesanan', ['pesanan_id' => $pesanan->id, 'status_baru' => 'diproses']);

        // COD confirmation
        $cod = MetodePembayaran::firstOrCreate(['kode' => 'cod'], ['nama' => 'COD']);
        $codNum = 'ATK-WEB-COD-' . uniqid();
        $pesananCod = Pesanan::create([
            'nomor_pesanan' => $codNum,
            'pelanggan_id' => $pel->id,
            'nama_penerima' => 'Budi',
            'alamat' => 'Jl. Merdeka',
            'kota' => 'Kota Malang',
            'wilayah_id' => $wil->id,
            'kurir_id' => $kur->id,
            'metode_pembayaran_id' => $cod->id,
            'subtotal' => 10000,
            'ongkos_kirim' => 5000,
            'total' => 15000,
            'status' => 'dikirim',
            'status_pembayaran' => 'menunggu_pembayaran',
        ]);
        $payCod = Pembayaran::create([
            'pesanan_id' => $pesananCod->id,
            'metode_pembayaran_id' => $cod->id,
            'referensi_transaksi' => $codNum . '-1',
            'nominal' => 15000,
            'status' => 'menunggu_pembayaran',
        ]);
        $this->patch(route('admin.pembayaran.cod', $payCod->id), ['status' => 'dibayar'])->assertRedirect();
        $this->assertEquals('dibayar', $payCod->fresh()->status);
        $this->assertEquals('dibayar', $pesananCod->fresh()->status_pembayaran);

        // Pembayaran index, Pengiriman, Laporan, Profil update
        $this->get(route('admin.pembayaran.index'))->assertOk();
        $this->get(route('admin.laporan'))->assertOk();
        $this->get(route('admin.laporan.export'))->assertOk();
        $this->get(route('admin.pengiriman.index'))->assertOk();
        $this->get(route('admin.profil'))->assertOk();
        $this->put(route('admin.profil.update'), [
            'name' => 'Pengelola Baru',
            'email' => $this->pengelolaEmail,
        ])->assertRedirect();
        $this->assertEquals('Pengelola Baru', $this->pengelola->fresh()->name);
    }
}
