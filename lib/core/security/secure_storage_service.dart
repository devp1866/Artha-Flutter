import 'dart:convert';
import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Minimal key-value interface so secure storage migration logic can be unit
/// tested on the Dart VM without platform channels.
abstract class SecureKeyValueStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class PlatformSecureKeyValueStore implements SecureKeyValueStore {
  final FlutterSecureStorage _storage;

  const PlatformSecureKeyValueStore([
    this._storage = const FlutterSecureStorage(
      aOptions: AndroidOptions(encryptedSharedPreferences: true),
      iOptions: IOSOptions(
        accessibility: KeychainAccessibility.first_unlock_this_device,
      ),
    ),
  ]);

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// Manages the random 256-bit SQLCipher database encryption key stored inside
/// Android Keystore / iOS Keychain.
class SecureDatabaseKeyStore {
  static const String dbKeyName = 'artha_sqlcipher_db_key_v1';

  final SecureKeyValueStore _store;

  const SecureDatabaseKeyStore([
    this._store = const PlatformSecureKeyValueStore(),
  ]);

  Future<String> getOrCreateKey() async {
    final existing = await _store.read(dbKeyName);
    if (existing != null && existing.isNotEmpty) {
      return existing;
    }

    final rng = Random.secure();
    final bytes = List<int>.generate(32, (_) => rng.nextInt(256));
    final key = base64Encode(bytes);
    await _store.write(dbKeyName, key);
    return key;
  }
}

/// Supabase [LocalStorage] backed by Keystore/Keychain secure storage.
///
/// On first read after upgrading from older builds, transparently migrates the
/// existing session JSON out of [SharedPreferences] so users are NOT logged out.
class SecureSupabaseLocalStorage extends LocalStorage {
  final String _persistSessionKey;
  final SecureKeyValueStore _secureStore;
  final SharedPreferences _legacyPrefs;

  SecureSupabaseLocalStorage({
    required String persistSessionKey,
    required SharedPreferences legacyPrefs,
    SecureKeyValueStore secureStore = const PlatformSecureKeyValueStore(),
  })  : _persistSessionKey = persistSessionKey,
        _legacyPrefs = legacyPrefs,
        _secureStore = secureStore;

  @override
  Future<void> initialize() async {
    await _migrateLegacyIfNeeded();
  }

  Future<void> _migrateLegacyIfNeeded() async {
    final inSecure = await _secureStore.read(_persistSessionKey);
    if (inSecure != null && inSecure.isNotEmpty) return;

    final legacyValue = _legacyPrefs.getString(_persistSessionKey);
    if (legacyValue != null && legacyValue.isNotEmpty) {
      await _secureStore.write(_persistSessionKey, legacyValue);
      await _legacyPrefs.remove(_persistSessionKey);
    }
  }

  @override
  Future<String?> accessToken() async {
    await _migrateLegacyIfNeeded();
    return _secureStore.read(_persistSessionKey);
  }

  @override
  Future<bool> hasAccessToken() async {
    final token = await accessToken();
    return token != null && token.isNotEmpty;
  }

  @override
  Future<void> persistSession(String persistSessionString) async {
    await _secureStore.write(_persistSessionKey, persistSessionString);
    if (_legacyPrefs.containsKey(_persistSessionKey)) {
      await _legacyPrefs.remove(_persistSessionKey);
    }
  }

  @override
  Future<void> removePersistedSession() async {
    await _secureStore.delete(_persistSessionKey);
    if (_legacyPrefs.containsKey(_persistSessionKey)) {
      await _legacyPrefs.remove(_persistSessionKey);
    }
  }
}
