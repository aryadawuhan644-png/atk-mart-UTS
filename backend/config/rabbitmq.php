<?php

return [
    'host' => env('RABBITMQ_HOST', '127.0.0.1'),
    'port' => (int) env('RABBITMQ_PORT', 5672),
    'user' => env('RABBITMQ_USER', 'atk_mart_app'),
    'password' => env('RABBITMQ_PASSWORD', ''),
    'vhost' => env('RABBITMQ_VHOST', '/atk-mart'),

    'exchange' => env('RABBITMQ_EXCHANGE', 'atk_mart.events'),
    'exchange_type' => env('RABBITMQ_EXCHANGE_TYPE', 'topic'),
    'dlx_exchange' => env('RABBITMQ_DLX_EXCHANGE', 'atk_mart.dlx'),

    'connection_timeout' => (float) env('RABBITMQ_CONNECTION_TIMEOUT', 5.0),
    'read_write_timeout' => (float) env('RABBITMQ_READ_WRITE_TIMEOUT', 65.0),
    'heartbeat' => (int) env('RABBITMQ_HEARTBEAT', 30),
    'keepalive' => (bool) env('RABBITMQ_KEEPALIVE', true),
    'publish_confirm_timeout' => (float) env('RABBITMQ_PUBLISH_CONFIRM_TIMEOUT', 5.0),

    'max_retries' => (int) env('RABBITMQ_MAX_RETRIES', 3),
    'retry_ttl_ms' => (int) env('RABBITMQ_RETRY_TTL_MS', 10000),
    'prefetch_count' => (int) env('RABBITMQ_PREFETCH_COUNT', 1),

    'outbox_max_attempts' => (int) env('RABBITMQ_OUTBOX_MAX_ATTEMPTS', 20),
    'outbox_stale_seconds' => (int) env('RABBITMQ_OUTBOX_STALE_SECONDS', 120),
    'outbox_retention_days' => (int) env('RABBITMQ_OUTBOX_RETENTION_DAYS', 14),
    'processed_events_retention_days' => (int) env('RABBITMQ_PROCESSED_EVENTS_RETENTION_DAYS', 60),

    'queues' => [
        'notifications' => [
            'name' => 'atk_mart.notifications',
            'retry_queue' => 'atk_mart.notifications.retry',
            'dlq' => 'atk_mart.notifications.dlq',
            'binding_key' => 'atk_mart.#',
        ],
        'audit' => [
            'name' => 'atk_mart.audit',
            'retry_queue' => 'atk_mart.audit.retry',
            'dlq' => 'atk_mart.audit.dlq',
            'binding_key' => 'atk_mart.#',
        ],
    ],
];
