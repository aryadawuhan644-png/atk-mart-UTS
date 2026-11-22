<?php

namespace App\Http\Middleware;

use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

class TokenStatis
{
    private static array $ensuredPelanggan = [];

    /**
     * Autentikasi token statis pembeli dan pengelola sesuai PRD.
     * Identitas ditentukan murni oleh server berdasarkan token yang sah,
     * menolak header manipulatif dari klien seperti X-Pelanggan-Id.
     */
    public function handle(Request $request, Closure $next): Response
    {
        // Berikan izin preflight OPTIONS melewati middleware tanpa perlu token
        if ($request->isMethod('OPTIONS')) {
            return $next($request);
        }

        $authHeader = $request->header('Authorization');

        if (!$authHeader || !preg_match('/Bearer\s+(\S+)/', $authHeader, $matches)) {
            return response()->json([
                'status' => 'gagal',
                'code' => '401',
                'message' => 'Token tidak valid atau tidak disertakan',
                'data' => null,
            ], 401);
        }

        $token = $matches[1];
        // Gunakan config() bukan env() agar berfungsi saat config:cache aktif
        $tokenPembeli = config('atk.token_pembeli', '');
        $tokenPembeli2 = config('atk.token_pembeli_2', '');
        $tokenPengelola = config('atk.token_pengelola', '');

        // Guard: jika config belum dikonfigurasi (nilai kosong), tolak semua request
        // agar tidak ada token kosong yang secara tidak sengaja cocok
        if ($tokenPembeli === '' && $tokenPengelola === '') {
            return response()->json([
                'status' => 'gagal',
                'code' => '500',
                'message' => 'Konfigurasi token server belum diatur. Hubungi administrator.',
                'data' => null,
            ], 500);
        }

        if ($token === $tokenPembeli && $tokenPembeli !== '') {
            $role = 'pembeli';
            $pelangganId = 1;
        } elseif ($token === $tokenPembeli2 && $tokenPembeli2 !== '') {
            $role = 'pembeli';
            $pelangganId = 2;
        } elseif ($token === $tokenPengelola && $tokenPengelola !== '') {
            $role = 'pengelola';
            $pelangganId = 1;
        } else {
            return response()->json([
                'status' => 'gagal',
                'code' => '401',
                'message' => 'Token tidak valid atau tidak disertakan',
                'data' => null,
            ], 401);
        }

        // Pastikan record pelanggan ada di DB agar tidak melanggar foreign key constraint keranjang & pesanan
        if ($role === 'pembeli' && !isset(self::$ensuredPelanggan[$pelangganId])) {
            \App\Models\Pelanggan::firstOrCreate(
                ['id' => $pelangganId],
                ['nama' => $pelangganId === 2 ? 'Pembeli 2 ATK Mart' : 'Pelanggan Demo ATK Mart']
            );
            self::$ensuredPelanggan[$pelangganId] = true;
        }

        // Terapkan identitas ke request attributes (tidak dapat dimanipulasi oleh input query/body klien)
        $request->attributes->set('auth_role', $role);
        $request->attributes->set('pelanggan_id', $pelangganId);

        // Timpa input jika klien mencoba mengirim pelanggan_id atau auth_role
        $request->merge([
            'auth_role' => $role,
            'pelanggan_id' => $pelangganId,
        ]);

        return $next($request);
    }
}
