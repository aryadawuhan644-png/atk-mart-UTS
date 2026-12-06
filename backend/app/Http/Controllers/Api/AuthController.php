<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Pelanggan;
use App\Models\User;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;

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

        $token = $user->createToken('auth-token')->plainTextToken;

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

        $token = $user->createToken('auth-token')->plainTextToken;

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
            ],
        ], 200);
    }

    public function logout(Request $request): JsonResponse
    {
        $request->user()?->currentAccessToken()?->delete();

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
