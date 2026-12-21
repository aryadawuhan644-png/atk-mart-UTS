<?php

namespace App\Services\Fcm;

final class FcmSendResult
{
    public function __construct(
        public readonly bool $success,
        public readonly ?string $messageName = null,
        public readonly ?int $httpStatus = null,
        public readonly ?string $errorCode = null,
        public readonly ?string $errorMessage = null,
        public readonly bool $isUnregistered = false,
        public readonly bool $isRetryable = false,
    ) {
    }
}
