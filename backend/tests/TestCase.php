<?php

namespace Tests;

use Illuminate\Foundation\Testing\TestCase as BaseTestCase;

abstract class TestCase extends BaseTestCase
{
    protected function setUp(): void
    {
        parent::setUp();

        $currentDb = config('database.connections.' . config('database.default') . '.database');
        if ($currentDb === 'atk_mart') {
            $this->fail('Pengujian dibatalkan: koneksi database terdeteksi menggunakan database utama atk_mart.');
        }

        if (\Illuminate\Support\Facades\Schema::hasTable('wilayah_antar') && \App\Models\WilayahAntar::count() === 0) {
            $this->seed();
        }
        if (\Illuminate\Support\Facades\Schema::hasTable('indonesia_cities') && \Illuminate\Support\Facades\DB::table('indonesia_cities')->count() === 0) {
            \Illuminate\Support\Facades\Artisan::call('laravolt:indonesia:seed');
        }
    }
}
