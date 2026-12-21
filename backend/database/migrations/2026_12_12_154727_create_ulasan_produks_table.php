<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('ulasan_produks', function (Blueprint $table) {
            $table->id();
            $table->foreignId('produk_id')->constrained('produk')->cascadeOnDelete();
            $table->foreignId('pelanggan_id')->constrained('pelanggan')->cascadeOnDelete();
            $table->foreignId('pesanan_id')->constrained('pesanan')->cascadeOnDelete();
            $table->foreignId('pesanan_detail_id')->unique()->constrained('pesanan_detail')->cascadeOnDelete();
            $table->unsignedTinyInteger('rating');
            $table->text('komentar')->nullable();
            $table->string('status_moderasi', 30)->default('disetujui');
            $table->timestamps();

            $table->index(['produk_id', 'status_moderasi', 'rating']);
            $table->index(['pelanggan_id', 'produk_id']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('ulasan_produks');
    }
};
