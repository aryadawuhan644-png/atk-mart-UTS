<?php

namespace App\Services\RabbitMQ;

use PhpAmqpLib\Message\AMQPMessage;
use PhpAmqpLib\Wire\AMQPTable;

class RetryPolicy
{
    public const HEADER_RETRY_COUNT = 'x-retry-count';

    public function __construct(private readonly int $maxRetries = 3)
    {
    }

    public function maxRetries(): int
    {
        return $this->maxRetries;
    }

    public function getRetryCount(AMQPMessage $message): int
    {
        if (!$message->has('application_headers')) {
            return 0;
        }
        $headers = $message->get('application_headers');
        if ($headers instanceof AMQPTable) {
            $native = $headers->getNativeData();
            return max(0, (int) ($native[self::HEADER_RETRY_COUNT] ?? 0));
        }
        if (is_array($headers)) {
            return max(0, (int) ($headers[self::HEADER_RETRY_COUNT] ?? 0));
        }
        return 0;
    }

    public function shouldRetry(int $currentRetryCount): bool
    {
        return $currentRetryCount < $this->maxRetries;
    }
}
