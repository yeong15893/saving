import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:crypto/crypto.dart' as dc;
import 'package:cryptography/cryptography.dart';

/// Cross-compatible with Web Crypto PBKDF2-SHA256 + AES-256-GCM envelope format.
class CryptoService {
  static const int kIter = 120000;
  static const String kEnvelopeFormat = 'smart-ledger-e2ee-v1';

  static final Random _rng = Random.secure();
  static final AesGcm _aesGcm = AesGcm.with256bits();

  static Uint8List randomBytes(int length) {
    return Uint8List.fromList(List<int>.generate(length, (_) => _rng.nextInt(256)));
  }

  static String sha256Hex(String input) {
    return dc.sha256.convert(utf8.encode(input)).toString();
  }

  static String accountIdFor(String username) {
    return sha256Hex('smart-ledger-user:${username.trim().toLowerCase()}').substring(0, 16);
  }

  static String cloudFileNameFor(String accountId) => 'smart-ledger-$accountId.json';

  static Future<SecretKey> _deriveKey(String password, List<int> salt, int iterations) {
    final pbkdf2 = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: iterations,
      bits: 256,
    );
    return pbkdf2.deriveKeyFromPassword(password: password, nonce: salt);
  }

  static Future<String> hashVerifier(String password, String saltB64) async {
    final key = await _deriveKey(password, base64Decode(saltB64), kIter);
    final raw = await key.extractBytes();
    final digest = dc.sha256.convert(utf8.encode('verify:${base64Encode(raw)}'));
    return base64Encode(digest.bytes);
  }

  static Future<Map<String, dynamic>> encryptPayload(
    Map<String, dynamic> payloadObj,
    String password,
  ) async {
    final salt = randomBytes(16);
    final nonce = randomBytes(12);
    final key = await _deriveKey(password, salt, kIter);
    final plain = utf8.encode(jsonEncode(payloadObj));
    final box = await _aesGcm.encrypt(plain, secretKey: key, nonce: nonce);
    // Concatenate cipherText + 16-byte MAC tag so it matches Web Crypto AES-GCM format.
    final ctWithTag = <int>[...box.cipherText, ...box.mac.bytes];
    return {
      'format': kEnvelopeFormat,
      'kdf': 'PBKDF2-SHA256',
      'iter': kIter,
      'salt': base64Encode(salt),
      'iv': base64Encode(nonce),
      'ct': base64Encode(ctWithTag),
      'updatedAt': DateTime.now().millisecondsSinceEpoch,
    };
  }

  static Future<Map<String, dynamic>> decryptEnvelope(
    Map<String, dynamic> envelope,
    String password,
  ) async {
    final iter = (envelope['iter'] as num?)?.toInt() ?? kIter;
    final salt = base64Decode(envelope['salt'].toString());
    final nonce = base64Decode(envelope['iv'].toString());
    final all = base64Decode(envelope['ct'].toString());
    if (all.length < 16) throw Exception('DECRYPT_FAIL');
    final cipherText = all.sublist(0, all.length - 16);
    final macBytes = all.sublist(all.length - 16);
    final key = await _deriveKey(password, salt, iter);
    final box = SecretBox(cipherText, nonce: nonce, mac: Mac(macBytes));
    try {
      final plainBytes = await _aesGcm.decrypt(box, secretKey: key);
      final decoded = jsonDecode(utf8.decode(plainBytes));
      return Map<String, dynamic>.from(decoded as Map);
    } catch (_) {
      throw Exception('DECRYPT_FAIL');
    }
  }
}
