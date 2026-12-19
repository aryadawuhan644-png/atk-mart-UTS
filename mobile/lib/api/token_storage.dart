import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Penyimpanan token autentikasi Sanctum & pelacakan token FCM perangkat yang aman.
class TokenStorage {
  static const String _tokenKey = 'sanctum_auth_token';
  static const String _fcmTokenKey = 'fcm_device_token';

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

  Future<void> saveFcmToken(String token) async {
    await _storage.write(key: _fcmTokenKey, value: token);
  }

  Future<String?> readFcmToken() async {
    final token = await _storage.read(key: _fcmTokenKey);
    if (token == null || token.trim().isEmpty) return null;
    return token.trim();
  }

  Future<void> deleteFcmToken() async {
    await _storage.delete(key: _fcmTokenKey);
  }
}
