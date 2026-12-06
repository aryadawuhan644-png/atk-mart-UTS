import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Penyimpanan token autentikasi Sanctum yang aman menggunakan flutter_secure_storage.
class TokenStorage {
  static const String _tokenKey = 'sanctum_auth_token';

  final FlutterSecureStorage _storage;

  const TokenStorage({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  Future<void> saveToken(String token) async {
    await _storage.write(key: _tokenKey, value: token);
  }

  Future<String?> readToken() async {
    final token = await _storage.read(key: _tokenKey);
    if (token == null || token.trim().isEmpty) return null;
    return token.trim();
  }

  Future<void> deleteToken() async {
    await _storage.delete(key: _tokenKey);
  }
}
