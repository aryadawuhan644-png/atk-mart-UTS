<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Pesanan yang ongkirnya dihitung RajaOngkir tidak memakai wilayah/kurir manual,
     * sehingga kedua kolom lama dibuat nullable (data lama tidak berubah).
     */
    public function up(): void
    {
        Schema::table('pesanan', function (Blueprint $table) {
            $table->unsignedBigInteger('wilayah_id')->nullable()->change();
            $table->unsignedBigInteger('kurir_id')->nullable()->change();
        });
    }

    public function down(): void
    {
        // Sengaja kosong: mengembalikan NOT NULL akan gagal bila sudah ada pesanan RajaOngkir.
    }
};
