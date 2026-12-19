<?php

/*
|--------------------------------------------------------------------------
| Konfigurasi Token Statis ATK Mart
|--------------------------------------------------------------------------
| Token autentikasi statis untuk pembeli dan pengelola sesuai PRD.
| Dibaca dari .env dan didaftarkan ke config cache agar berfungsi
| saat php artisan config:cache aktif.
|
| JANGAN hardcode token di sini. Gunakan nilai dari .env.
|
*/

return [
    'token_pembeli'   => env('TOKEN_STATIS_PEMBELI', ''),
    'token_pembeli_2' => env('TOKEN_STATIS_PEMBELI_2', ''),
    'token_pengelola' => env('TOKEN_STATIS_PENGELOLA', ''),
];
