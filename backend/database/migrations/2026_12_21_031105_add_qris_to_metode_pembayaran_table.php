<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    public function up(): void
    {
        DB::table('metode_pembayaran')->updateOrInsert(
            ['kode' => 'qris'],
            [
                'nama' => 'QRIS (Midtrans)',
                'created_at' => now(),
                'updated_at' => now(),
            ]
        );
    }

    public function down(): void
    {
        // Tidak menghapus QRIS otomatis agar aman
        // jika sudah digunakan oleh pesanan.
    }
};