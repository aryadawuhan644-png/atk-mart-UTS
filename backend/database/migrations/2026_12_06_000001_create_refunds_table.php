<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        if (!Schema::hasTable('refunds')) {
            Schema::create('refunds', function (Blueprint $table) {
                $table->engine = 'InnoDB';
                $table->id();
                $table->foreignId('pembayaran_id')->constrained('pembayaran')->cascadeOnDelete();
                $table->foreignId('pesanan_id')->constrained('pesanan')->cascadeOnDelete();
                $table->foreignId('pelanggan_id')->constrained('pelanggan')->cascadeOnDelete();
                $table->unsignedBigInteger('nominal');
                $table->string('bank_tujuan', 60);
                $table->string('nomor_rekening', 60);
                $table->string('atas_nama', 120);
                $table->text('alasan');
                $table->string('status', 40)->default('menunggu_persetujuan');
                $table->text('alasan_penolakan')->nullable();
                $table->string('referensi_transfer', 120)->nullable();
                $table->string('bukti_transfer_path')->nullable();
                $table->unsignedBigInteger('diproses_oleh')->nullable();
                $table->timestamp('diproses_at')->nullable();
                $table->timestamp('selesai_at')->nullable();
                $table->timestamps();
            });
        }
    }

    public function down(): void
    {
        Schema::dropIfExists('refunds');
    }
};
