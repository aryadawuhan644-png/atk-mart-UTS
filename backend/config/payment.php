<?php

return [
    'max_attempts' => (int) env('PAYMENT_MAX_ATTEMPTS', 3),
    'admin_whatsapp' => env('ADMIN_WHATSAPP_NUMBER', ''),

    /*
    |--------------------------------------------------------------------------
    | Rekening Transfer Manual (Konfigurasi Pengelola)
    |--------------------------------------------------------------------------
    | Diisi melalui .env agar tidak ada nomor rekening hardcoded di kode.
    */
    'bank_accounts' => array_values(array_filter([
        env('PAYMENT_BANK_NAME') && env('PAYMENT_BANK_ACCOUNT') ? [
            'bank' => env('PAYMENT_BANK_NAME'),
            'nomor_rekening' => env('PAYMENT_BANK_ACCOUNT'),
            'atas_nama' => env('PAYMENT_BANK_HOLDER', ''),
        ] : null,
    ])),

    /*
    |--------------------------------------------------------------------------
    | Konfigurasi QRIS Payment Gateway (Midtrans / Adapter Resmi)
    |--------------------------------------------------------------------------
    */
    'qris' => [
        'provider' => env('PAYMENT_QRIS_PROVIDER', 'midtrans'),
        'is_production' => filter_var(env('PAYMENT_QRIS_IS_PRODUCTION', false), FILTER_VALIDATE_BOOLEAN),
        'base_url' => env('PAYMENT_QRIS_BASE_URL', 'https://api.sandbox.midtrans.com/v2'),
        'server_key' => env('PAYMENT_QRIS_SERVER_KEY', ''),
        'client_key' => env('PAYMENT_QRIS_CLIENT_KEY', ''),
        'signature_secret_key' => env('PAYMENT_QRIS_SIGNATURE_SECRET_KEY', env('PAYMENT_QRIS_WEBHOOK_SECRET', '')),
        'webhook_secret' => env('PAYMENT_QRIS_WEBHOOK_SECRET', ''),
        'expiry_minutes' => (int) env('PAYMENT_QRIS_EXPIRY_MINUTES', 60),
    ],
];
