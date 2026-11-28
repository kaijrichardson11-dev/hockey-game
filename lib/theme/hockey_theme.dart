import 'package:material_ui/material_ui.dart';

import 'club_look.dart';

/// Every colour comes from the managed club's palette (see ClubLook). Only the
/// alert red is fixed, because a warning has to read as one for every club.
const _alert = Color(0xFFFF7A6E);

/// Rounded and chunky: every button has a soft-square radius and a thick edge
/// in the club's depth colour, so it reads as a physical key.
const _radius = BorderRadius.all(Radius.circular(22));

final _themes = <String, ThemeData>{};

/// The app theme for [look]. Themes are cached so that a rebuild with the same
/// club does not rebuild the whole tree.
ThemeData hockeyTheme(ClubLook look) {
  final key = '${look.highlight.toARGB32()}-${look.standard.toARGB32()}-'
      '${look.shadow.toARGB32()}';
  return _themes.putIfAbsent(key, () => _build(look));
}

ThemeData _build(ClubLook look) {
  final ground = look.ground;
  final ink = look.ink;
  final scheme = ColorScheme.dark(
    primary: look.accent,
    onPrimary: look.on(look.accent),
    primaryContainer: look.standard,
    onPrimaryContainer: look.on(look.standard),
    secondary: ink,
    onSecondary: ground,
    secondaryContainer: look.accent,
    onSecondaryContainer: look.on(look.accent),
    tertiary: look.highlight,
    onTertiary: look.on(look.highlight),
    error: _alert,
    onError: ground,
    surface: ground,
    onSurface: ink,
    onSurfaceVariant: look.inkMuted,
    surfaceContainerLowest: ground,
    surfaceContainerLow: ground,
    surfaceContainer: look.panel,
    surfaceContainerHigh: look.panel,
    surfaceContainerHighest: look.panelHigh,
    outline: look.outline,
    outlineVariant: look.outline,
    inverseSurface: ink,
    onInverseSurface: ground,
  );

  ButtonStyle filled() => ButtonStyle(
        elevation: const WidgetStatePropertyAll(0),
        shadowColor: const WidgetStatePropertyAll(Colors.transparent),
        minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
        padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 24, vertical: 14)),
        textStyle: const WidgetStatePropertyAll(
            TextStyle(fontWeight: FontWeight.w800, fontSize: 15, letterSpacing: .2)),
        shape: const WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: _radius)),
        backgroundColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.disabled) ? look.panel : look.accent),
        foregroundColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.disabled)
                ? look.inkMuted
                : look.on(look.accent)),
        side: WidgetStatePropertyAll(BorderSide(color: look.edge, width: 3)),
      );

  ButtonStyle outlined() => ButtonStyle(
        elevation: const WidgetStatePropertyAll(0),
        minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
        padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 22, vertical: 13)),
        textStyle: const WidgetStatePropertyAll(
            TextStyle(fontWeight: FontWeight.w800, fontSize: 15, letterSpacing: .2)),
        shape: const WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: _radius)),
        foregroundColor: WidgetStatePropertyAll(look.accent),
        side: WidgetStatePropertyAll(BorderSide(color: look.accent, width: 2)),
      );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: ground,
    appBarTheme: AppBarTheme(
      backgroundColor: ground,
      foregroundColor: ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle:
          TextStyle(color: ink, fontSize: 20, fontWeight: FontWeight.w800),
    ),
    cardTheme: CardThemeData(
      color: look.panel,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: look.outline),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(style: filled()),
    elevatedButtonTheme: ElevatedButtonThemeData(style: filled()),
    outlinedButtonTheme: OutlinedButtonThemeData(style: outlined()),
    textButtonTheme: TextButtonThemeData(
      style: ButtonStyle(
        shape: const WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: _radius)),
        foregroundColor: WidgetStatePropertyAll(look.accent),
        textStyle: const WidgetStatePropertyAll(
            TextStyle(fontWeight: FontWeight.w800)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: look.panel,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: look.outline),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: look.outline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: look.accent, width: 2),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: look.panel,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: look.panelHigh,
      contentTextStyle: TextStyle(color: ink),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      behavior: SnackBarBehavior.floating,
    ),
  );
}
