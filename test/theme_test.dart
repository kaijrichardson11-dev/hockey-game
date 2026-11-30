// The club colour themes: a built club wears its own colours, and every club's
// text can be read.
import 'package:flutter_test/flutter_test.dart';
import 'package:hockey_core/engine.dart' show League, LeagueClubs;
import 'package:hockey_core/hockey_core.dart';
import 'package:hockey_dynasty/theme/club_look.dart';
import 'package:hockey_dynasty/theme/hockey_theme.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('a built club wears its own colours, wherever it is in the league', () {
    final league = League.create(
        secret: 'colours', openClubs: true, startingDraft: true);
    // The first club built is t0, which also numbers one of the old clubs.
    final id = league.claimBuilt('Aurora Bay', 'Storm')['team'] as String;
    final look = clubLook(league.team(id));
    final colours = paletteOf(mascotNamed('Storm')!);
    expect(look.standard.toARGB32(), colours[0]);
    expect(look.deep.toARGB32(), colours[1]);
    expect(look.trim.toARGB32(), colours[2]);
    expect(look.spark.toARGB32(), colours[3]);
  });

  test('every club can read its screens', () {
    final old = League.create(secret: 'old-clubs');
    final looks = {
      for (final mascot in mascots) mascot.name: ClubLook.mascot(mascot),
      for (final team in old.teams) team.name: clubLook(team),
    };
    final faint = <String>[];
    looks.forEach((club, look) {
      final theme = hockeyTheme(look);
      final c = theme.colorScheme;
      final rail = theme.navigationRailTheme;
      final tabs = theme.tabBarTheme;
      final table = theme.dataTableTheme;
      void check(String what, Color text, Color behind, [double least = 4.5]) {
        final ratio = contrastRatio(text, behind);
        if (ratio < least) {
          faint.add('$club: $what is ${ratio.toStringAsFixed(2)}');
        }
      }

      check('text on the page', c.onSurface, c.surface, 7);
      check('text on a panel', c.onSurface, c.surfaceContainer, 7);
      check('quieter text', c.onSurfaceVariant, c.surfaceContainer);
      check('text on a chosen row', c.onSurface, c.primaryContainer);
      check('text on a highlight', c.onSurface, c.secondaryContainer);
      check('the main colour as text', c.primary, c.surfaceContainer);
      check('the third colour as text', c.tertiary, c.surfaceContainer);
      check('the fourth colour as text', c.secondary, c.surfaceContainer);
      check('Eliminated', c.onError, c.error);
      check('Clinched', c.onTertiary, c.tertiary);
      check('the live label', c.onSecondary, c.secondary);
      check('a main button', look.on(look.accent), look.accent);
      check('the chosen menu icon', look.on(look.spark), look.spark);
      check('the chosen menu name', rail.selectedLabelTextStyle!.color!,
          rail.backgroundColor!);
      check('the other menu names', rail.unselectedLabelTextStyle!.color!,
          rail.backgroundColor!);
      check('the chosen tab', tabs.labelColor!, c.surface);
      check('the other tabs', tabs.unselectedLabelColor!, c.surface);
      check('table headings', table.headingTextStyle!.color!,
          table.headingRowColor!.resolve({})!);
    });
    expect(faint, isEmpty);
  });
}
