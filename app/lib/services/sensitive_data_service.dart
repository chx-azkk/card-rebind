import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart' as crypto;
import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SensitiveDataService {
  static const _storage = FlutterSecureStorage();
  static const _encryptionKeyStorageKey = 'sensitive_data_key_v1';
  static const _cipherPrefix = 'enc:v1:';
  static final _cipher = AesGcm.with256bits();

  static List<int>? _rawKey;
  static SecretKey? _secretKey;

  static Future<void> initialize() async {
    if (_secretKey != null && _rawKey != null) return;

    final existing = await _storage.read(key: _encryptionKeyStorageKey);
    if (existing != null && existing.isNotEmpty) {
      final bytes = base64Url.decode(existing);
      _rawKey = bytes;
      _secretKey = SecretKey(bytes);
      return;
    }

    final random = Random.secure();
    final bytes = List<int>.generate(32, (_) => random.nextInt(256));
    await _storage.write(
      key: _encryptionKeyStorageKey,
      value: base64Url.encode(bytes),
    );
    _rawKey = bytes;
    _secretKey = SecretKey(bytes);
  }

  static bool isEncryptedValue(String? value) {
    if (value == null || value.isEmpty) return false;
    return value.startsWith(_cipherPrefix);
  }

  static String normalizePhone(String value) {
    return value.replaceAll(RegExp(r'\s+'), '').trim();
  }

  static Future<String?> encryptNullable(
    String? value, {
    required String context,
  }) async {
    if (value == null) return null;
    final trimmed = value.trim();
    if (isEncryptedValue(trimmed)) return trimmed;

    await initialize();
    final nonce = _generateNonce();
    final secretBox = await _cipher.encrypt(
      utf8.encode(trimmed),
      secretKey: _secretKey!,
      nonce: nonce,
      aad: utf8.encode(context),
    );

    final payload = <int>[
      ...secretBox.nonce,
      ...secretBox.cipherText,
      ...secretBox.mac.bytes,
    ];
    return '$_cipherPrefix${base64Url.encode(payload)}';
  }

  static Future<String?> decryptNullable(
    String? value, {
    required String context,
  }) async {
    if (value == null || value.isEmpty) return value;
    if (!isEncryptedValue(value)) return value;

    await initialize();
    final encoded = value.substring(_cipherPrefix.length);
    final payload = base64Url.decode(encoded);
    if (payload.length < 12 + 16) {
      throw const FormatException('密文格式无效');
    }

    final nonce = payload.sublist(0, 12);
    final macBytes = payload.sublist(payload.length - 16);
    final cipherText = payload.sublist(12, payload.length - 16);

    final decrypted = await _cipher.decrypt(
      SecretBox(cipherText, nonce: nonce, mac: Mac(macBytes)),
      secretKey: _secretKey!,
      aad: utf8.encode(context),
    );
    return utf8.decode(decrypted);
  }

  static Future<String?> blindIndexPhone(String? value) async {
    if (value == null) return null;
    final normalized = normalizePhone(value);
    if (normalized.isEmpty) return null;

    await initialize();
    final keyBytes = _rawKey!;
    final digest =
        crypto.Hmac(crypto.sha256, keyBytes).convert(utf8.encode(normalized));
    return digest.toString();
  }

  static List<int> _generateNonce() {
    final random = Random.secure();
    return List<int>.generate(12, (_) => random.nextInt(256));
  }
}
