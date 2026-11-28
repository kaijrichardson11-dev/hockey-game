import 'package:material_ui/material_ui.dart';
import 'package:hockey_core/hockey_core.dart';

/// A club's palette. Three colours come from the club itself: a bright
/// highlight, the standard, and a deep shadow. Every other colour in the app
/// is worked out from those three, so the club's palette is the whole look.
///
/// - The ground is the shadow.
/// - Panels lift from the shadow toward the standard.
/// - Ink is a tint of the highlight, so text belongs to the club too.
/// - The accent is the standard when it stands out from the ground, otherwise
///   the highlight.
class ClubLook {
  const ClubLook({
    required this.highlight,
    required this.standard,
    required this.shadow,
  });

  final Color highlight;
  final Color standard;
  final Color shadow;

  /// The page and the scaffold.
  Color get ground => shadow;

  /// Cards, panels and inputs.
  Color get panel => Color.lerp(shadow, standard, .35)!;

  /// The highest raised surface, such as snackbars and selected rows.
  Color get panelHigh => Color.lerp(shadow, standard, .55)!;

  /// Main text.
  Color get ink => Color.lerp(highlight, Colors.white, .88)!;

  /// Secondary text.
  Color get inkMuted => Color.lerp(ink, ground, .35)!;

  /// Hairline borders.
  Color get outline => Color.lerp(standard, ground, .45)!;

  /// Buttons, selections and focus.
  Color get accent =>
      contrastRatio(standard, ground) >= 2 ? standard : highlight;

  /// The depth edge under a button.
  Color get edge => Color.lerp(shadow, Colors.black, .4)!;

  /// A placeholder surface and its label.
  Color get placeholder => Color.lerp(ground, standard, .5)!;
  Color get placeholderInk => Color.lerp(ink, ground, .4)!;

  /// Text on [fill]: the ink or the ground, whichever reads better.
  Color on(Color fill) =>
      contrastRatio(ink, fill) >= contrastRatio(ground, fill) ? ink : ground;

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

/// The look for [team]. With no team (signed out), the first club's look.
ClubLook clubLook(Team? team) {
  if (team == null) return _presets['t0']!;
  return _presets[team.id] ?? ClubLook.fromBase(Color(team.color));
}
