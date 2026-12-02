import 'package:flutter_test/flutter_test.dart';
import 'package:home_device_manager/core/device.dart';
import 'package:home_device_manager/projecteur/telecommande_client.dart';

import 'faux_projecteur.dart';

/// Attend que le client atteigne [etat].
Future<void> attendre(TelecommandeProjecteur c, EtatLiaison etat) async {
  if (c.etat == etat) return;
  await c.etats
      .firstWhere((e) => e == etat)
      .timeout(const Duration(seconds: 2));
}

/// Attend que le faux projecteur ait reçu [n] messages.
Future<void> recus(FauxProjecteur p, int n) async {
  for (var i = 0; i < 100 && p.recus.length < n; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

void main() {
  late FauxProjecteur projecteur;
  late TelecommandeProjecteur client;

  setUp(() async {
    projecteur = await FauxProjecteur.demarrer();
    client = TelecommandeProjecteur(port: projecteur.port);
  });

  tearDown(() async {
    await client.dispose();
    await projecteur.fermer();
  });

  Future<void> appairer() async {
    await client.connecter('127.0.0.1');
    await attendre(client, EtatLiaison.codeDemande);
    client.donnerCode('4821');
    await attendre(client, EtatLiaison.connecte);
  }

  test('premier contact : code demandé, faux code, bon code, jeton', () async {
    await client.connecter('127.0.0.1');
    await attendre(client, EtatLiaison.codeDemande);
    client.donnerCode('0000');
    await attendre(client, EtatLiaison.mauvaisCode);
    client.donnerCode('4821');
    await attendre(client, EtatLiaison.connecte);
    expect(client.jeton, hasLength(32));
    expect(client.nomProjecteur, 'Projecteur test');
  });

  test('avec le jeton gardé, plus de code', () async {
    await appairer();
    final jeton = client.jeton;
    await client.fermer();
    await client.connecter('127.0.0.1', jeton: jeton);
    await attendre(client, EtatLiaison.connecte);
    expect(projecteur.recus.last, {
      't': 'bonjour',
      'nom': 'Téléphone',
      'jeton': jeton,
    });
  });

  test('cinq faux codes : refusé', () async {
    await client.connecter('127.0.0.1');
    await attendre(client, EtatLiaison.codeDemande);
    for (var i = 0; i < 5; i++) {
      client.donnerCode('000$i');
    }
    await attendre(client, EtatLiaison.refuse);
  });

  test('rien ne part avant l\'appairage', () async {
    await client.connecter('127.0.0.1');
    await attendre(client, EtatLiaison.codeDemande);
    client.clic();
    client.touche(Touche.retour);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(projecteur.recus.map((m) => m['t']), ['bonjour']);
  });

  test('commandes : pointeur, défilement, touches', () async {
    await appairer();
    final avant = projecteur.recus.length;
    client.souris(12.345, -3.21);
    client.clic();
    client.defiler(Sens.bas);
    client.touche(Touche.volumePlus);
    await recus(projecteur, avant + 4);
    expect(projecteur.recus.sublist(avant), [
      {'t': 'souris', 'dx': 12.3, 'dy': -3.2},
      {'t': 'clic'},
      {'t': 'defiler', 'sens': 'bas', 'force': 1},
      {'t': 'touche', 'nom': 'volume+'},
    ]);
  });

  test('applis rangées par nom, lancement, texte, lampes', () async {
    await appairer();
    final applis = await client.applis();
    expect(applis.map((a) => a.nom), ['Netflix', 'Twitch']);
    expect(await client.lancer('tv.twitch.android.app'), isTrue);
    expect(await client.ecrire('dune'), isTrue);
    const ruban = Device(
      protocol: DeviceProtocol.istrip,
      address: 'AA:BB',
      name: 'Ruban',
    );
    expect(await client.envoyerLampes([ruban]), isTrue);
    expect(projecteur.recus.last, {
      't': 'lampes',
      'liste': [ruban.toJson()],
    });
  });

  test('après fermeture, les demandes échouent', () async {
    await appairer();
    await client.fermer();
    expect(client.etat, EtatLiaison.deconnecte);
    await expectLater(client.applis(), throwsA(anything));
  });
}
