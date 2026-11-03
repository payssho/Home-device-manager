import 'package:flutter/material.dart';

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

/// Couleur à afficher pour une lumière : sa couleur fixe, ou un dégradé
/// neutre chaud pour un effet.
Color displayColor(LightState light) =>
    light.effect != null ? const Color(0xFFFFB74D) : light.color.toColor();
