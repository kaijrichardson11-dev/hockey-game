import 'package:material_ui/material_ui.dart';

import 'club_look.dart';

/// Every colour comes from the managed club's palette (see ClubLook). Only the
/// alert red is fixed, because a warning has to read as one for every club.
///
/// In the colour scheme, `primary` is the club's main colour, `tertiary` its
/// third and `secondary` its fourth, each light enough to read as text.
const _alert = Color(0xFFFF7A6E);

/// Rounded and chunky: every button has a soft-square radius and a thick edge
/// in the club's depth colour, so it reads as a physical key.
const _radius = BorderRadius.all(Radius.circular(22));

final _themes = <String, ThemeData>{};

/// The app theme for [look]. Themes are cached so that a rebuild with the same
/// club does not rebuild the whole tree.
ThemeData hockeyTheme(ClubLook look) {
  final key = [
    look.highlight,
    look.standard,
    look.shadow,
    look.trim,
    look.spark,
    look.panel,
  ].map((c) => c.toARGB32()).join('-');
  return _themes.putIfAbsent(key, () => _build(look));
}

ThemeData _build(ClubLook look) {
  final ground = look.ground;
  final ink = look.ink;
  // The main, third and fourth colours as text.
  final main = readableOn(look.accent, look.panel);
  final trim = readableOn(look.trim, look.panel);
  final spark = readableOn(look.spark, look.panel);
  // Quieter words in the third colour: unchosen tabs and menu items.
  final quiet = readableOn(
      Color.lerp(look.trim, ground, .3)!, Color.lerp(look.rail, ground, .5)!);
  final quietOnRail = readableOn(quiet, look.rail);
  final scheme = ColorScheme.dark(
    primary: main,
    onPrimary: look.on(main),
    primaryContainer: look.wash(look.standard),
    onPrimaryContainer: ink,
    secondary: spark,
    onSecondary: look.on(spark),
    secondaryContainer: look.wash(look.spark),
    onSecondaryContainer: ink,
    tertiary: trim,
    onTertiary: look.on(trim),
    error: _alert,
    onError: ground,
    errorContainer: Color.lerp(ground, _alert, .28),
    onErrorContainer: ink,
    surface: ground,
    onSurface: ink,
    onSurfaceVariant: look.inkMuted,
    surfaceContainerLowest: ground,
    surfaceContainerLow: ground,
    surfaceContainer: look.panel,
    surfaceContainerHigh: look.panel,
    surfaceContainerHighest: look.panelHigh,
    outline: look.outline,
    outlineVariant: look.rim,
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
        foregroundColor: WidgetStatePropertyAll(trim),
        side: WidgetStatePropertyAll(BorderSide(
            color: Color.lerp(look.trim, look.panel, .35)!, width: 2)),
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
          TextStyle(color: trim, fontSize: 20, fontWeight: FontWeight.w800),
      shape: Border(bottom: BorderSide(color: look.spark, width: 2)),
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: spark,
      unselectedLabelColor: quiet,
      indicatorColor: look.spark,
      indicator: UnderlineTabIndicator(
          borderSide: BorderSide(color: look.spark, width: 4)),
      dividerColor: look.rim,
      labelStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
      unselectedLabelStyle:
          const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: look.rail,
      indicatorColor: look.spark,
      selectedIconTheme: IconThemeData(color: look.on(look.spark)),
      unselectedIconTheme: IconThemeData(color: quietOnRail),
      selectedLabelTextStyle: TextStyle(
          color: readableOn(look.spark, look.rail),
          fontSize: 12,
          fontWeight: FontWeight.w800),
      unselectedLabelTextStyle: TextStyle(
          color: quietOnRail, fontSize: 12, fontWeight: FontWeight.w600),
    ),
    navigationDrawerTheme: NavigationDrawerThemeData(
      backgroundColor: look.rail,
      indicatorColor: look.spark,
      iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(
          color: states.contains(WidgetState.selected)
              ? look.on(look.spark)
              : quietOnRail)),
      labelTextStyle: WidgetStateProperty.resolveWith((states) => TextStyle(
          color: states.contains(WidgetState.selected)
              ? look.on(look.spark)
              : quietOnRail,
          fontWeight: FontWeight.w700)),
    ),
    dividerTheme: DividerThemeData(color: look.rim),
    chipTheme: ChipThemeData(
      selectedColor: look.wash(look.spark),
      checkmarkColor: ink,
      side: WidgetStateBorderSide.resolveWith((states) => BorderSide(
          color: states.contains(WidgetState.selected) ? look.spark : look.rim,
          width: states.contains(WidgetState.selected) ? 2 : 1)),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: spark,
      linearTrackColor: look.panelHigh,
    ),
    sliderTheme: SliderThemeData(
        activeTrackColor: look.spark, thumbColor: look.spark),
    dataTableTheme: DataTableThemeData(
      headingRowColor:
          WidgetStatePropertyAll(Color.lerp(look.panel, look.spark, .12)),
      headingTextStyle:
          TextStyle(color: trim, fontSize: 13, fontWeight: FontWeight.w800),
    ),
    cardTheme: CardThemeData(
      color: look.panel,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: look.rim),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(style: filled()),
    elevatedButtonTheme: ElevatedButtonThemeData(style: filled()),
    outlinedButtonTheme: OutlinedButtonThemeData(style: outlined()),
    textButtonTheme: TextButtonThemeData(
      style: ButtonStyle(
        shape: const WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: _radius)),
        foregroundColor: WidgetStatePropertyAll(spark),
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
        borderSide: BorderSide(color: look.spark, width: 2),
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
