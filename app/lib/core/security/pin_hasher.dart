import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Hash de PIN con PBKDF2-HMAC-SHA256 y sal aleatoria. El PIN nunca se guarda en claro.
abstract final class PinHasher {
  static const iterations = 60000;
  static const _keyLength = 32;

  static bool isValidPin(String pin) => RegExp(r'^\d{4,6}$').hasMatch(pin);

  static String newSalt() {
    final r = Random.secure();
    return base64Encode(List<int>.generate(16, (_) => r.nextInt(256)));
  }

  static String hash(String pin, String salt) => base64Encode(_pbkdf2(utf8.encode(pin), base64Decode(salt)));

  /// Comparación en tiempo constante.
  static bool verify(String pin, String salt, String expectedHash) {
    final a = base64Decode(hash(pin, salt));
    final b = base64Decode(expectedHash);
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }

  static Uint8List _pbkdf2(List<int> password, List<int> salt) {
    final hmac = Hmac(sha256, password);
    final out = Uint8List(_keyLength);
    // Un solo bloque basta: SHA-256 produce 32 bytes = _keyLength.
    final block = Uint8List.fromList([...salt, 0, 0, 0, 1]);
    var u = hmac.convert(block).bytes;
    final t = Uint8List.fromList(u);
    for (var i = 1; i < iterations; i++) {
      u = hmac.convert(u).bytes;
      for (var j = 0; j < t.length; j++) {
        t[j] ^= u[j];
      }
    }
    out.setAll(0, t);
    return out;
  }
}
