// Every game review says what decided the game, and some advice names a player.
import 'dart:convert';

import 'package:hockey_core/engine.dart';
import 'package:test/test.dart';

import 'contracts_test.dart' show newLeague;

void main() {
  test('each review says what decided the game, and survives a save', () {
    final league = newLeague('decisive');
    while (league.currentRoundIndex < 20) {
      league.advanceTo(league.worldMs + 18 * hour);
    }
    final reviews = league.reviews['t0']!;
    expect(reviews, isNotEmpty);
    for (final r in reviews) {
      expect(r.decisive, isNotEmpty, reason: r.headline);
      expect(r.decisive, endsWith('.'), reason: r.decisive);
      final loaded = GameReview.fromJson(
          jsonDecode(jsonEncode(r.toJson())) as Map<String, dynamic>);
      expect(loaded.decisive, r.decisive);
    }
    // Some advice names a player, rather than only a general idea.
    final named = RegExp(r'[A-Z][a-z]+ [A-Z][a-z]+');
    expect(
        reviews.any((r) => r.improve.any(named.hasMatch)), isTrue,
        reason: 'no advice named anyone in 20 games');
  });
}
