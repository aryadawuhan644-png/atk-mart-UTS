<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('kategoris', function (Blueprint $table) {
            $table->id();
            $table->string('nama', 80)->unique();
            $table->timestamps();
        });

        $existing = DB::table('produk')
            ->whereNotNull('kategori')
            ->where('kategori', '!=', '')
            ->distinct()
            ->pluck('kategori');

        $now = now();
        foreach ($existing as $nama) {
            $trimmed = trim((string) $nama);
            if ($trimmed !== '') {
                DB::table('kategoris')->insertOrIgnore([
                    'nama' => $trimmed,
                    'created_at' => $now,
                    'updated_at' => $now,
                ]);
            }
        }
    }

    public function down(): void
    {
        Schema::dropIfExists('kategoris');
    }
};
