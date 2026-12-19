<?php

namespace Tests\Feature;

use Illuminate\Foundation\Testing\DatabaseTransactions;
use Illuminate\Support\Facades\DB;
use Tests\TestCase;

class EnsureWilayahSeededCommandTest extends TestCase
{
    use DatabaseTransactions;

    public function test_wilayah_ensure_seeded_is_idempotent_when_kota_malang_exists(): void
    {
        $beforeCount = DB::table('indonesia_cities')->count();
        $this->assertGreaterThan(0, $beforeCount);

        $this->artisan('wilayah:ensure-seeded')
            ->expectsOutputToContain('Kota Malang ditemukan')
            ->assertExitCode(0);

        $this->assertSame($beforeCount, DB::table('indonesia_cities')->count());
    }

    public function test_wilayah_ensure_seeded_refuses_to_truncate_non_empty_table_when_kota_malang_missing(): void
    {
        DB::table('indonesia_cities')
            ->where('name', 'KOTA MALANG')
            ->update(['name' => 'KOTA MALANG TEMP']);
        $remainingCount = DB::table('indonesia_cities')->count();
        $this->assertGreaterThan(0, $remainingCount);

        $this->artisan('wilayah:ensure-seeded')
            ->expectsOutputToContain('dibatalkan')
            ->assertExitCode(1);

        $this->assertSame($remainingCount, DB::table('indonesia_cities')->count());
    }
}
