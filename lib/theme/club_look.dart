// Each club's colours, and the checks that keep text readable in them. The app
// theme is built from these in hockey_theme.dart.
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:hockey_core/hockey_core.dart';

/// A club's palette, which is the whole look of the app for its manager.
///
/// A club built from a mascot uses the four colours the Team Builder shows:
///
/// - The **main** colour ([standard]) fills the main buttons.
/// - The **deep** shade of it tints the side menu ([rail]).
/// - The third, a pale **[trim]**, is for headings, table headings, card edges
///   and quieter buttons.
/// - The fourth, a contrasting **[spark]**, picks things out: the chosen tab and
///   menu item, links, progress bars, the club's own table row and the mark
///   beside each panel title.
///
/// The page itself stays dark, with only a hint of the main colour, so that the
/// colours stand out. The old league clubs have set colours of their own, and
/// their other colours are worked out from those.
class ClubLook {
  const ClubLook({
    required this.highlight,
    required this.standard,
    required this.shadow,
    this.deepColor,
    this.trimColor,
    this.sparkColor,
    this.panelColor,
    this.raisedColor,
  });

  final Color highlight;
  final Color standard;
  final Color shadow;

  /// Colours a mascot's look sets for itself. When null they are worked out.
  final Color? deepColor, trimColor, sparkColor, panelColor, raisedColor;

  Color get deep => deepColor ?? Color.lerp(standard, shadow, .5)!;

  /// The third colour.
  Color get trim => trimColor ?? Color.lerp(highlight, Colors.white, .72)!;

  /// The fourth colour.
  Color get spark => sparkColor ?? _turned(standard);

  /// The page and the scaffold.
  Color get ground => shadow;

  /// Cards, panels and inputs.
  Color get panel => panelColor ?? Color.lerp(shadow, standard, .35)!;

  /// The highest raised surface, such as snackbars and selected rows.
  Color get panelHigh => raisedColor ?? Color.lerp(shadow, standard, .55)!;

  /// The side menu.
  Color get rail => Color.lerp(ground, deep, .4)!;

  /// Main text.
  Color get ink => Color.lerp(highlight, Colors.white, .88)!;

  /// Secondary text.
  Color get inkMuted => Color.lerp(ink, ground, .3)!;

  /// Hairline borders.
  Color get outline => Color.lerp(standard, ground, .45)!;

  /// The edges of cards and boxes, in the third colour.
  Color get rim => Color.lerp(trim, panel, .72)!;

  /// Main buttons.
  Color get accent =>
      contrastRatio(standard, ground) >= 2 ? standard : highlight;

  /// The depth edge under a button.
  Color get edge => Color.lerp(shadow, Colors.black, .4)!;

  /// A placeholder surface and its label.
  Color get placeholder => Color.lerp(ground, standard, .5)!;
  Color get placeholderInk => Color.lerp(ink, ground, .4)!;

  /// A soft fill of [color] that ordinary text can still be read on.
  Color wash(Color color) => Color.lerp(panel, color, .28)!;

  /// Text on [fill]: the ink or the ground, whichever reads better, or else
  /// plain white or black.
  Color on(Color fill) {
    Color better(Color a, Color b) =>
        contrastRatio(a, fill) >= contrastRatio(b, fill) ? a : b;
    final own = better(ink, ground);
    return contrastRatio(own, fill) >= 4.5
        ? own
        : better(Colors.white, Colors.black);
  }

  /// The four colours of [mascot], on a dark page.
  factory ClubLook.mascot(Mascot mascot) {
    final [main, deep, trim, spark] = [
      for (final c in paletteOf(mascot)) Color(c)
    ];
    final hue = HSLColor.fromColor(main).hue;
    Color tone(double saturation, double lightness) =>
        HSLColor.fromAHSL(1, hue, saturation, lightness).toColor();
    return ClubLook(
      highlight: tone(.9, .68),
      standard: main,
      shadow: tone(.3, .07),
      deepColor: deep,
      trimColor: trim,
      sparkColor: spark,
      panelColor: tone(.22, .12),
      raisedColor: tone(.2, .18),
    );
  }

  /// A look for a club with no preset, built from its base colour.
  factory ClubLook.fromBase(Color base) {
    final hsl = HSLColor.fromColor(base);
    final lightness = hsl.lightness;
    final saturation = hsl.saturation;
    return ClubLook(
      highlight: hsl
          .withLightness(_clamp(lightness + .2 + (1 - lightness) * .12, .44, .74))
          .withSaturation(_clamp(saturation * .95 + .04, 0, .9))
          .toColor(),
      standard: base,
      shadow: hsl
          .withLightness(_clamp(lightness * .5, .05, .4))
          .withSaturation(_clamp(saturation * 1.05, 0, 1))
          .toColor(),
    );
  }
}

double _clamp(double value, double low, double high) =>
    value < low ? low : (value > high ? high : value);

/// A colour a third of the way round the wheel from [color], and bright.
Color _turned(Color color) {
  final hsl = HSLColor.fromColor(color);
  return HSLColor.fromAHSL(
          1, (hsl.hue + 120) % 360, _clamp(hsl.saturation, .6, .9), .62)
      .toColor();
}

/// [color], lightened only as far as it must be to be read on [background].
Color readableOn(Color color, Color background, [double ratio = 4.5]) {
  var hsl = HSLColor.fromColor(color);
  var result = color;
  while (contrastRatio(result, background) < ratio && hsl.lightness < 1) {
    hsl = hsl.withLightness(math.min(1, hsl.lightness + .02));
    result = hsl.toColor();
  }
  return result;
}

/// WCAG contrast ratio between two colours, from 1 to 21.
double contrastRatio(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + .05) / (lo + .05);
}

/// The looks for the sixteen clubs in the league, by team id (t0 to t15).
/// Each set was worked out from the club's main colour in the logo code, so
/// it matches the team picker in the art direction preview.
const _presets = <String, ClubLook>{
  't0': ClubLook(highlight: Color(0xFF2170D5), standard: Color(0xFF0D2B52), shadow: Color(0xFF06142A)),
  't1': ClubLook(highlight: Color(0xFF1AC6B0), standard: Color(0xFF07352F), shadow: Color(0xFF031B1A)),
  't2': ClubLook(highlight: Color(0xFFAA7366), standard: Color(0xFF4E342E), shadow: Color(0xFF271717)),
  't3': ClubLook(highlight: Color(0xFFE56161), standard: Color(0xFF9E1B1B), shadow: Color(0xFF510C1B)),
  't4': ClubLook(highlight: Color(0xFF4E5ADB), standard: Color(0xFF1A237E), shadow: Color(0xFF0C1140)),
  't5': ClubLook(highlight: Color(0xFF1CD5F3), standard: Color(0xFF00697A), shadow: Color(0xFF00303D)),
  't6': ClubLook(highlight: Color(0xFF7595A5), standard: Color(0xFF37474F), shadow: Color(0xFF1B2328)),
  't7': ClubLook(highlight: Color(0xFF6ECC73), standard: Color(0xFF2E7D32), shadow: Color(0xFF163F20)),
  't8': ClubLook(highlight: Color(0xFFF69455), standard: Color(0xFFBF4A00), shadow: Color(0xFF600D00)),
  't9': ClubLook(highlight: Color(0xFFA26256), standard: Color(0xFF3E2723), shadow: Color(0xFF1F1112)),
  't10': ClubLook(highlight: Color(0xFF904AE6), standard: Color(0xFF4A148C), shadow: Color(0xFF210848)),
  't11': ClubLook(highlight: Color(0xFF0DE6EF), standard: Color(0xFF006064), shadow: Color(0xFF002C32)),
  't12': ClubLook(highlight: Color(0xFF608496), standard: Color(0xFF263238), shadow: Color(0xFF13191C)),
  't13': ClubLook(highlight: Color(0xFFEB3C99), standard: Color(0xFF880E4F), shadow: Color(0xFF460532)),
  't14': ClubLook(highlight: Color(0xFFD84040), standard: Color(0xFF6E1717), shadow: Color(0xFF380A14)),
  't15': ClubLook(highlight: Color(0xFF735AE1), standard: Color(0xFF311B92), shadow: Color(0xFF150C4A)),
};

/// Signing in and building a club happen before there is a club to take
/// colours from, so those screens are plain blue.
const _noClub = ClubLook(
    highlight: Color(0xFF2170D5),
    standard: Color(0xFF0D2B52),
    shadow: Color(0xFF06142A),
    sparkColor: Color(0xFF2170D5));

/// The look for [team]: its mascot's colours if it was built from one. The old
/// league clubs have their own, by team id.
ClubLook clubLook(Team? team) {
  if (team == null) return _noClub;
  // Every league's clubs are numbered t0 to t15, so the mascot comes first.
  final mascot = team.mascot == null ? null : mascotNamed(team.mascot!);
  if (mascot != null) return ClubLook.mascot(mascot);
  return _presets[team.id] ?? ClubLook.fromBase(Color(team.color));
}
