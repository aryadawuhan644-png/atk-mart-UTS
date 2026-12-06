<?php

namespace App\Providers;

use App\Services\Payment\MidtransQrisAdapter;
use App\Services\Payment\QrisGatewayInterface;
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
        //
    }
}
