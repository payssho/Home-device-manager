import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/light_state.dart';

extension RgbColor on Rgb {
  Color toColor() => Color.fromARGB(255, r, g, b);
}

extension ColorRgb on Color {
  Rgb toRgb() => Rgb(
    (r * 255).round().clamp(0, 255),
    (g * 255).round().clamp(0, 255),
    (b * 255).round().clamp(0, 255),
  );
}

/// Couleur à afficher pour une lumière : sa couleur fixe, son blanc réglé en
/// Kelvin, ou un ambre chaud pour un effet.
Color displayColor(LightState light) {
  if (light.effect != null) return const Color(0xFFFFB45E);
  final kelvin = light.whiteTemperature;
  if (kelvin != null) return kelvinColor(kelvin);
  return light.color.toColor();
}

/// Approximation de la couleur d'un blanc de [kelvin] (Tanner Helland).
Color kelvinColor(int kelvin) {
  final t = kelvin.clamp(1000, 40000) / 100;
  double r, g, b;
  if (t <= 66) {
    r = 255;
    g = 99.4708025861 * math.log(t) - 161.1195681661;
    b = t <= 19 ? 0 : 138.5177312231 * math.log(t - 10) - 305.0447927307;
  } else {
    r = 329.698727446 * math.pow(t - 60, -0.1332047592);
    g = 288.1221695283 * math.pow(t - 60, -0.0755148492);
    b = 255;
  }
  int c(double v) => v.round().clamp(0, 255);
  return Color.fromARGB(255, c(r), c(g), c(b));
}

/// Texte lisible posé sur [color].
Color inkOn(Color color) =>
    color.computeLuminance() > 0.4 ? const Color(0xFF141824) : Colors.white;
