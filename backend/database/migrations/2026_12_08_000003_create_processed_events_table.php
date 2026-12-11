<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('processed_events', function (Blueprint $table) {
            $table->id();
            $table->string('consumer_name', 60);
            $table->string('event_id', 64);
            $table->string('event_name', 100);
            $table->string('routing_key', 120);
            $table->timestamp('processed_at')->useCurrent();
            $table->timestamps();

            $table->unique(['consumer_name', 'event_id'], 'uniq_processed_consumer_event');
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('processed_events');
    }
};
