<?php

namespace App\Http\Requests;

use App\Services\Notifications\NotificationService;
use Illuminate\Foundation\Http\FormRequest;

class ListNotificationRequest extends FormRequest
{
    public function authorize(): bool
    {
        return $this->user() !== null;
    }

    /**
     * @return array<string, list<string>>
     */
    public function rules(): array
    {
        return [
            'page' => ['sometimes', 'integer', 'min:1'],
            'per_page' => ['sometimes', 'integer', 'min:1', 'max:' . NotificationService::MAX_PER_PAGE],
            'unread_only' => ['sometimes', 'boolean'],
        ];
    }

    public function perPage(): int
    {
        return (int) $this->validated('per_page', NotificationService::DEFAULT_PER_PAGE);
    }

    public function unreadOnly(): bool
    {
        return $this->boolean('unread_only', false);
    }
}
