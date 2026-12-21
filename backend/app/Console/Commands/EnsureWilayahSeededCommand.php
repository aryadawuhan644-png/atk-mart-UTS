<?php

namespace App\Console\Commands;

use Illuminate\Console\Command;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

class EnsureWilayahSeededCommand extends Command
{
    protected $signature = 'wilayah:ensure-seeded';

    protected $description = 'Pastikan data wilayah Laravolt Indonesia (termasuk Kota Malang) tersedia secara idempotent tanpa menghapus data existing';

    public function handle(): int
    {
        foreach (['indonesia_provinces', 'indonesia_cities', 'indonesia_districts', 'indonesia_villages'] as $table) {
            if (!Schema::hasTable($table)) {
                $this->error("Tabel {$table} belum tersedia. Jalankan php artisan migrate --force terlebih dahulu.");
                return self::FAILURE;
            }
        }

        $hasKotaMalang = DB::table('indonesia_cities')
            ->where('name', 'KOTA MALANG')
            ->exists();

        $districtsCount = DB::table('indonesia_districts')->count();

        if ($hasKotaMalang && $districtsCount > 0) {
            $this->info('Data wilayah Laravolt Indonesia sudah tersedia (Kota Malang ditemukan).');
            return self::SUCCESS;
        }

        $citiesCount = DB::table('indonesia_cities')->count();
        if ($citiesCount > 0 && !$hasKotaMalang) {
            $this->error('Tabel indonesia_cities sudah berisi data namun KOTA MALANG tidak ditemukan. Seeding dibatalkan agar tidak men-truncate data existing.');
            return self::FAILURE;
        }

        $this->info('Tabel wilayah kosong. Menjalankan laravolt:indonesia:seed...');
        $exitCode = $this->call('laravolt:indonesia:seed');
        if ($exitCode !== self::SUCCESS) {
            $this->error('Gagal menjalankan laravolt:indonesia:seed.');
            return self::FAILURE;
        }

        if (!DB::table('indonesia_cities')->where('name', 'KOTA MALANG')->exists()) {
            $this->error('Seeding selesai tetapi KOTA MALANG masih belum ditemukan.');
            return self::FAILURE;
        }

        $this->info('Seeding wilayah Laravolt Indonesia selesai dan Kota Malang terverifikasi.');
        return self::SUCCESS;
    }
}
