import 'dart:convert';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';

/// Seeded xorshift128 generator, so that games can be replayed exactly.
///
/// xorshift is not secure on its own: enough output reveals its state. Each
/// purpose therefore gets a separate stream, derived one way from the world
/// secret, so that working out one stream says nothing about any other.
class Rng {
  Rng.keyed(String secret, String key) {
    final bytes = sha256.convert(utf8.encode('$secret\u0000$key')).bytes;
    int word(int at) =>
        (bytes[at] << 24) |
        (bytes[at + 1] << 16) |
        (bytes[at + 2] << 8) |
        bytes[at + 3];
    _x = word(0) & 0xFFFFFFFF;
    _y = word(4) & 0xFFFFFFFF;
    _z = word(8) & 0xFFFFFFFF;
    // An all-zero state would never change.
    _w = (word(12) & 0xFFFFFFFF) | 1;
    for (var i = 0; i < 12; i++) {
      _next();
    }
  }

  late int _x, _y, _z, _w;

  int _next() {
    final t = (_x ^ ((_x << 11) & 0xFFFFFFFF)) & 0xFFFFFFFF;
    _x = _y;
    _y = _z;
    _z = _w;
    _w = (_w ^ (_w >>> 19) ^ t ^ (t >>> 8)) & 0xFFFFFFFF;
    return _w;
  }

  /// Uniform in [0, 1).
  double nextDouble() => _next() / 4294967296.0;

  /// Uniform in [0, max).
  int nextInt(int max) => (nextDouble() * max).floor();

  /// Inclusive on both ends.
  int range(int min, int max) => min + nextInt(max - min + 1);

  bool chance(double p) => nextDouble() < p;

  double gaussian([double mean = 0, double deviation = 1]) {
    final u = 1 - nextDouble();
    final v = nextDouble();
    return mean +
        deviation *
            math.sqrt(-2 * math.log(u)) *
            math.cos(2 * math.pi * v);
  }

  T pick<T>(List<T> items) => items[nextInt(items.length)];

  T weighted<T>(List<T> items, double Function(T) weight) {
    var total = 0.0;
    for (final item in items) {
      total += math.max(0, weight(item));
    }
    var roll = nextDouble() * total;
    for (final item in items) {
      roll -= math.max(0, weight(item));
      if (roll < 0) return item;
    }
    return items.last;
  }

  void shuffle<T>(List<T> items) {
    for (var i = items.length - 1; i > 0; i--) {
      final j = nextInt(i + 1);
      final tmp = items[i];
      items[i] = items[j];
      items[j] = tmp;
    }
  }
}
