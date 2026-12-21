<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('pembayaran', function (Blueprint $table) {
            if (!Schema::hasColumn('pembayaran', 'va_bank')) {
                $table->string('va_bank', 30)->nullable()->after('qris_expired_at');
            }
            if (!Schema::hasColumn('pembayaran', 'va_number')) {
                $table->string('va_number', 64)->nullable()->after('va_bank');
            }
            if (!Schema::hasColumn('pembayaran', 'va_expired_at')) {
                $table->timestamp('va_expired_at')->nullable()->after('va_number');
            }
            if (!Schema::hasColumn('pembayaran', 'midtrans_transaction_id')) {
                $table->string('midtrans_transaction_id', 100)->nullable()->after('referensi_transaksi');
            }
        });
    }

    public function down(): void
    {
        Schema::table('pembayaran', function (Blueprint $table) {
            foreach (['va_bank', 'va_number', 'va_expired_at', 'midtrans_transaction_id'] as $col) {
                if (Schema::hasColumn('pembayaran', $col)) {
                    $table->dropColumn($col);
                }
            }
        });
    }
};
