<?php

namespace App\Providers;

use App\Events\OrderCreated;
use App\Events\OrderStatusChanged;
use App\Events\PaymentConfirmed;
use App\Events\RefundStatusChanged;
use App\Listeners\StoreDomainEventInOutbox;
use App\Services\Payment\MidtransQrisAdapter;
use App\Services\Payment\QrisGatewayInterface;
use Illuminate\Support\Facades\Event;
use Illuminate\Support\ServiceProvider;

class AppServiceProvider extends ServiceProvider
{
    /**
     * Register any application services.
     */
    public function register(): void
    {
        $this->app->bind(QrisGatewayInterface::class, MidtransQrisAdapter::class);
    }

    /**
     * Bootstrap any application services.
     */
    public function boot(): void
    {
        Event::listen([
            OrderCreated::class,
            PaymentConfirmed::class,
            OrderStatusChanged::class,
            RefundStatusChanged::class,
        ], StoreDomainEventInOutbox::class);
    }
}
