// Password hashing, random secrets and session token digests.
import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

final _random = Random.secure();

/// [bytes] random bytes as hexadecimal.
String randomHex(int bytes) => [
      for (var i = 0; i < bytes; i++)
        _random.nextInt(256).toRadixString(16).padLeft(2, '0')
    ].join();

/// PBKDF2 with HMAC-SHA256, producing one 32 byte block.
String pbkdf2(String password, String salt, int iterations) {
  final hmac = Hmac(sha256, utf8.encode(password));
  var block = hmac.convert([...utf8.encode(salt), 0, 0, 0, 1]).bytes;
  final out = Uint8List.fromList(block);
  for (var i = 1; i < iterations; i++) {
    block = hmac.convert(block).bytes;
    for (var j = 0; j < out.length; j++) {
      out[j] ^= block[j];
    }
  }
  return [for (final b in out) b.toRadixString(16).padLeft(2, '0')].join();
}

/// Hashes off the main isolate, so that logins do not stall the games.
Future<String> hashPassword(String password, String salt, int iterations) =>
    Isolate.run(() => pbkdf2(password, salt, iterations));

/// Takes the same time wherever the first difference is.
bool constantTimeEquals(String a, String b) {
  if (a.length != b.length) return false;
  var different = 0;
  for (var i = 0; i < a.length; i++) {
    different |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
  }
  return different == 0;
}

/// Only this digest of a session token is stored.
String tokenDigest(String token) =>
    sha256.convert(utf8.encode(token)).toString();
