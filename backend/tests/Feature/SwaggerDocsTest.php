<?php

namespace Tests\Feature;

use Tests\TestCase;

class SwaggerDocsTest extends TestCase
{
    public function test_swagger_ui_is_accessible_and_configured(): void
    {
        $response = $this->get('/api/documentation');

        $response->assertStatus(200)
            ->assertSee('ATK Mart REST API Documentation', false)
            ->assertSee('swagger-ui', false);
    }

    public function test_openapi_json_spec_contains_jwt_security_and_actual_endpoints(): void
    {
        $response = $this->get('/docs');

        $response->assertStatus(200);
        $spec = $response->json();

        $this->assertIsArray($spec);
        $this->assertSame('ATK Mart REST API', $spec['info']['title'] ?? null);

        $bearer = $spec['components']['securitySchemes']['bearerAuth'] ?? null;
        $this->assertIsArray($bearer);
        $this->assertSame('http', $bearer['type'] ?? null);
        $this->assertSame('bearer', $bearer['scheme'] ?? null);
        $this->assertSame('JWT', $bearer['bearerFormat'] ?? null);

        $paths = array_keys($spec['paths'] ?? []);
        foreach ([
            '/api/register',
            '/api/login',
            '/api/auth/google',
            '/api/refresh',
            '/api/logout',
            '/api/me',
            '/api/produk',
            '/api/kategori',
            '/api/produk/{id}',
            '/api/keranjang',
            '/api/keranjang/{id}',
            '/api/checkout',
            '/api/pesanan',
            '/api/pesanan/{id}',
            '/api/pesanan/{id}/status',
            '/api/pembayaran/rekening',
            '/api/pesanan/{pesananId}/pembayaran',
            '/api/pesanan/{pesananId}/pembayaran/upload-bukti',
            '/api/admin/pembayaran',
            '/api/admin/pembayaran/{id}/verifikasi',
        ] as $expectedPath) {
            $this->assertContains($expectedPath, $paths, "Endpoint {$expectedPath} harus terdokumentasi di OpenAPI spec.");
        }
    }
}
