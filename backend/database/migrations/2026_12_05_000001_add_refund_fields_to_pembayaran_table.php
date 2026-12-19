<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('pembayaran', function (Blueprint $table) {
            if (!Schema::hasColumn('pembayaran', 'status_refund')) {
                $table->string('status_refund', 40)->nullable()->after('terkunci');
            }
            if (!Schema::hasColumn('pembayaran', 'catatan_refund')) {
                $table->text('catatan_refund')->nullable()->after('status_refund');
            }
        });
    }

    public function down(): void
    {
        Schema::table('pembayaran', function (Blueprint $table) {
            foreach (['status_refund', 'catatan_refund'] as $col) {
                if (Schema::hasColumn('pembayaran', $col)) {
                    $table->dropColumn($col);
                }
            }
        });
    }
};
