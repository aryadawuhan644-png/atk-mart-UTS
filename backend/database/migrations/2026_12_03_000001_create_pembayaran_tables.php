<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        if (!Schema::hasColumn('pesanan', 'status_pembayaran')) {
            Schema::table('pesanan', function (Blueprint $table) {
                $table->string('status_pembayaran', 40)->default('belum_dibayar')->after('status');
            });
        }

        if (!Schema::hasTable('pembayaran')) {
            Schema::create('pembayaran', function (Blueprint $table) {
                $table->engine = 'InnoDB';
                $table->id();
                $table->foreignId('pesanan_id')->unique()->constrained('pesanan')->cascadeOnDelete();
                $table->foreignId('metode_pembayaran_id')->constrained('metode_pembayaran');
                $table->string('referensi_transaksi', 100)->unique();
                $table->string('kunci_idempoten', 100)->nullable()->unique();
                $table->unsignedBigInteger('nominal');
                $table->string('status', 40)->default('belum_dibayar');
                $table->unsignedTinyInteger('jumlah_percobaan')->default(0);
                $table->boolean('terkunci')->default(false);
                $table->string('bukti_transfer_path')->nullable();
                $table->text('catatan_pembeli')->nullable();
                $table->text('alasan_penolakan')->nullable();
                $table->text('qris_payload')->nullable();
                $table->string('qris_url')->nullable();
                $table->timestamp('qris_expired_at')->nullable();
                $table->unsignedBigInteger('verified_by')->nullable();
                $table->timestamp('verified_at')->nullable();
                $table->timestamp('paid_at')->nullable();
                $table->timestamps();
            });
        }

        if (!Schema::hasTable('riwayat_pembayaran')) {
            Schema::create('riwayat_pembayaran', function (Blueprint $table) {
                $table->engine = 'InnoDB';
                $table->id();
                $table->foreignId('pembayaran_id')->constrained('pembayaran')->cascadeOnDelete();
                $table->foreignId('pesanan_id')->constrained('pesanan')->cascadeOnDelete();
                $table->unsignedTinyInteger('percobaan_ke')->default(0);
                $table->string('aksi', 60);
                $table->string('status_lama', 40)->nullable();
                $table->string('status_baru', 40);
                $table->string('aktor', 40);
                $table->text('catatan')->nullable();
                $table->json('metadata')->nullable();
                $table->timestamps();
            });
        }
    }

    public function down(): void
    {
        Schema::dropIfExists('riwayat_pembayaran');
        Schema::dropIfExists('pembayaran');

        if (Schema::hasColumn('pesanan', 'status_pembayaran')) {
            Schema::table('pesanan', function (Blueprint $table) {
                $table->dropColumn('status_pembayaran');
            });
        }
    }
};
