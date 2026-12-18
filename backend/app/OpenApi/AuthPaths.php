<?php

namespace App\OpenApi;

use OpenApi\Attributes as OA;

class AuthPaths
{
    #[OA\Post(
        path: '/api/register',
        summary: 'Registrasi akun pembeli baru',
        description: 'Mendaftarkan user baru dengan role pembeli secara atomik beserta profil pelanggan, lalu mengembalikan JWT Bearer Token.',
        tags: ['Authentication'],
        requestBody: new OA\RequestBody(
            required: true,
            content: new OA\JsonContent(
                required: ['name', 'email', 'password'],
                properties: [
                    new OA\Property(property: 'name', type: 'string', maxLength: 255, example: 'Budi Santoso'),
                    new OA\Property(property: 'email', type: 'string', format: 'email', maxLength: 255, example: 'budi@example.com'),
                    new OA\Property(property: 'password', type: 'string', minLength: 6, example: 'rahasia123'),
                    new OA\Property(property: 'phone', type: 'string', maxLength: 30, nullable: true, example: '081234567890'),
                ]
            )
        ),
        responses: [
            new OA\Response(
                response: 201,
                description: 'Registrasi berhasil',
                content: new OA\JsonContent(
                    properties: [
                        new OA\Property(property: 'status', type: 'string', example: 'sukses'),
                        new OA\Property(property: 'code', type: 'string', example: '201'),
                        new OA\Property(property: 'message', type: 'string', example: 'Registrasi berhasil'),
                        new OA\Property(property: 'data', ref: '#/components/schemas/AuthTokenPayload'),
                    ]
                )
            ),
            new OA\Response(response: 422, description: 'Validasi gagal (email duplikat / input tidak valid)', content: new OA\JsonContent(ref: '#/components/schemas/ValidationErrorEnvelope')),
        ]
    )]
    public function register(): void {}

    #[OA\Post(
        path: '/api/login',
        summary: 'Login dengan email & password',
        description: 'Mengautentikasi pembeli atau pengelola menggunakan email dan password, lalu mengembalikan JWT Bearer Token.',
        tags: ['Authentication'],
        requestBody: new OA\RequestBody(
            required: true,
            content: new OA\JsonContent(
                required: ['email', 'password'],
                properties: [
                    new OA\Property(property: 'email', type: 'string', format: 'email', example: 'budi@example.com'),
                    new OA\Property(property: 'password', type: 'string', example: 'rahasia123'),
                ]
            )
        ),
        responses: [
            new OA\Response(
                response: 200,
                description: 'Login berhasil',
                content: new OA\JsonContent(
                    properties: [
                        new OA\Property(property: 'status', type: 'string', example: 'sukses'),
                        new OA\Property(property: 'code', type: 'string', example: '200'),
                        new OA\Property(property: 'message', type: 'string', example: 'Login berhasil'),
                        new OA\Property(property: 'data', ref: '#/components/schemas/AuthTokenPayload'),
                    ]
                )
            ),
            new OA\Response(response: 401, description: 'Email atau password salah', content: new OA\JsonContent(ref: '#/components/schemas/ErrorEnvelope')),
            new OA\Response(response: 422, description: 'Validasi gagal', content: new OA\JsonContent(ref: '#/components/schemas/ValidationErrorEnvelope')),
        ]
    )]
    public function login(): void {}

    #[OA\Post(
        path: '/api/auth/google',
        summary: 'Login menggunakan Google ID Token',
        description: 'Memverifikasi Google ID Token di server (audience & email_verified), membuat/menautkan akun pembeli, lalu menerbitkan JWT Bearer Token.',
        tags: ['Authentication'],
        requestBody: new OA\RequestBody(
            required: true,
            content: new OA\JsonContent(
                required: ['id_token'],
                properties: [
                    new OA\Property(property: 'id_token', type: 'string', minLength: 20, example: 'eyJhbGciOiJSUzI1NiIsImtpZCI6Ij...'),
                ]
            )
        ),
        responses: [
            new OA\Response(
                response: 200,
                description: 'Login Google berhasil',
                content: new OA\JsonContent(
                    properties: [
                        new OA\Property(property: 'status', type: 'string', example: 'sukses'),
                        new OA\Property(property: 'code', type: 'string', example: '200'),
                        new OA\Property(property: 'message', type: 'string', example: 'Login Google berhasil'),
                        new OA\Property(property: 'data', ref: '#/components/schemas/AuthTokenPayload'),
                    ]
                )
            ),
            new OA\Response(response: 401, description: 'ID Token Google tidak valid / expired / email belum terverifikasi / audience salah', content: new OA\JsonContent(ref: '#/components/schemas/ErrorEnvelope')),
            new OA\Response(response: 409, description: 'Email sudah terhubung dengan akun Google lain', content: new OA\JsonContent(ref: '#/components/schemas/ErrorEnvelope')),
            new OA\Response(response: 422, description: 'Validasi gagal', content: new OA\JsonContent(ref: '#/components/schemas/ValidationErrorEnvelope')),
            new OA\Response(response: 503, description: 'Google Client ID belum dikonfigurasi atau gagal menghubungi Google', content: new OA\JsonContent(ref: '#/components/schemas/ErrorEnvelope')),
        ]
    )]
    public function googleLogin(): void {}

    #[OA\Post(
        path: '/api/refresh',
        summary: 'Perbarui JWT Bearer Token',
        description: 'Menukarkan JWT yang masih berada dalam refresh_ttl menjadi JWT baru dan otomatis memasukkan token lama ke blacklist.',
        tags: ['Authentication'],
        security: [['bearerAuth' => []]],
        responses: [
            new OA\Response(
                response: 200,
                description: 'Token berhasil diperbarui',
                content: new OA\JsonContent(
                    properties: [
                        new OA\Property(property: 'status', type: 'string', example: 'sukses'),
                        new OA\Property(property: 'code', type: 'string', example: '200'),
                        new OA\Property(property: 'message', type: 'string', example: 'Token berhasil diperbarui'),
                        new OA\Property(
                            property: 'data',
                            type: 'object',
                            properties: [
                                new OA\Property(property: 'token', type: 'string', example: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9...'),
                                new OA\Property(property: 'token_type', type: 'string', example: 'bearer'),
                                new OA\Property(property: 'expires_in', type: 'integer', example: 3600),
                            ]
                        ),
                    ]
                )
            ),
            new OA\Response(response: 401, description: 'Token tidak valid atau tidak dapat diperbarui', content: new OA\JsonContent(ref: '#/components/schemas/ErrorEnvelope')),
        ]
    )]
    public function refresh(): void {}

    #[OA\Post(
        path: '/api/logout',
        summary: 'Logout dan cabut token aktif',
        description: 'Memasukkan JWT ke blacklist (atau mencabut token Sanctum) sehingga token tidak dapat digunakan lagi.',
        tags: ['Authentication'],
        security: [['bearerAuth' => []]],
        responses: [
            new OA\Response(
                response: 200,
                description: 'Logout berhasil',
                content: new OA\JsonContent(
                    properties: [
                        new OA\Property(property: 'status', type: 'string', example: 'sukses'),
                        new OA\Property(property: 'code', type: 'string', example: '200'),
                        new OA\Property(property: 'message', type: 'string', example: 'Logout berhasil'),
                        new OA\Property(property: 'data', nullable: true, example: null),
                    ]
                )
            ),
            new OA\Response(response: 401, description: 'Token tidak valid atau tidak disertakan', content: new OA\JsonContent(ref: '#/components/schemas/ErrorEnvelope')),
        ]
    )]
    public function logout(): void {}

    #[OA\Get(
        path: '/api/me',
        summary: 'Ambil profil pengguna aktif',
        description: 'Mengembalikan profil user dan data pelanggan berdasarkan JWT atau token Sanctum yang aktif.',
        tags: ['Authentication'],
        security: [['bearerAuth' => []]],
        responses: [
            new OA\Response(
                response: 200,
                description: 'Data profil pengguna',
                content: new OA\JsonContent(
                    properties: [
                        new OA\Property(property: 'status', type: 'string', example: 'sukses'),
                        new OA\Property(property: 'code', type: 'string', example: '200'),
                        new OA\Property(property: 'message', type: 'string', example: 'Data profil pengguna'),
                        new OA\Property(
                            property: 'data',
                            type: 'object',
                            properties: [
                                new OA\Property(property: 'user', type: 'object'),
                                new OA\Property(property: 'pelanggan', type: 'object'),
                            ]
                        ),
                    ]
                )
            ),
            new OA\Response(response: 401, description: 'Token tidak valid atau kedaluwarsa', content: new OA\JsonContent(ref: '#/components/schemas/ErrorEnvelope')),
        ]
    )]
    public function me(): void {}
}
