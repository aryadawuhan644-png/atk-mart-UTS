<?php

namespace Tests\Feature;

use App\Http\Controllers\Api\ProdukController;
use App\Models\Produk;
use App\Models\User;
use App\Services\ProductImageService;
use Illuminate\Foundation\Testing\DatabaseTransactions;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Storage;
use Tests\TestCase;

class ProdukGambarTest extends TestCase
{
    use DatabaseTransactions;

    private ?string $originalImageCache = null;

    protected function setUp(): void
    {
        parent::setUp();
        $cachePath = storage_path('framework/product_images.json');
        if (file_exists($cachePath)) {
            $this->originalImageCache = file_get_contents($cachePath) ?: null;
        }
    }

    protected function tearDown(): void
    {
        $cachePath = storage_path('framework/product_images.json');
        if ($this->originalImageCache !== null) {
            @file_put_contents($cachePath, $this->originalImageCache);
        }
        parent::tearDown();
    }

    private function createPengelola(): User
    {
        return User::create([
            'name' => 'Pengelola Uji Gambar',
            'email' => 'pengelola.gambar.' . uniqid() . '@atk-mart.test',
            'password' => Hash::make('Password123!'),
            'role' => 'pengelola',
        ]);
    }

    public function test_format_produk_includes_api_gambar_url(): void
    {
        Storage::fake('public');
        $file = UploadedFile::fake()->image('buku_tulis.jpg', 200, 200);
        $path = $file->store('produk', 'public');

        $produk = Produk::create([
            'nama' => 'Buku Uji Gambar',
            'harga' => 10000,
            'kategori' => 'Buku',
            'stok' => 15,
            'tersedia' => true,
            'pre_order' => false,
            'gambar' => $path,
        ]);

        $response = $this->getJson('/api/produk/' . $produk->id);

        $response->assertStatus(200)
            ->assertJson([
                'status' => 'sukses',
                'data' => [
                    'id' => $produk->id,
                    'gambar' => url('/api/produk/' . $produk->id . '/gambar'),
                ],
            ]);
    }

    public function test_get_gambar_returns_image_with_proper_headers_and_cors(): void
    {
        Storage::fake('public');
        $file = UploadedFile::fake()->image('gambar_produk.png', 100, 100);
        $path = $file->store('produk', 'public');

        $produk = Produk::create([
            'nama' => 'Penggaris Gambar Uji',
            'harga' => 5000,
            'kategori' => 'Alat Tulis',
            'stok' => 20,
            'tersedia' => true,
            'pre_order' => false,
            'gambar' => $path,
        ]);

        $origin = 'http://localhost:54321';
        $response = $this->withHeaders([
            'Origin' => $origin,
        ])->get('/api/produk/' . $produk->id . '/gambar');

        $response->assertStatus(200);
        $this->assertStringContainsString('image/png', (string) $response->headers->get('Content-Type'));
        $this->assertEquals($origin, $response->headers->get('Access-Control-Allow-Origin'));
    }

    public function test_get_gambar_supports_lan_origin_cors(): void
    {
        Storage::fake('public');
        $file = UploadedFile::fake()->image('sampul.jpg', 150, 150);
        $path = $file->store('produk', 'public');

        $produk = Produk::create([
            'nama' => 'Produk LAN Uji',
            'harga' => 8000,
            'kategori' => 'Alat Tulis',
            'stok' => 10,
            'tersedia' => true,
            'pre_order' => false,
            'gambar' => $path,
        ]);

        $origin = 'http://172.16.187.57:3000';
        $response = $this->withHeaders([
            'Origin' => $origin,
        ])->get('/api/produk/' . $produk->id . '/gambar');

        $response->assertStatus(200);
        $this->assertEquals($origin, $response->headers->get('Access-Control-Allow-Origin'));
    }

    public function test_get_gambar_returns_404_when_product_has_no_image(): void
    {
        $produk = Produk::create([
            'nama' => 'Produk Tanpa Gambar Uji',
            'harga' => 5000,
            'kategori' => 'Alat Tulis',
            'stok' => 10,
            'tersedia' => true,
            'pre_order' => false,
            'gambar' => null,
        ]);

        $response = $this->getJson('/api/produk/' . $produk->id . '/gambar');

        $response->assertStatus(404)
            ->assertJson([
                'status' => 'gagal',
                'code' => '404',
            ]);
    }

    public function test_get_gambar_returns_404_when_product_not_found(): void
    {
        $response = $this->getJson('/api/produk/999999/gambar');

        $response->assertStatus(404)
            ->assertJson([
                'status' => 'gagal',
                'code' => '404',
            ]);
    }

    public function test_legacy_storage_prefixed_path_is_served_and_normalized(): void
    {
        Storage::fake('public');
        $file = UploadedFile::fake()->image('legacy.png', 120, 120);
        $stored = $file->store('produk', 'public');

        $produk = Produk::create([
            'nama' => 'Produk Legacy Prefix',
            'harga' => 12000,
            'kategori' => 'Alat Tulis',
            'stok' => 5,
            'tersedia' => true,
            'pre_order' => false,
            'gambar' => '/storage/' . $stored,
        ]);

        $this->getJson('/api/produk/' . $produk->id)
            ->assertStatus(200)
            ->assertJsonPath('data.gambar', url('/api/produk/' . $produk->id . '/gambar'));

        $response = $this->get('/api/produk/' . $produk->id . '/gambar');
        $response->assertStatus(200);
        $this->assertStringContainsString('image/png', (string) $response->headers->get('Content-Type'));

        $this->assertSame($stored, ProductImageService::normalizePath('/storage/' . $stored));
        $this->assertNull(ProductImageService::normalizePath('../secret.txt'));
    }

    public function test_api_store_update_and_delete_gambar_uses_relative_path_and_syncs_cache(): void
    {
        Storage::fake('public');
        $pengelola = $this->createPengelola();
        $token = $pengelola->createToken('test-api-gambar')->plainTextToken;

        // 1. Upload produk baru via API
        $createRes = $this->withToken($token)->post('/api/produk', [
            'nama' => 'Produk API Gambar Baru',
            'harga' => 15000,
            'kategori' => 'Alat Tulis',
            'stok' => 10,
            'gambar' => UploadedFile::fake()->image('api_awal.jpg', 200, 200),
        ]);

        $createRes->assertStatus(201);
        $produkId = $createRes->json('data.id');
        $produk = Produk::findOrFail($produkId);

        $this->assertNotNull($produk->gambar);
        $this->assertStringStartsWith('produk/', $produk->gambar);
        $this->assertStringNotContainsString('/storage/', $produk->gambar);
        Storage::disk('public')->assertExists($produk->gambar);
        $this->get('/api/produk/' . $produkId . '/gambar')->assertStatus(200);

        $oldPath = $produk->gambar;

        // 2. Update gambar produk via API (method spoofing _method=PUT)
        $updateRes = $this->withToken($token)->post('/api/produk/' . $produkId, [
            '_method' => 'PUT',
            'nama' => 'Produk API Gambar Updated',
            'gambar' => UploadedFile::fake()->image('api_baru.png', 200, 200),
        ]);

        $updateRes->assertStatus(200);
        $produk->refresh();
        $this->assertNotEquals($oldPath, $produk->gambar);
        $this->assertStringStartsWith('produk/', $produk->gambar);
        Storage::disk('public')->assertExists($produk->gambar);
        Storage::disk('public')->assertMissing($oldPath);
        $this->get('/api/produk/' . $produkId . '/gambar')->assertStatus(200);

        $cache = json_decode((string) file_get_contents(storage_path('framework/product_images.json')), true);
        $this->assertSame($produk->gambar, $cache[(string) $produkId] ?? null);

        $updatedPath = $produk->gambar;

        // 3. Hapus gambar produk via API
        $delRes = $this->withToken($token)->deleteJson('/api/produk/' . $produkId . '/gambar');
        $delRes->assertStatus(200)
            ->assertJsonPath('data.gambar', null);

        $produk->refresh();
        $this->assertNull($produk->gambar);
        Storage::disk('public')->assertMissing($updatedPath);
        $this->getJson('/api/produk/' . $produkId . '/gambar')->assertStatus(404);
    }

    public function test_web_admin_store_update_destroy_stores_relative_path_renders_preview_and_syncs_cache(): void
    {
        Storage::fake('public');
        $pengelola = $this->createPengelola();
        $this->actingAs($pengelola, 'web');

        // 1. Store via Web Admin
        $this->post(route('admin.produk.store'), [
            'nama' => 'Produk Web Gambar',
            'kategori' => 'Alat Tulis',
            'harga' => 9000,
            'stok' => 12,
            'berat_gram' => 100,
            'gambar' => UploadedFile::fake()->image('web_awal.jpg', 300, 300),
        ])->assertRedirect(route('admin.produk.index'));

        $produk = Produk::where('nama', 'Produk Web Gambar')->firstOrFail();
        $this->assertNotNull($produk->gambar);
        $this->assertStringStartsWith('produk/', $produk->gambar);
        $this->assertStringNotContainsString('/storage/', $produk->gambar);
        Storage::disk('public')->assertExists($produk->gambar);

        // API gambar harus 200
        $this->get('/api/produk/' . $produk->id . '/gambar')->assertStatus(200);

        // Cache product_images.json tersinkron
        $cache = json_decode((string) file_get_contents(storage_path('framework/product_images.json')), true);
        $this->assertSame($produk->gambar, $cache[(string) $produk->id] ?? null);

        // Preview thumbnail muncul di halaman admin
        $expectedPreview = ProductImageService::publicUrl($produk->gambar, true);
        $this->get(route('admin.produk.index'))
            ->assertOk()
            ->assertSee($expectedPreview, false);

        // 2. Update gambar via Web Admin (simulasikan data lama berawalan /storage/)
        $firstPath = $produk->gambar;
        $produk->update(['gambar' => '/storage/' . $firstPath]);

        $this->put(route('admin.produk.update', $produk->id), [
            'nama' => 'Produk Web Gambar Updated',
            'kategori' => 'Alat Tulis',
            'harga' => 9500,
            'stok' => 15,
            'berat_gram' => 100,
            'gambar' => UploadedFile::fake()->image('web_baru.png', 250, 250),
        ])->assertRedirect(route('admin.produk.index'));

        $produk->refresh();
        $this->assertStringStartsWith('produk/', $produk->gambar);
        $this->assertStringNotContainsString('/storage/', $produk->gambar);
        $this->assertNotEquals($firstPath, $produk->gambar);
        Storage::disk('public')->assertExists($produk->gambar);
        Storage::disk('public')->assertMissing($firstPath);
        $this->get('/api/produk/' . $produk->id . '/gambar')->assertStatus(200);

        $secondPath = $produk->gambar;

        // 3. Destroy via Web Admin menghapus file & memperbarui cache
        $this->delete(route('admin.produk.destroy', $produk->id))
            ->assertRedirect(route('admin.produk.index'));

        Storage::disk('public')->assertMissing($secondPath);
        $cacheAfterDelete = json_decode((string) file_get_contents(storage_path('framework/product_images.json')), true);
        $this->assertArrayNotHasKey((string) $produk->id, $cacheAfterDelete);
    }

    public function test_old_image_is_preserved_if_replacement_save_fails(): void
    {
        Storage::fake('public');
        $pengelola = $this->createPengelola();
        $this->actingAs($pengelola, 'web');

        $oldPath = UploadedFile::fake()->image('old_safe.jpg', 150, 150)->store('produk', 'public');
        $produk = Produk::create([
            'nama' => 'Produk Aman Gagal Ganti',
            'harga' => 7000,
            'kategori' => 'Alat Tulis',
            'stok' => 8,
            'berat' => 100,
            'tersedia' => true,
            'pre_order' => false,
            'gambar' => '/storage/' . $oldPath,
        ]);

        $mock = \Mockery::mock(ProductImageService::class);
        $mock->shouldReceive('processAndStore')
            ->once()
            ->andThrow(new \RuntimeException('Simulasi gagal tulis storage'));
        $this->app->instance(ProductImageService::class, $mock);

        $response = $this->put(route('admin.produk.update', $produk->id), [
            'nama' => 'Produk Aman Gagal Ganti',
            'kategori' => 'Alat Tulis',
            'harga' => 7000,
            'stok' => 8,
            'berat_gram' => 100,
            'gambar' => UploadedFile::fake()->image('replacement.jpg', 150, 150),
        ]);

        $response->assertStatus(500);
        Storage::disk('public')->assertExists($oldPath);
        $this->assertSame('/storage/' . $oldPath, $produk->fresh()->gambar);
    }
}
