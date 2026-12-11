<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        if (Schema::hasTable('store_settings')) {
            Schema::table('store_settings', function (Blueprint $table) {
                if (!Schema::hasColumn('store_settings', 'rajaongkir_origin_id')) {
                    $table->unsignedBigInteger('rajaongkir_origin_id')
                        ->nullable()
                        ->after('max_delivery_distance_km');
                }
            });
        }

        if (Schema::hasTable('pesanan')) {
            Schema::table('pesanan', function (Blueprint $table) {
                if (!Schema::hasColumn('pesanan', 'origin_alamat')) {
                    $table->text('origin_alamat')->nullable()->after('kota');
                }
                if (!Schema::hasColumn('pesanan', 'origin_kota')) {
                    $table->string('origin_kota', 120)->nullable()->after('origin_alamat');
                }
                if (!Schema::hasColumn('pesanan', 'rajaongkir_origin_id')) {
                    $table->unsignedBigInteger('rajaongkir_origin_id')->nullable()->after('ongkos_kirim');
                }
                if (!Schema::hasColumn('pesanan', 'rajaongkir_destination_id')) {
                    $table->unsignedBigInteger('rajaongkir_destination_id')->nullable()->after('rajaongkir_origin_id');
                }
            });
        }
    }

    public function down(): void
    {
        if (Schema::hasTable('store_settings') && Schema::hasColumn('store_settings', 'rajaongkir_origin_id')) {
            Schema::table('store_settings', function (Blueprint $table) {
                $table->dropColumn('rajaongkir_origin_id');
            });
        }

        if (Schema::hasTable('pesanan')) {
            Schema::table('pesanan', function (Blueprint $table) {
                $cols = array_filter([
                    Schema::hasColumn('pesanan', 'origin_alamat') ? 'origin_alamat' : null,
                    Schema::hasColumn('pesanan', 'origin_kota') ? 'origin_kota' : null,
                    Schema::hasColumn('pesanan', 'rajaongkir_origin_id') ? 'rajaongkir_origin_id' : null,
                    Schema::hasColumn('pesanan', 'rajaongkir_destination_id') ? 'rajaongkir_destination_id' : null,
                ]);
                if (!empty($cols)) {
                    $table->dropColumn($cols);
                }
            });
        }
    }
};
