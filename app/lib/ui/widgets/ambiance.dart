import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/light_state.dart';
import 'light_colors.dart';

/// Une lumière telle qu'elle éclaire l'écran : sa couleur et sa force (0–1).
typedef Glow = ({Color color, double strength});

Glow glowOf(LightState light, {bool reachable = true}) => (
  color: displayColor(light),
  strength: reachable && light.on ? 0.25 + 0.75 * light.brightness / 100 : 0,
);

/// Le halo des lumières allumées, qui déborde du haut de l'écran comme une
/// lampe dans une pièce sombre. Éteint, l'écran reste dans la pénombre.
class Ambiance extends StatelessWidget {
  const Ambiance({super.key, required this.glows, required this.child});

  final List<Glow> glows;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final reduce = MediaQuery.disableAnimationsOf(context);
    final lit = glows.where((g) => g.strength > 0).toList();
    return Stack(
      fit: StackFit.expand,
      children: [
        TweenAnimationBuilder<double>(
          tween: Tween(end: lit.isEmpty ? 0 : 1),
          duration: reduce ? Duration.zero : const Duration(milliseconds: 600),
          curve: Curves.easeOutCubic,
          builder: (_, fade, _) => CustomPaint(
            painter: _HaloPainter(
              glows: lit,
              fade: fade,
              maxAlpha: dark ? 0.8 : 0.4,
            ),
          ),
        ),
        child,
      ],
    );
  }
}

class _HaloPainter extends CustomPainter {
  _HaloPainter({
    required this.glows,
    required this.fade,
    required this.maxAlpha,
  });

  final List<Glow> glows;
  final double fade;
  final double maxAlpha;

  @override
  void paint(Canvas canvas, Size size) {
    if (glows.isEmpty || fade == 0) return;
    final radius = math.max(size.width * 1.1, size.height * 0.6);
    for (var i = 0; i < glows.length; i++) {
      final g = glows[i];
      // Les halos se répartissent le long du plafond.
      final x = glows.length == 1
          ? size.width / 2
          : size.width * (0.15 + 0.7 * i / (glows.length - 1));
      final center = Offset(x, -radius * 0.25);
      final alpha = maxAlpha * g.strength * fade / math.sqrt(glows.length);
      final paint = Paint()
        ..shader = RadialGradient(
          colors: [
            g.color.withValues(alpha: alpha),
            g.color.withValues(alpha: alpha * 0.35),
            g.color.withValues(alpha: 0),
          ],
          stops: const [0, 0.45, 1],
        ).createShader(Rect.fromCircle(center: center, radius: radius));
      canvas.drawCircle(center, radius, paint);
    }
  }

  @override
  bool shouldRepaint(_HaloPainter old) =>
      old.fade != fade ||
      old.maxAlpha != maxAlpha ||
      old.glows.length != glows.length ||
      Iterable.generate(glows.length).any((i) => old.glows[i] != glows[i]);
}
