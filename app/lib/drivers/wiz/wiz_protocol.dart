import '../../core/light_state.dart';

/// Protocole local des ampoules WiZ : messages JSON en UDP sur le port 38899,
/// sans cloud ni compte.
abstract final class WizProtocol {
  static const port = 38899;

  /// WiZ refuse une luminosité inférieure à 10 %.
  static const minDimming = 10;

  /// Vitesse des scènes dynamiques, de 10 à 200 côté WiZ.
  static const minSpeed = 10;
  static const maxSpeed = 200;

  static const scenes = [
    LightEffect(1, 'Océan'),
    LightEffect(2, 'Romance'),
    LightEffect(3, 'Coucher de soleil'),
    LightEffect(4, 'Fête'),
    LightEffect(5, 'Feu de cheminée'),
    LightEffect(6, 'Cosy'),
    LightEffect(7, 'Forêt'),
    LightEffect(8, 'Pastel'),
    LightEffect(9, 'Réveil'),
    LightEffect(10, 'Coucher'),
    LightEffect(11, 'Blanc chaud'),
    LightEffect(12, 'Lumière du jour'),
    LightEffect(13, 'Blanc froid'),
    LightEffect(14, 'Veilleuse'),
    LightEffect(15, 'Concentration'),
    LightEffect(16, 'Détente'),
    LightEffect(17, 'Vraies couleurs'),
    LightEffect(18, 'Soirée télé'),
    LightEffect(19, 'Plantes'),
    LightEffect(20, 'Printemps'),
    LightEffect(21, 'Été'),
    LightEffect(22, 'Automne'),
    LightEffect(23, 'Plongée'),
    LightEffect(24, 'Jungle'),
    LightEffect(25, 'Mojito'),
    LightEffect(26, 'Club'),
    LightEffect(27, 'Noël'),
    LightEffect(28, 'Halloween'),
    LightEffect(29, 'Bougie'),
    LightEffect(30, 'Blanc doré'),
    LightEffect(31, 'Pulsation'),
    LightEffect(32, 'Steampunk'),
  ];

  static Map<String, dynamic> getPilot() => {
    'method': 'getPilot',
    'params': <String, dynamic>{},
  };

  static Map<String, dynamic> setPilot(LightState state) {
    if (!state.on) {
      return {
        'method': 'setPilot',
        'params': {'state': false},
      };
    }
    final params = <String, dynamic>{
      'state': true,
      'dimming': state.brightness.clamp(minDimming, 100),
    };
    final effect = state.effect;
    if (effect != null) {
      params['sceneId'] = effect.id;
      params['speed'] =
          minSpeed + (state.speed * (maxSpeed - minSpeed) / 100).round();
    } else if (state.whiteTemperature case final temp?) {
      params['temp'] = temp;
    } else {
      params['r'] = state.color.r;
      params['g'] = state.color.g;
      params['b'] = state.color.b;
    }
    return {'method': 'setPilot', 'params': params};
  }

  /// Convertit le `result` d'une réponse `getPilot` en état.
  static LightState parsePilot(Map<String, dynamic> result) {
    final sceneId = result['sceneId'] as int? ?? 0;
    // Une scène absente de la liste est gardée telle quelle, pour ne pas
    // sortir l'ampoule de son mode au prochain envoi.
    final effect = sceneId == 0
        ? null
        : scenes.where((s) => s.id == sceneId).firstOrNull ??
              LightEffect(sceneId, 'Scène $sceneId');
    final r = result['r'] as int?;
    final g = result['g'] as int?;
    final b = result['b'] as int?;
    final rawSpeed = result['speed'] as int?;
    return LightState(
      on: result['state'] as bool? ?? false,
      color: (r != null && g != null && b != null)
          ? Rgb(r.clamp(0, 255), g.clamp(0, 255), b.clamp(0, 255))
          : Rgb.white,
      brightness: (result['dimming'] as int? ?? 100).clamp(0, 100),
      effect: effect,
      whiteTemperature: r == null ? result['temp'] as int? : null,
      speed: rawSpeed == null
          ? 50
          : ((rawSpeed - minSpeed) * 100 / (maxSpeed - minSpeed)).round().clamp(
              0,
              100,
            ),
    );
  }
}
