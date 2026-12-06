import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../core/device.dart';

/// Où en est la liaison avec l'écran Veilleuse.
enum EtatLiaison {
  deconnecte,
  connexion,

  /// L'écran affiche un code : il faut le saisir ([ClientTelecommande.donnerCode]).
  codeDemande,

  /// Le code saisi est faux ; on peut réessayer.
  mauvaisCode,
  connecte,

  /// Trop d'erreurs de code, ou connexion impossible.
  refuse,
}

/// Une appli de l'écran, lançable depuis le téléphone.
class AppliEcran {
  const AppliEcran({required this.paquet, required this.nom});

  final String paquet;
  final String nom;
}

/// Sens du défilement : « bas » montre ce qui est plus bas (le doigt monte).
enum Sens { haut, bas, gauche, droite }

/// Touches envoyées à l'écran, avec leur nom dans le protocole.
enum Touche {
  haut('haut'),
  bas('bas'),
  gauche('gauche'),
  droite('droite'),
  ok('ok'),
  retour('retour'),
  accueil('accueil'),
  recents('recents'),
  lecture('lecture'),
  suivant('suivant'),
  precedent('precedent'),
  avance('avance'),
  recul('recul'),
  volumePlus('volume+'),
  volumeMoins('volume-'),
  muet('muet');

  const Touche(this.code);
  final String code;
}

/// Client du serveur de télécommande des écrans Veilleuse : le lanceur du
/// projecteur aujourd'hui, la box télé demain (ADR 0027 et 0028) : TCP, un
/// objet JSON par ligne. Le serveur de référence est `Serveur.kt` du lanceur.
///
/// Premier contact : l'écran affiche un code à 4 chiffres, on le
/// renvoie et on reçoit un jeton, à garder ([jeton]) pour les fois
/// suivantes.
class ClientTelecommande {
  ClientTelecommande({
    this.port = portParDefaut,
    this.delaiPing = const Duration(seconds: 30),
    this.nomTelephone = 'Téléphone',
  });

  static const portParDefaut = 8765;

  final int port;
  final Duration delaiPing;
  final String nomTelephone;

  final _etats = StreamController<EtatLiaison>.broadcast();
  final _attentes = <String, Completer<Map<String, dynamic>>>{};
  Socket? _socket;
  StreamSubscription<String>? _lignes;
  Timer? _ping;
  EtatLiaison _etat = EtatLiaison.deconnecte;
  String? _jeton;
  String? _nomEcran;

  Stream<EtatLiaison> get etats => _etats.stream;
  EtatLiaison get etat => _etat;

  /// Jeton reçu à l'appairage ; à garder pour se reconnecter sans code.
  String? get jeton => _jeton;
  String? get nomEcran => _nomEcran;

  /// Se connecte à [hote]. Avec un [jeton] connu, aucun code n'est demandé.
  Future<void> connecter(String hote, {String? jeton}) async {
    await fermer();
    _jeton = jeton;
    _changer(EtatLiaison.connexion);
    try {
      final s = await Socket.connect(
        hote,
        port,
        timeout: const Duration(seconds: 4),
      );
      s.setOption(SocketOption.tcpNoDelay, true);
      _socket = s;
      // Une écriture sur une liaison coupée (Wi‑Fi perdu, téléphone en
      // veille) échoue ici : sans cela, l'erreur restait muette et l'écran
      // affichait « connecté » alors que plus rien ne partait.
      unawaited(s.done.then((_) {}, onError: (_) => _perdu(s)));
      _lignes = s
          .cast<List<int>>()
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(
            _recevoir,
            onDone: () => _perdu(s),
            onError: (_) => _perdu(s),
          );
      _envoyer({'t': 'bonjour', 'nom': nomTelephone, 'jeton': ?jeton});
    } on Object {
      _changer(EtatLiaison.refuse);
      rethrow;
    }
  }

  /// Renvoie le code affiché sur l'écran.
  void donnerCode(String code) => _envoyer({'t': 'code', 'code': code});

  void souris(double dx, double dy) =>
      _commande({'t': 'souris', 'dx': _arrondi(dx), 'dy': _arrondi(dy)});

  void clic() => _commande({'t': 'clic'});

  void defiler(Sens sens, {double force = 1}) =>
      _commande({'t': 'defiler', 'sens': sens.name, 'force': force});

  void touche(Touche t) => _commande({'t': 'touche', 'nom': t.code});

  Future<bool> ecrire(String texte) async =>
      (await _demande({'t': 'texte', 'valeur': texte}, 'texte'))['ok'] == true;

  Future<bool> lancer(String paquet) async =>
      (await _demande({'t': 'lancer', 'paquet': paquet}, 'lancer'))['ok'] ==
      true;

  Future<List<AppliEcran>> applis() async {
    final r = await _demande({'t': 'applis'}, 'applis');
    return [
      for (final a in (r['liste'] as List? ?? const []).cast<Map>())
        AppliEcran(
          paquet: a['paquet'] as String,
          nom: a['nom'] as String? ?? a['paquet'] as String,
        ),
    ]..sort((a, b) => a.nom.toLowerCase().compareTo(b.nom.toLowerCase()));
  }

  /// Donne au projecteur les lampes du téléphone (le ruban iStrip+ surtout,
  /// que le projecteur ne sait pas trouver seul).
  Future<bool> envoyerLampes(List<Device> lampes) async =>
      (await _demande({
        't': 'lampes',
        'liste': [for (final d in lampes) d.toJson()],
      }, 'lampes'))['ok'] ==
      true;

  /// Vérifie que l'écran répond encore (au retour dans l'app : Android a pu
  /// couper la liaison sans prévenir). Faux, et la liaison est fermée, s'il
  /// ne répond pas à temps : il faut alors se reconnecter.
  Future<bool> verifier({Duration delai = const Duration(seconds: 2)}) async {
    if (_etat != EtatLiaison.connecte) return false;
    try {
      await _demande({'t': 'ping'}, 'pong', delai: delai);
      return true;
    } on Object {
      await fermer();
      return false;
    }
  }

  Future<void> fermer() async {
    _ping?.cancel();
    _ping = null;
    await _lignes?.cancel();
    _lignes = null;
    final s = _socket;
    _socket = null;
    if (s != null) {
      try {
        await s.close();
      } on Object {
        // Déjà fermée.
      }
      s.destroy();
    }
    _echouerAttentes();
    if (_etat != EtatLiaison.refuse) _changer(EtatLiaison.deconnecte);
  }

  Future<void> dispose() async {
    await fermer();
    await _etats.close();
  }

  void _recevoir(String ligne) {
    final Map<String, dynamic> m;
    try {
      m = (jsonDecode(ligne) as Map).cast<String, dynamic>();
    } on Object {
      return;
    }
    switch (m['t']) {
      case 'code':
        _changer(EtatLiaison.codeDemande);
      case 'mauvais-code':
        _changer(EtatLiaison.mauvaisCode);
      case 'refus':
        _changer(EtatLiaison.refuse);
      case 'ok':
        _jeton = m['jeton'] as String?;
        _nomEcran = m['nom'] as String?;
        _changer(EtatLiaison.connecte);
        _ping?.cancel();
        _ping = Timer.periodic(delaiPing, (_) => _commande({'t': 'ping'}));
      case final String type:
        _attentes.remove(type)?.complete(m);
    }
  }

  void _perdu(Socket s) {
    // Une ancienne liaison qui se ferme après une reconnexion ne compte pas.
    if (!identical(s, _socket)) return;
    _ping?.cancel();
    _socket = null;
    _echouerAttentes();
    if (_etat != EtatLiaison.refuse) _changer(EtatLiaison.deconnecte);
  }

  void _echouerAttentes() {
    for (final c in _attentes.values) {
      if (!c.isCompleted) c.completeError(const SocketException('déconnecté'));
    }
    _attentes.clear();
  }

  void _commande(Map<String, dynamic> m) {
    if (_etat == EtatLiaison.connecte) _envoyer(m);
  }

  Future<Map<String, dynamic>> _demande(
    Map<String, dynamic> m,
    String type, {
    Duration delai = const Duration(seconds: 5),
  }) {
    if (_etat != EtatLiaison.connecte) {
      return Future.error(const SocketException('pas connecté'));
    }
    final c = _attentes[type] ??= Completer();
    _envoyer(m);
    return c.future.timeout(
      delai,
      onTimeout: () {
        if (identical(_attentes[type], c)) _attentes.remove(type);
        throw TimeoutException('pas de réponse', delai);
      },
    );
  }

  void _envoyer(Map<String, dynamic> m) {
    final s = _socket;
    if (s == null) return;
    try {
      s.add(utf8.encode('${jsonEncode(m)}\n'));
    } on Object {
      // Liaison déjà fermée de l'autre côté.
      _perdu(s);
    }
  }

  void _changer(EtatLiaison e) {
    _etat = e;
    if (!_etats.isClosed) _etats.add(e);
  }

  static double _arrondi(double v) => (v * 10).roundToDouble() / 10;
}
