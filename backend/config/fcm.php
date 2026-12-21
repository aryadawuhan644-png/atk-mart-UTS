<?php

return [
    'project_id' => env('FIREBASE_PROJECT_ID', 'atk-mart'),

    /*
    |--------------------------------------------------------------------------
    | Path Service Account Firebase
    |--------------------------------------------------------------------------
    | Dapat berupa path relatif terhadap base_path() atau path absolut.
    | File kredensial wajib disimpan di luar folder public dan tidak masuk Git.
    */
    'credentials_path' => env(
        'FIREBASE_CREDENTIALS_PATH',
        'storage/app/private/atk-mart-firebase-adminsdk-fbsvc-9d9078afd0.json'
    ),

    'http_v1_endpoint' => env(
        'FIREBASE_FCM_ENDPOINT',
        'https://fcm.googleapis.com/v1/projects/{project_id}/messages:send'
    ),

    'oauth_token_url' => 'https://oauth2.googleapis.com/token',
    'oauth_scope' => 'https://www.googleapis.com/auth/firebase.messaging',
    'token_cache_ttl_seconds' => (int) env('FIREBASE_TOKEN_CACHE_TTL', 3000),
    'request_timeout_seconds' => (int) env('FIREBASE_REQUEST_TIMEOUT', 10),
    'max_attempts' => (int) env('FCM_MAX_ATTEMPTS', 3),
];
