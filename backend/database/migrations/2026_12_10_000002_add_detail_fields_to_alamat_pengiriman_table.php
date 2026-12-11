<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('alamat_pengiriman', function (Blueprint $table) {
            if (!Schema::hasColumn('alamat_pengiriman', 'kode_provinsi')) {
                $table->string('kode_provinsi', 10)->nullable()->after('provinsi');
            }
            if (!Schema::hasColumn('alamat_pengiriman', 'kode_kota')) {
                $table->string('kode_kota', 10)->nullable()->after('kota');
            }
            if (!Schema::hasColumn('alamat_pengiriman', 'alamat_jalan')) {
                $table->string('alamat_jalan', 255)->nullable()->after('alamat_lengkap');
            }
            if (!Schema::hasColumn('alamat_pengiriman', 'nomor_rumah')) {
                $table->string('nomor_rumah', 30)->nullable()->after('alamat_jalan');
            }
            if (!Schema::hasColumn('alamat_pengiriman', 'rt_rw')) {
                $table->string('rt_rw', 20)->nullable()->after('nomor_rumah');
            }
            if (!Schema::hasColumn('alamat_pengiriman', 'patokan')) {
                $table->string('patokan', 255)->nullable()->after('rt_rw');
            }
        });
    }

    public function down(): void
    {
        Schema::table('alamat_pengiriman', function (Blueprint $table) {
            $cols = array_filter([
                Schema::hasColumn('alamat_pengiriman', 'kode_provinsi') ? 'kode_provinsi' : null,
                Schema::hasColumn('alamat_pengiriman', 'kode_kota') ? 'kode_kota' : null,
                Schema::hasColumn('alamat_pengiriman', 'alamat_jalan') ? 'alamat_jalan' : null,
                Schema::hasColumn('alamat_pengiriman', 'nomor_rumah') ? 'nomor_rumah' : null,
                Schema::hasColumn('alamat_pengiriman', 'rt_rw') ? 'rt_rw' : null,
                Schema::hasColumn('alamat_pengiriman', 'patokan') ? 'patokan' : null,
            ]);
            if (!empty($cols)) {
                $table->dropColumn($cols);
            }
        });
    }
};
