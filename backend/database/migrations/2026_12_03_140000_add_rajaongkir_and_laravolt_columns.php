<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        if (!Schema::hasColumn('produk', 'berat')) {
            Schema::table('produk', function (Blueprint $table) {
                $table->integer('berat')->nullable()->after('stok')->comment('Berat produk dalam gram');
            });
        }

        Schema::table('alamat_pengiriman', function (Blueprint $table) {
            if (!Schema::hasColumn('alamat_pengiriman', 'kelurahan')) {
                $table->string('kelurahan', 100)->nullable()->after('kecamatan');
            }
            if (!Schema::hasColumn('alamat_pengiriman', 'kode_kecamatan')) {
                $table->string('kode_kecamatan', 20)->nullable()->after('kelurahan');
            }
            if (!Schema::hasColumn('alamat_pengiriman', 'kode_kelurahan')) {
                $table->string('kode_kelurahan', 20)->nullable()->after('kode_kecamatan');
            }
            if (!Schema::hasColumn('alamat_pengiriman', 'rajaongkir_destination_id')) {
                $table->unsignedBigInteger('rajaongkir_destination_id')->nullable()->after('kode_kelurahan');
            }
        });

        Schema::table('pesanan', function (Blueprint $table) {
            if (!Schema::hasColumn('pesanan', 'rajaongkir_courier')) {
                $table->string('rajaongkir_courier', 50)->nullable()->after('ongkos_kirim');
            }
            if (!Schema::hasColumn('pesanan', 'rajaongkir_service')) {
                $table->string('rajaongkir_service', 100)->nullable()->after('rajaongkir_courier');
            }
            if (!Schema::hasColumn('pesanan', 'estimasi_pengiriman')) {
                $table->string('estimasi_pengiriman', 50)->nullable()->after('rajaongkir_service');
            }
            if (!Schema::hasColumn('pesanan', 'berat_total')) {
                $table->integer('berat_total')->nullable()->after('estimasi_pengiriman');
            }
            if (!Schema::hasColumn('pesanan', 'latitude')) {
                $table->decimal('latitude', 10, 7)->nullable()->after('berat_total');
            }
            if (!Schema::hasColumn('pesanan', 'longitude')) {
                $table->decimal('longitude', 10, 7)->nullable()->after('latitude');
            }
        });
    }

    public function down(): void
    {
        // Additive migration — no destructive drop in down
    }
};
