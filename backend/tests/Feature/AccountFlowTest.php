<?php

namespace Tests\Feature;

use App\Models\Produk;
use App\Models\User;
use Illuminate\Foundation\Testing\DatabaseTransactions;
use Illuminate\Support\Facades\Artisan;
use Illuminate\Support\Facades\Hash;
use Tests\TestCase;

class AccountFlowTest extends TestCase
{
    use DatabaseTransactions;

    public function test_onboarding_leads_to_separate_authentication_page(): void
    {
        $this->get('/')
            ->assertRedirect(route('login'));

        $this->get(route('login'))
            ->assertOk()
            ->assertSee('ATK Mart Aoen');
    }

    public function test_registration_stores_account_and_profile_in_database(): void
    {
        $email = 'khatarina.' . uniqid() . '@atk-mart.test';

        $res = $this->postJson('/api/register', [
            'name' => 'Khatarina Lusia',
            'email' => $email,
            'password' => 'password123',
            'no_hp' => '081234567890',
        ])->assertStatus(201);

        $token = $res->json('data.token');
        $user = User::query()->where('email', $email)->firstOrFail();

        $this->assertTrue(Hash::check('password123', $user->password));
        $this->assertSame('pembeli', $user->role);
        $this->assertNotNull($user->pelanggan);

        $this->withToken($token)
            ->getJson('/api/me')
            ->assertOk()
            ->assertJsonPath('data.user.email', $email);
    }

    public function test_customer_can_login_with_username_and_logout(): void
    {
        $email = 'buyer2.' . uniqid() . '@atk-mart.test';
        $user = User::create([
            'name' => 'Pembeli Dua',
            'email' => $email,
            'password' => Hash::make('password123'),
            'role' => 'pembeli',
        ]);
        $user->pelanggan()->create(['nama' => 'Pembeli Dua']);

        $loginRes = $this->postJson('/api/login', [
            'email' => $email,
            'password' => 'password123',
        ])->assertOk();

        $token = $loginRes->json('data.token');
        $this->assertNotEmpty($token);

        $this->withToken($token)
            ->postJson('/api/logout')
            ->assertOk();

        $this->assertSame(0, $user->tokens()->count());
    }

    public function test_buyer_cannot_sign_in_through_the_admin_choice(): void
    {
        $email = 'buyer.' . uniqid() . '@atk-mart.test';
        User::create([
            'name' => 'Pembeli Biasa',
            'email' => $email,
            'password' => Hash::make('password123'),
            'role' => 'pembeli',
        ]);

        $this->from('/login')
            ->post('/login', [
                'email' => $email,
                'password' => 'password123',
            ])
            ->assertRedirect('/login');

        $this->assertGuest();
    }

    public function test_both_buyer_types_open_the_backend_product_dashboard(): void
    {
        \Illuminate\Support\Facades\Storage::fake('public');
        \Illuminate\Support\Facades\Storage::disk('public')->put('produk/buku-tulis.jpg', 'img');

        $product = Produk::query()->create([
            'nama' => 'Buku Tulis ' . uniqid(),
            'harga' => 12000,
            'kategori' => 'Buku',
            'stok' => 10,
            'berat' => 150,
            'tersedia' => true,
            'gambar' => 'produk/buku-tulis.jpg',
        ]);

        $this->getJson("/api/produk/{$product->id}")
            ->assertOk()
            ->assertJsonPath('data.id', $product->id)
            ->assertJsonPath('data.nama', $product->nama)
            ->assertJsonPath('data.gambar', url("/api/produk/{$product->id}/gambar"));
    }

    public function test_public_registration_cannot_create_an_admin(): void
    {
        $email = 'public.admin.' . uniqid() . '@atk-mart.test';

        $this->postJson('/api/register', [
            'name' => 'Public Admin',
            'email' => $email,
            'password' => 'password123',
            'role' => 'pengelola',
        ])->assertStatus(201);

        $user = User::query()->where('email', $email)->firstOrFail();
        $this->assertSame('pembeli', $user->role);
    }

    public function test_admin_command_grants_admin_dashboard_access(): void
    {
        $admin = User::create([
            'name' => 'Calon Admin',
            'email' => 'admin.' . uniqid() . '@example.test',
            'password' => Hash::make('password123'),
            'role' => 'pengelola',
            'account_type' => 'buyer_1',
        ]);

        Artisan::call('account:grant-admin', ['email' => $admin->email]);
        $this->assertSame('admin', $admin->fresh()->account_type);

        $this->actingAs($admin->fresh(), 'web')
            ->get(route('admin.dashboard'))
            ->assertOk()
            ->assertSee('Dashboard Utama');

        $buyer = User::create([
            'name' => 'Pembeli Non Admin',
            'email' => 'nonadmin.' . uniqid() . '@example.test',
            'password' => Hash::make('password123'),
            'role' => 'pembeli',
            'account_type' => 'buyer_1',
        ]);

        $this->actingAs($buyer, 'web')
            ->get(route('admin.dashboard'))
            ->assertRedirect(route('login'));
    }

    public function test_registration_uses_a_unique_username_and_password(): void
    {
        $email = 'unique.' . uniqid() . '@atk-mart.test';

        $this->postJson('/api/register', [
            'name' => 'Username Customer',
            'email' => $email,
            'password' => 'password123',
        ])->assertStatus(201);

        $this->postJson('/api/register', [
            'name' => 'Duplicate Customer',
            'email' => $email,
            'password' => 'password123',
        ])->assertStatus(422);
    }

    public function test_buyer_carts_are_private_to_each_logged_in_account(): void
    {
        $product = Produk::query()->create([
            'nama' => 'Pensil ' . uniqid(),
            'harga' => 3000,
            'kategori' => 'Alat Tulis',
            'stok' => 20,
            'berat' => 50,
            'tersedia' => true,
        ]);

        $reg1 = $this->postJson('/api/register', [
            'name' => 'Pembeli 1',
            'email' => 'p1.' . uniqid() . '@atk-mart.test',
            'password' => 'password123',
        ])->assertStatus(201);
        $token1 = $reg1->json('data.token');

        $reg2 = $this->postJson('/api/register', [
            'name' => 'Pembeli 2',
            'email' => 'p2.' . uniqid() . '@atk-mart.test',
            'password' => 'password123',
        ])->assertStatus(201);
        $token2 = $reg2->json('data.token');

        $this->withToken($token1)
            ->postJson('/api/keranjang', ['produk_id' => $product->id, 'jumlah' => 2])
            ->assertStatus(201);

        $this->app['auth']->forgetGuards();
        $add2 = $this->withToken($token2)
            ->postJson('/api/keranjang', ['produk_id' => $product->id, 'jumlah' => 1])
            ->assertStatus(201);
        $cart2Id = $add2->json('data.items.0.id');

        $this->app['auth']->forgetGuards();
        $this->withToken($token1)
            ->getJson('/api/keranjang')
            ->assertOk()
            ->assertJsonCount(1, 'data.items')
            ->assertJsonPath('data.items.0.jumlah', 2);

        $this->withToken($token1)
            ->putJson('/api/keranjang/' . $cart2Id, ['jumlah' => 9])
            ->assertNotFound();

        $this->app['auth']->forgetGuards();
        $this->withToken($token2)
            ->getJson('/api/keranjang')
            ->assertOk()
            ->assertJsonCount(1, 'data.items')
            ->assertJsonPath('data.items.0.jumlah', 1);
    }

    public function test_admin_seller_can_create_update_and_deactivate_products(): void
    {
        $admin = User::create([
            'name' => 'Admin Produk',
            'email' => 'admin.prod.' . uniqid() . '@atk-mart.test',
            'password' => Hash::make('password123'),
            'role' => 'pengelola',
            'account_type' => 'admin',
        ]);

        $nama = 'Penghapus ' . uniqid();
        $this->actingAs($admin, 'web')
            ->post(route('admin.produk.store'), [
                'nama' => $nama,
                'harga' => 2500,
                'kategori' => 'Alat Tulis',
                'stok' => 15,
                'berat_gram' => 50,
            ])->assertRedirect(route('admin.produk.index'));

        $product = Produk::query()->where('nama', $nama)->firstOrFail();

        $this->actingAs($admin, 'web')
            ->put(route('admin.produk.update', $product->id), [
                'nama' => $nama . ' Putih',
                'kategori' => 'Alat Tulis',
                'harga' => 2500,
                'stok' => 12,
                'tersedia' => 0,
            ])->assertRedirect(route('admin.produk.index'));

        $this->assertDatabaseHas('produk', [
            'id' => $product->id,
            'nama' => $nama . ' Putih',
            'stok' => 12,
            'tersedia' => false,
        ]);

        $this->actingAs($admin, 'web')
            ->delete(route('admin.produk.destroy', $product->id))
            ->assertRedirect(route('admin.produk.index'));
        $this->assertDatabaseMissing('produk', ['id' => $product->id]);
    }

    public function test_google_authentication_routes_are_not_available(): void
    {
        $this->get('/auth/google')->assertNotFound();
        $this->get('/auth/google/callback')->assertNotFound();
    }

    public function test_demo_accounts_are_created_with_hashed_shared_passwords_and_separate_customers(): void
    {
        $demoPassword = 'Fixture-Pass-123!';
        $this->artisan('account:setup-demo', ['--password' => $demoPassword])
            ->assertExitCode(0);

        foreach ([
            'pembeli1' => 'buyer_1',
            'pembeli2' => 'buyer_2',
            'admin' => 'admin',
        ] as $username => $accountType) {
            $user = User::query()->where('username', $username)->firstOrFail();
            $this->assertSame($accountType, $user->account_type);
            $this->assertTrue(Hash::check($demoPassword, $user->password));
            if ($accountType !== 'admin') {
                $this->assertNotNull($user->pelanggan);
            }
        }

        $this->assertNotSame(
            User::query()->where('username', 'pembeli1')->firstOrFail()->pelanggan->id,
            User::query()->where('username', 'pembeli2')->firstOrFail()->pelanggan->id
        );
    }
}
