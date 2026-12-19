<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('ulasan_fotos', function (Blueprint $table) {
            $table->id();
            $table->foreignId('ulasan_produk_id')->constrained('ulasan_produks')->cascadeOnDelete();
            $table->string('path', 255);
            $table->timestamps();
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('ulasan_fotos');
    }
};
