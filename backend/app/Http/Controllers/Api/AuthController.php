<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Pelanggan;
use App\Models\User;
use App\Services\Auth\GoogleIdTokenVerifier;
use App\Services\Auth\InvalidGoogleTokenException;
use Illuminate\Http\Client\ConnectionException;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Str;
use PHPOpenSourceSaver\JWTAuth\Exceptions\JWTException;
use PHPOpenSourceSaver\JWTAuth\Facades\JWTAuth;
use RuntimeException;

class AuthController extends Controller
{
    public function register(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'name' => ['required', 'string', 'max:255'],
            'email' => ['required', 'string', 'email', 'max:255', 'unique:users,email'],
            'password' => ['required', 'string', 'min:6'],
            'phone' => ['nullable', 'string', 'max:30'],
        ]);

        [$user, $pelanggan] = DB::transaction(function () use ($validated) {
            $user = User::create([
                'name' => $validated['name'],
                'email' => strtolower($validated['email']),
                'password' => $validated['password'],
                'phone' => $validated['phone'] ?? null,
                'role' => 'pembeli',
                'account_type' => 'customer',
            ]);

            $pelanggan = Pelanggan::firstOrCreate(
                ['user_id' => $user->id],
                ['nama' => $user->name]
            );

            return [$user, $pelanggan];
        });

        $token = auth('api')->login($user);
        $expiresIn = (int) auth('api')->factory()->getTTL() * 60;

        return response()->json([
            'status' => 'sukses',
            'code' => '201',
            'message' => 'Registrasi berhasil',
            'data' => [
                'user' => [
                    'id' => $user->id,
                    'name' => $user->name,
                    'email' => $user->email,
                    'phone' => $user->phone,
                    'role' => $user->role,
                ],
                'pelanggan' => [
                    'id' => $pelanggan->id,
                    'nama' => $pelanggan->nama,
                ],
                'token' => $token,
                'token_type' => 'bearer',
                'expires_in' => $expiresIn,
            ],
        ], 201);
    }

    public function login(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'email' => ['required', 'string', 'email'],
            'password' => ['required', 'string'],
        ]);

        $user = User::where('email', strtolower($validated['email']))->first();

        if (!$user || !Hash::check($validated['password'], $user->password)) {
            return response()->json([
                'status' => 'gagal',
                'code' => '401',
                'message' => 'Email atau password salah',
                'data' => null,
            ], 401);
        }

        $pelanggan = $user->pelanggan ?? Pelanggan::firstOrCreate(
            ['user_id' => $user->id],
            ['nama' => $user->name]
        );

        $token = auth('api')->login($user);
        $expiresIn = (int) auth('api')->factory()->getTTL() * 60;

        return response()->json([
            'status' => 'sukses',
            'code' => '200',
            'message' => 'Login berhasil',
            'data' => [
                'user' => [
                    'id' => $user->id,
                    'name' => $user->name,
                    'email' => $user->email,
                    'phone' => $user->phone,
                    'role' => $user->role,
                ],
                'pelanggan' => [
                    'id' => $pelanggan->id,
                    'nama' => $pelanggan->nama,
                ],
                'token' => $token,
                'token_type' => 'bearer',
                'expires_in' => $expiresIn,
            ],
        ], 200);
    }

    public function googleLogin(Request $request, GoogleIdTokenVerifier $verifier): JsonResponse
    {
        $validated = $request->validate([
            'id_token' => ['required', 'string', 'min:20'],
        ]);

        try {
            $verified = $verifier->verify($validated['id_token']);
        } catch (InvalidGoogleTokenException $e) {
            return response()->json([
                'status' => 'gagal',
                'code' => '401',
                'message' => $e->getMessage(),
                'data' => null,
            ], 401);
        } catch (ConnectionException) {
            return response()->json([
                'status' => 'gagal',
                'code' => '503',
                'message' => 'Gagal menghubungi layanan verifikasi Google. Silakan coba lagi.',
                'data' => null,
            ], 503);
        } catch (RuntimeException $e) {
            return response()->json([
                'status' => 'gagal',
                'code' => '503',
                'message' => $e->getMessage(),
                'data' => null,
            ], 503);
        }

        $conflict = false;
        [$user, $pelanggan] = DB::transaction(function () use ($verified, &$conflict) {
            $user = User::where('google_id', $verified['google_id'])->first();

            if (!$user) {
                $user = User::where('email', $verified['email'])->first();
                if ($user) {
                    if ($user->google_id !== null && $user->google_id !== $verified['google_id']) {
                        $conflict = true;
                        return [null, null];
                    }

                    $updates = ['google_id' => $verified['google_id']];
                    if ($user->email_verified_at === null) {
                        $updates['email_verified_at'] = now();
                    }
                    if ($verified['avatar'] !== null && ($user->avatar === null || $user->avatar === '')) {
                        $updates['avatar'] = $verified['avatar'];
                    }
                    $user->forceFill($updates)->save();
                } else {
                    $user = User::create([
                        'name' => $verified['name'],
                        'email' => $verified['email'],
                        'google_id' => $verified['google_id'],
                        'avatar' => $verified['avatar'],
                        'email_verified_at' => now(),
                        'password' => Str::random(40),
                        'role' => 'pembeli',
                        'account_type' => 'customer',
                    ]);
                }
            } else {
                if ($verified['avatar'] !== null && $user->avatar !== $verified['avatar']) {
                    $user->forceFill(['avatar' => $verified['avatar']])->save();
                }
            }

            $pelanggan = $user->pelanggan ?? Pelanggan::firstOrCreate(
                ['user_id' => $user->id],
                ['nama' => $user->name]
            );

            return [$user, $pelanggan];
        });

        if ($conflict || !$user) {
            return response()->json([
                'status' => 'gagal',
                'code' => '409',
                'message' => 'Email ini sudah terhubung dengan akun Google lain.',
                'data' => null,
            ], 409);
        }

        $token = auth('api')->login($user);
        $expiresIn = (int) auth('api')->factory()->getTTL() * 60;

        return response()->json([
            'status' => 'sukses',
            'code' => '200',
            'message' => 'Login Google berhasil',
            'data' => [
                'user' => [
                    'id' => $user->id,
                    'name' => $user->name,
                    'email' => $user->email,
                    'phone' => $user->phone,
                    'role' => $user->role,
                    'avatar' => $user->avatar,
                ],
                'pelanggan' => [
                    'id' => $pelanggan->id,
                    'nama' => $pelanggan->nama,
                ],
                'token' => $token,
                'token_type' => 'bearer',
                'expires_in' => $expiresIn,
            ],
        ], 200);
    }

    public function refresh(): JsonResponse
    {
        try {
            $newToken = JWTAuth::parseToken()->refresh();
            JWTAuth::unsetToken();
            auth('api')->forgetUser();
        } catch (JWTException) {
            return response()->json([
                'status' => 'gagal',
                'code' => '401',
                'message' => 'Token tidak valid atau tidak dapat diperbarui',
                'data' => null,
            ], 401);
        }

        return response()->json([
            'status' => 'sukses',
            'code' => '200',
            'message' => 'Token berhasil diperbarui',
            'data' => [
                'token' => $newToken,
                'token_type' => 'bearer',
                'expires_in' => (int) auth('api')->factory()->getTTL() * 60,
            ],
        ], 200);
    }

    public function logout(Request $request): JsonResponse
    {
        $bearer = $request->bearerToken();
        if (is_string($bearer) && substr_count($bearer, '.') === 2) {
            try {
                JWTAuth::setToken($bearer)->invalidate(true);
            } catch (JWTException) {
                // Token sudah tidak valid/tercabut
            }
            auth('api')->forgetUser();
        }

        $sanctumToken = $request->user()?->currentAccessToken();
        if ($sanctumToken && method_exists($sanctumToken, 'delete')) {
            $sanctumToken->delete();
        }

        return response()->json([
            'status' => 'sukses',
            'code' => '200',
            'message' => 'Logout berhasil',
            'data' => null,
        ], 200);
    }

    public function me(Request $request): JsonResponse
    {
        $user = $request->user();
        $pelanggan = $user->pelanggan ?? Pelanggan::firstOrCreate(
            ['user_id' => $user->id],
            ['nama' => $user->name]
        );

        return response()->json([
            'status' => 'sukses',
            'code' => '200',
            'message' => 'Data profil pengguna',
            'data' => [
                'user' => [
                    'id' => $user->id,
                    'name' => $user->name,
                    'email' => $user->email,
                    'phone' => $user->phone,
                    'role' => $user->role,
                ],
                'pelanggan' => [
                    'id' => $pelanggan->id,
                    'nama' => $pelanggan->nama,
                ],
            ],
        ], 200);
    }
}
