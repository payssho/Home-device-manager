import '../core/light_state.dart';

/// Contrat commun à toutes les lumières, quel que soit le protocole.
abstract class LightDriver {
  /// Effets intégrés proposés par l'appareil.
  List<LightEffect> get effects;

  /// États signalés par l'appareil lui-même (notifications BLE…).
  Stream<LightState> get reportedStates;

  /// Ouvre la connexion. Sans effet si elle est déjà ouverte.
  Future<void> connect();

  /// Lit l'état actuel, ou `null` si l'appareil ne sait pas le donner.
  Future<LightState?> readState();

  /// Applique un état complet.
  Future<void> apply(LightState state);

  /// Ferme la connexion et libère les ressources.
  Future<void> dispose();
}

/// Erreur d'un appareil, avec un message affichable tel quel.
class LightDriverException implements Exception {
  LightDriverException(this.message);

  final String message;

  @override
  String toString() => message;
}
