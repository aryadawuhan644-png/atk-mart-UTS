<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('notification_push_deliveries', function (Blueprint $table) {
            $table->id();
            $table->foreignId('notification_id')->constrained('notifications')->cascadeOnDelete();
            $table->foreignId('device_token_id')->constrained('user_device_tokens')->cascadeOnDelete();
            $table->string('status', 20)->default('pending');
            $table->unsignedInteger('attempts')->default(0);
            $table->timestamp('available_at')->useCurrent();
            $table->timestamp('sent_at')->nullable();
            $table->text('last_error')->nullable();
            $table->timestamps();

            $table->unique(['notification_id', 'device_token_id'], 'uniq_push_delivery_notification_device');
            $table->index(['status', 'available_at', 'id'], 'idx_push_deliveries_status_available');
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('notification_push_deliveries');
    }
};
