import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Abstraction for storing sensitive local secrets (such as salted PIN digests).
abstract interface class KeyValueSecretStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

/// Platform-backed implementation using [FlutterSecureStorage].
class SecureSecretStore implements KeyValueSecretStore {
  const SecureSecretStore([this._storage = const FlutterSecureStorage()]);

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// In-memory secret store for deterministic unit and widget tests.
class InMemorySecretStore implements KeyValueSecretStore {
  final Map<String, String> _values = {};

  @override
  Future<String?> read(String key) async => _values[key];

  @override
  Future<void> write(String key, String value) async {
    _values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    _values.remove(key);
  }
}

/// Manages optional 4-digit local PIN hashing and verification.
class PinService {
  PinService(this._store);

  static const int _iterations = 10000;
  static final RegExp _pinPattern = RegExp(r'^\d{4}$');

  final KeyValueSecretStore _store;

  static bool isValidPinFormat(String pin) => _pinPattern.hasMatch(pin);

  String _storageKey(String userId) => 'wain_pin_digest_$userId';

  Future<void> setPin(String userId, String pin) async {
    if (!isValidPinFormat(pin)) {
      throw ArgumentError.value(pin, 'pin', 'PIN must be exactly 4 digits.');
    }

    final random = Random.secure();
    final saltBytes = List<int>.generate(16, (_) => random.nextInt(256));
    final saltHex = _toHex(saltBytes);
    final digestHex = _stretchDigest(saltHex, pin);

    await _store.write(_storageKey(userId), '$saltHex:$digestHex');
  }

  Future<bool> verifyPin(String userId, String pin) async {
    if (!isValidPinFormat(pin)) return false;

    final stored = await _store.read(_storageKey(userId));
    if (stored == null) return false;

    final parts = stored.split(':');
    if (parts.length != 2) return false;

    final saltHex = parts[0];
    final expectedHex = parts[1];
    final actualHex = _stretchDigest(saltHex, pin);

    return _constantTimeEquals(actualHex, expectedHex);
  }

  Future<bool> hasPin(String userId) async {
    final stored = await _store.read(_storageKey(userId));
    return stored != null && stored.contains(':');
  }

  Future<void> clearPin(String userId) => _store.delete(_storageKey(userId));

  String _stretchDigest(String saltHex, String pin) {
    List<int> bytes = utf8.encode('$saltHex:$pin');
    for (var i = 0; i < _iterations; i++) {
      bytes = sha256.convert(bytes).bytes;
    }
    return _toHex(bytes);
  }

  String _toHex(List<int> bytes) {
    final buffer = StringBuffer();
    for (final byte in bytes) {
      buffer.write(byte.toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }

  bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }
}
