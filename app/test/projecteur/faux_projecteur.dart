import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Faux serveur de télécommande, qui suit le protocole du lanceur Veilleuse
/// (Smart-TV-config, ADR 0027, `Serveur.kt`) : appairage par code, puis
/// commandes JSON, une par ligne.
class FauxProjecteur {
  FauxProjecteur._(this._serveur) {
    _serveur.listen(_servir);
  }

  static Future<FauxProjecteur> demarrer() async => FauxProjecteur._(
    await ServerSocket.bind(InternetAddress.loopbackIPv4, 0),
  );

  final ServerSocket _serveur;
  final recus = <Map<String, dynamic>>[];
  final jetons = <String>{};
  String code = '4821';
  var _n = 0;

  int get port => _serveur.port;

  Future<void> fermer() => _serveur.close();

  Future<void> _servir(Socket s) async {
    void envoyer(Map<String, dynamic> m) =>
        s.add(utf8.encode('${jsonEncode(m)}\n'));
    var appaire = false;
    var essais = 0;
    await for (final ligne
        in s
            .cast<List<int>>()
            .transform(utf8.decoder)
            .transform(const LineSplitter())) {
      final m = (jsonDecode(ligne) as Map).cast<String, dynamic>();
      recus.add(m);
      if (!appaire) {
        if (m['t'] == 'bonjour') {
          if (jetons.contains(m['jeton'])) {
            appaire = true;
            envoyer({'t': 'ok', 'jeton': m['jeton'], 'nom': 'Projecteur test'});
          } else {
            envoyer({'t': 'code'});
          }
        } else if (m['t'] == 'code') {
          if (m['code'] == code) {
            appaire = true;
            final j = 'j${_n++}'.padRight(32, '0');
            jetons.add(j);
            envoyer({'t': 'ok', 'jeton': j, 'nom': 'Projecteur test'});
          } else if (++essais >= 5) {
            envoyer({'t': 'refus'});
            await s.close();
            return;
          } else {
            envoyer({'t': 'mauvais-code'});
          }
        }
        continue;
      }
      switch (m['t']) {
        case 'ping':
          envoyer({'t': 'pong'});
        case 'applis':
          envoyer({
            't': 'applis',
            'liste': [
              {'paquet': 'tv.twitch.android.app', 'nom': 'Twitch'},
              {'paquet': 'com.netflix.mediaclient', 'nom': 'Netflix'},
            ],
          });
        case 'lancer' || 'texte' || 'lampes':
          envoyer({'t': m['t'], 'ok': true});
      }
    }
  }
}
