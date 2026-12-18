<?php

namespace App\Http\Middleware;

use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

class PastikanJson
{
    /**
     * Pastikan header Accept dan Content-Type selalu application/json untuk API JSON.
     */
    public function handle(Request $request, Closure $next): Response
    {
        // Pastikan singleton JWT selalu mem-parsing header Authorization request saat ini
        if ($request->bearerToken() !== null) {
            \PHPOpenSourceSaver\JWTAuth\Facades\JWTAuth::setRequest($request)->unsetToken();
            auth('api')->setRequest($request);
            auth('api')->unsetToken();
            auth('api')->forgetUser();
        }

        if (!$request->is('api/produk/*/gambar')) {
            $request->headers->set('Accept', 'application/json');
        }

        $response = $next($request);

        // Jangan timpa Content-Type jika respons merupakan berkas biner/gambar
        $contentType = $response->headers->get('Content-Type', '');
        if (
            !$response instanceof \Symfony\Component\HttpFoundation\BinaryFileResponse &&
            !$response instanceof \Symfony\Component\HttpFoundation\StreamedResponse &&
            !str_starts_with($contentType, 'image/')
        ) {
            $response->headers->set('Content-Type', 'application/json');
        }

        return $response;
    }
}
