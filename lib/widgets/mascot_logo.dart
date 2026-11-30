import 'package:hockey_core/hockey_core.dart';
import 'package:material_ui/material_ui.dart';

/// The logo of a club built from a mascot. Every mascot has a picture in
/// assets/logos, made from the drawing of the same name in logo-redraws by
/// logo-redraws/build-logos.sh.
class MascotLogo extends StatelessWidget {
  const MascotLogo(this.mascot, {super.key, this.size = 96});
  final Mascot mascot;
  final double size;

  /// The picture for [mascot].
  static String assetOf(Mascot mascot) =>
      'assets/logos/${mascot.name.toLowerCase()}.webp';

  @override
  Widget build(BuildContext context) => Image.asset(
        assetOf(mascot),
        width: size,
        height: size,
        fit: BoxFit.contain,
        // Badges are drawn far smaller than the picture, so smooth them.
        filterQuality: FilterQuality.medium,
      );
}
