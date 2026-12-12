<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('pesanan', function (Blueprint $table) {
            $table->foreignId('voucher_id')->nullable()->after('metode_pembayaran_id')->constrained('vouchers')->nullOnDelete();
            $table->string('kode_voucher', 50)->nullable()->after('voucher_id');
            $table->unsignedBigInteger('diskon_voucher')->default(0)->after('subtotal');
        });
    }

    public function down(): void
    {
        Schema::table('pesanan', function (Blueprint $table) {
            $table->dropForeign(['voucher_id']);
            $table->dropColumn(['voucher_id', 'kode_voucher', 'diskon_voucher']);
        });
    }
};
