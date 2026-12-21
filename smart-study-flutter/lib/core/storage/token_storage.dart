import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Immutable pair of JWT access and refresh tokens.
@immutable
class TokenPair {
  const TokenPair({
    required this.accessToken,
    required this.refreshToken,
    this.tokenType = 'bearer',
  });

  final String accessToken;
  final String refreshToken;
  final String tokenType;

  factory TokenPair.fromJson(Map<String, dynamic> json) {
    return TokenPair(
      accessToken: json['access_token'] as String,
      refreshToken: json['refresh_token'] as String,
      tokenType: (json['token_type'] as String?) ?? 'bearer',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'access_token': accessToken,
      'refresh_token': refreshToken,
      'token_type': tokenType,
    };
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is TokenPair &&
            other.accessToken == accessToken &&
            other.refreshToken == refreshToken &&
            other.tokenType == tokenType);
  }

  @override
  int get hashCode => Object.hash(accessToken, refreshToken, tokenType);
}

/// Abstract token vault so unit tests can substitute an in-memory fake.
abstract interface class TokenStorage {
  Future<String?> readAccessToken();
  Future<String?> readRefreshToken();
  Future<TokenPair?> readTokens();
  Future<void> saveTokens(TokenPair tokens);
  Future<void> clearTokens();
}

/// Stores JWT tokens securely in platform keystore/keychain.
class SecureTokenStorage implements TokenStorage {
  SecureTokenStorage({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
            );

  static const String _accessTokenKey = 'smart_study_access_token';
  static const String _refreshTokenKey = 'smart_study_refresh_token';
  static const String _tokenTypeKey = 'smart_study_token_type';

  final FlutterSecureStorage _storage;

  @override
  Future<String?> readAccessToken() => _storage.read(key: _accessTokenKey);

  @override
  Future<String?> readRefreshToken() => _storage.read(key: _refreshTokenKey);

  @override
  Future<TokenPair?> readTokens() async {
    final accessToken = await readAccessToken();
    final refreshToken = await readRefreshToken();
    if (accessToken == null ||
        accessToken.isEmpty ||
        refreshToken == null ||
        refreshToken.isEmpty) {
      return null;
    }
    final tokenType = await _storage.read(key: _tokenTypeKey) ?? 'bearer';
    return TokenPair(
      accessToken: accessToken,
      refreshToken: refreshToken,
      tokenType: tokenType,
    );
  }

  @override
  Future<void> saveTokens(TokenPair tokens) async {
    await Future.wait([
      _storage.write(key: _accessTokenKey, value: tokens.accessToken),
      _storage.write(key: _refreshTokenKey, value: tokens.refreshToken),
      _storage.write(key: _tokenTypeKey, value: tokens.tokenType),
    ]);
  }

  @override
  Future<void> clearTokens() async {
    await Future.wait([
      _storage.delete(key: _accessTokenKey),
      _storage.delete(key: _refreshTokenKey),
      _storage.delete(key: _tokenTypeKey),
    ]);
  }
}
