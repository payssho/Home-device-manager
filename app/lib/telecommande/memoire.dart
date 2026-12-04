import 'package:shared_preferences/shared_preferences.dart';

/// Garde l'adresse du dernier écran Veilleuse et le jeton d'appairage sur le téléphone.
class MemoireTelecommande {
  MemoireTelecommande(this._prefs);

  static const _cleHote = 'telecommande.hote';
  static const _cleJeton = 'telecommande.jeton';

  final SharedPreferencesAsync _prefs;

  Future<({String? hote, String? jeton})> lire() async => (
    hote: await _prefs.getString(_cleHote),
    jeton: await _prefs.getString(_cleJeton),
  );

  Future<void> ecrire({required String hote, String? jeton}) async {
    await _prefs.setString(_cleHote, hote);
    if (jeton != null) await _prefs.setString(_cleJeton, jeton);
  }

  Future<void> oublier() async {
    await _prefs.remove(_cleHote);
    await _prefs.remove(_cleJeton);
  }
}
