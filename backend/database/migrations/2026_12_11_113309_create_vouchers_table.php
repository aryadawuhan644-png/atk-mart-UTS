<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('vouchers', function (Blueprint $table) {
            $table->id();
            $table->string('kode', 50)->unique();
            $table->string('nama', 150);
            $table->text('deskripsi')->nullable();
            $table->enum('jenis_diskon', ['nominal', 'persentase']);
            $table->unsignedBigInteger('nilai_diskon');
            $table->unsignedBigInteger('maksimal_potongan')->nullable();
            $table->unsignedBigInteger('minimum_pembelian')->default(0);
            $table->unsignedInteger('kuota_total')->nullable();
            $table->unsignedInteger('kuota_terpakai')->default(0);
            $table->unsignedInteger('batas_per_pembeli')->default(1);
            $table->dateTime('tanggal_mulai')->nullable();
            $table->dateTime('tanggal_berakhir')->nullable();
            $table->boolean('aktif')->default(true);
            $table->timestamps();

            $table->index(['aktif', 'tanggal_mulai', 'tanggal_berakhir']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('vouchers');
    }
};
