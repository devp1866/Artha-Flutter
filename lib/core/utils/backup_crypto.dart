import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';

const int _kBackupCryptoVersion = 1;
const int _kPbkdf2Iterations = 10000;

/// Returns `true` if [rawText] is a JSON-encoded Artha encrypted backup envelope.
bool isEncryptedBackupEnvelope(String rawText) {
  try {
    final decoded = jsonDecode(rawText);
    return decoded is Map<String, dynamic> &&
        decoded['artha_encrypted_backup'] == true;
  } catch (_) {
    return false;
  }
}

/// Encrypts [plainJson] with [passphrase] using PBKDF2-HMAC-SHA256 key
/// derivation, SHA-256 CTR stream cipher, and Encrypt-then-MAC (HMAC-SHA256).
String encryptBackupJson(String plainJson, String passphrase) {
  if (passphrase.isEmpty) {
    throw ArgumentError.value(passphrase, 'passphrase', 'Must not be empty.');
  }

  final rng = Random.secure();
  final salt = _randomBytes(rng, 16);
  final iv = _randomBytes(rng, 16);

  final derived = _pbkdf2HmacSha256(
    utf8.encode(passphrase),
    salt,
    _kPbkdf2Iterations,
    64,
  );
  final encKey = derived.sublist(0, 32);
  final macKey = derived.sublist(32, 64);

  final plainBytes = Uint8List.fromList(utf8.encode(plainJson));
  final ciphertext = _xorSha256Ctr(plainBytes, encKey, iv);

  final macInput = BytesBuilder(copy: false)
    ..add(salt)
    ..add(iv)
    ..add(ciphertext);
  final mac = Hmac(sha256, macKey).convert(macInput.toBytes()).bytes;

  return jsonEncode({
    'artha_encrypted_backup': true,
    'v': _kBackupCryptoVersion,
    'kdf': 'pbkdf2-hmac-sha256',
    'iterations': _kPbkdf2Iterations,
    'salt': base64Encode(salt),
    'iv': base64Encode(iv),
    'ciphertext': base64Encode(ciphertext),
    'mac': base64Encode(mac),
  });
}

/// Verifies integrity and decrypts an encrypted backup envelope created by
/// [encryptBackupJson]. Throws [FormatException] on wrong passphrase or
/// tampered/malformed payloads.
String decryptBackupEnvelope(String rawText, String passphrase) {
  if (passphrase.isEmpty) {
    throw const FormatException('Passphrase is required.');
  }

  final dynamic decoded;
  try {
    decoded = jsonDecode(rawText);
  } catch (_) {
    throw const FormatException('Invalid encrypted backup format.');
  }
  if (decoded is! Map<String, dynamic> ||
      decoded['artha_encrypted_backup'] != true) {
    throw const FormatException('Not an encrypted Artha backup.');
  }

  final version = decoded['v'];
  final iterations = decoded['iterations'];
  final saltB64 = decoded['salt'];
  final ivB64 = decoded['iv'];
  final cipherB64 = decoded['ciphertext'];
  final macB64 = decoded['mac'];

  if (version != _kBackupCryptoVersion ||
      iterations is! int ||
      iterations < 1000 ||
      iterations > 200000 ||
      saltB64 is! String ||
      ivB64 is! String ||
      cipherB64 is! String ||
      macB64 is! String) {
    throw const FormatException('Unsupported or corrupted backup header.');
  }

  final Uint8List salt;
  final Uint8List iv;
  final Uint8List ciphertext;
  final Uint8List expectedMac;
  try {
    salt = Uint8List.fromList(base64Decode(saltB64));
    iv = Uint8List.fromList(base64Decode(ivB64));
    ciphertext = Uint8List.fromList(base64Decode(cipherB64));
    expectedMac = Uint8List.fromList(base64Decode(macB64));
  } catch (_) {
    throw const FormatException('Corrupted base64 data in encrypted backup.');
  }

  final derived = _pbkdf2HmacSha256(
    utf8.encode(passphrase),
    salt,
    iterations,
    64,
  );
  final encKey = derived.sublist(0, 32);
  final macKey = derived.sublist(32, 64);

  final macInput = BytesBuilder(copy: false)
    ..add(salt)
    ..add(iv)
    ..add(ciphertext);
  final actualMac = Hmac(sha256, macKey).convert(macInput.toBytes()).bytes;

  if (!_constantTimeEquals(actualMac, expectedMac)) {
    throw const FormatException(
      'Incorrect passphrase or backup file has been modified.',
    );
  }

  final plainBytes = _xorSha256Ctr(ciphertext, encKey, iv);
  try {
    return utf8.decode(plainBytes);
  } catch (_) {
    throw const FormatException('Failed to decode decrypted backup contents.');
  }
}

Uint8List _randomBytes(Random rng, int length) {
  final out = Uint8List(length);
  for (int i = 0; i < length; i++) {
    out[i] = rng.nextInt(256);
  }
  return out;
}

Uint8List _xorSha256Ctr(Uint8List input, Uint8List encKey, Uint8List iv) {
  final out = Uint8List(input.length);
  final counterBytes = Uint8List(4);
  int offset = 0;
  int blockIndex = 0;

  while (offset < input.length) {
    counterBytes[0] = (blockIndex >> 24) & 0xff;
    counterBytes[1] = (blockIndex >> 16) & 0xff;
    counterBytes[2] = (blockIndex >> 8) & 0xff;
    counterBytes[3] = blockIndex & 0xff;

    final keystreamInput = BytesBuilder(copy: false)
      ..add(encKey)
      ..add(iv)
      ..add(counterBytes);
    final keystream = sha256.convert(keystreamInput.toBytes()).bytes;

    final chunkLen =
        (input.length - offset) < keystream.length ? (input.length - offset) : keystream.length;
    for (int i = 0; i < chunkLen; i++) {
      out[offset + i] = input[offset + i] ^ keystream[i];
    }
    offset += chunkLen;
    blockIndex++;
  }

  return out;
}

Uint8List _pbkdf2HmacSha256(
  List<int> password,
  List<int> salt,
  int iterations,
  int keyLength,
) {
  final hmac = Hmac(sha256, password);
  const hashLen = 32;
  final blockCount = (keyLength + hashLen - 1) ~/ hashLen;
  final out = BytesBuilder(copy: false);

  for (int block = 1; block <= blockCount; block++) {
    final blockBytes = Uint8List(4)
      ..[0] = (block >> 24) & 0xff
      ..[1] = (block >> 16) & 0xff
      ..[2] = (block >> 8) & 0xff
      ..[3] = block & 0xff;

    final firstInput = BytesBuilder(copy: false)
      ..add(salt)
      ..add(blockBytes);
    var u = hmac.convert(firstInput.toBytes()).bytes;
    final t = Uint8List.fromList(u);

    for (int iter = 1; iter < iterations; iter++) {
      u = hmac.convert(u).bytes;
      for (int j = 0; j < t.length; j++) {
        t[j] ^= u[j];
      }
    }
    out.add(t);
  }

  return Uint8List.fromList(out.toBytes().sublist(0, keyLength));
}

bool _constantTimeEquals(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  int diff = 0;
  for (int i = 0; i < a.length; i++) {
    diff |= a[i] ^ b[i];
  }
  return diff == 0;
}
