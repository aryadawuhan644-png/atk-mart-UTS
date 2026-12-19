<?php

use App\Services\StoreLocationService;
use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('store_settings', function (Blueprint $table) {
            if (!Schema::hasColumn('store_settings', 'max_delivery_distance_km')) {
                $table->decimal('max_delivery_distance_km', 8, 2)
                    ->nullable()
                    ->after('longitude');
            }
        });

        // Isi batas jarak demo awal dari nilai tengah 2 kelurahan terjauh Kota Malang
        // untuk konfigurasi toko yang sudah ada (jika belum terisi).
        $stores = DB::table('store_settings')
            ->whereNull('max_delivery_distance_km')
            ->get(['id', 'latitude', 'longitude']);

        if ($stores->isNotEmpty() && Schema::hasTable('indonesia_villages')) {
            $svc = app(StoreLocationService::class);
            foreach ($stores as $store) {
                $farthest = $svc->getFarthestMalangVillages(
                    (float) $store->latitude,
                    (float) $store->longitude,
                    2
                );
                if (count($farthest) >= 2) {
                    $midpoint = round(
                        ($farthest[0]['distance_km'] + $farthest[1]['distance_km']) / 2,
                        2
                    );
                    DB::table('store_settings')
                        ->where('id', $store->id)
                        ->update(['max_delivery_distance_km' => $midpoint]);
                }
            }
        }
    }

    public function down(): void
    {
        Schema::table('store_settings', function (Blueprint $table) {
            if (Schema::hasColumn('store_settings', 'max_delivery_distance_km')) {
                $table->dropColumn('max_delivery_distance_km');
            }
        });
    }
};
