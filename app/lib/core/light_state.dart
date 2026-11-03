/// Un effet lumineux intégré à l'appareil (fondu, respiration, scène WiZ…).
class LightEffect {
  const LightEffect(this.id, this.name);

  /// Identifiant envoyé à l'appareil.
  final int id;

  final String name;

  @override
  bool operator ==(Object other) =>
      other is LightEffect && other.id == id && other.name == name;

  @override
  int get hashCode => Object.hash(id, name);
}

/// Couleur RGB indépendante de Flutter, pour garder les drivers testables
/// en Dart pur.
class Rgb {
  const Rgb(this.r, this.g, this.b)
    : assert(r >= 0 && r <= 255),
      assert(g >= 0 && g <= 255),
      assert(b >= 0 && b <= 255);

  static const white = Rgb(255, 255, 255);

  final int r;
  final int g;
  final int b;

  @override
  bool operator ==(Object other) =>
      other is Rgb && other.r == r && other.g == g && other.b == b;

  @override
  int get hashCode => Object.hash(r, g, b);

  @override
  String toString() => 'Rgb($r, $g, $b)';
}

/// État complet d'une lumière. Les drivers appliquent toujours un état entier,
/// ce qui rend les envois idempotents et simples à fusionner.
class LightState {
  const LightState({
    this.on = true,
    this.color = Rgb.white,
    this.brightness = 100,
    this.effect,
    this.speed = 50,
    this.whiteTemperature,
  }) : assert(brightness >= 0 && brightness <= 100),
       assert(speed >= 0 && speed <= 100);

  final bool on;
  final Rgb color;

  /// Luminosité de 0 à 100.
  final int brightness;

  /// Effet actif, ou `null` pour une couleur fixe.
  final LightEffect? effect;

  /// Vitesse de l'effet de 0 à 100.
  final int speed;

  /// Blanc réglé en température (Kelvin) au lieu d'une couleur RGB, pour les
  /// ampoules qui le gèrent (WiZ). `null` = la couleur [color] s'applique.
  final int? whiteTemperature;

  LightState copyWith({
    bool? on,
    Rgb? color,
    int? brightness,
    LightEffect? Function()? effect,
    int? speed,
    int? Function()? whiteTemperature,
  }) => LightState(
    on: on ?? this.on,
    color: color ?? this.color,
    brightness: brightness ?? this.brightness,
    effect: effect != null ? effect() : this.effect,
    speed: speed ?? this.speed,
    whiteTemperature: whiteTemperature != null
        ? whiteTemperature()
        : this.whiteTemperature,
  );

  @override
  bool operator ==(Object other) =>
      other is LightState &&
      other.on == on &&
      other.color == color &&
      other.brightness == brightness &&
      other.effect == effect &&
      other.speed == speed &&
      other.whiteTemperature == whiteTemperature;

  @override
  int get hashCode =>
      Object.hash(on, color, brightness, effect, speed, whiteTemperature);

  @override
  String toString() =>
      'LightState(on: $on, color: $color, brightness: $brightness, '
      'effect: ${effect?.name}, speed: $speed, '
      'whiteTemperature: $whiteTemperature)';
}
