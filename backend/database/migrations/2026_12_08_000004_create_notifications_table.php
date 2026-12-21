<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('notifications', function (Blueprint $table) {
            $table->id();
            $table->foreignId('user_id')->constrained('users')->cascadeOnDelete();
            $table->string('event_id', 64);
            $table->string('type', 100);
            $table->string('title', 180);
            $table->text('message');
            $table->json('data')->nullable();
            $table->timestamp('read_at')->nullable();
            $table->timestamps();

            $table->unique(['user_id', 'event_id'], 'uniq_notifications_user_event');
            $table->index(['user_id', 'read_at', 'created_at'], 'idx_notifications_user_read_created');
            $table->index(['user_id', 'created_at', 'id'], 'idx_notifications_user_created_id');
            $table->index('event_id', 'idx_notifications_event_id');
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('notifications');
    }
};
