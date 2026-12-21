<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        if (Schema::hasTable('store_settings')) {
            return;
        }

        Schema::create('store_settings', function (Blueprint $table) {
            $table->engine = 'InnoDB';
            $table->id();
            $table->string('nama_toko', 150);
            $table->string('province_code', 10)->index();
            $table->string('province_name', 120);
            $table->string('city_code', 10)->index();
            $table->string('city_name', 120);
            $table->string('district_code', 12)->index();
            $table->string('district_name', 120);
            $table->string('village_code', 15)->index();
            $table->string('village_name', 120);
            $table->string('kode_pos', 10)->nullable();
            $table->string('alamat_jalan', 255);
            $table->string('nomor_rumah', 30)->nullable();
            $table->string('rt_rw', 20)->nullable();
            $table->string('patokan', 255)->nullable();
            $table->text('alamat_lengkap');
            $table->decimal('latitude', 10, 7);
            $table->decimal('longitude', 10, 7);
            $table->foreignId('updated_by')
                ->nullable()
                ->constrained('users')
                ->nullOnDelete();
            $table->timestamps();
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('store_settings');
    }
};
