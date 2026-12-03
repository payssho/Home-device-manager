import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_device_manager/projecteur/decouverte.dart';
import 'package:home_device_manager/projecteur/telecommande_client.dart';
import 'package:home_device_manager/ui/projecteur_screen.dart';
import 'package:home_device_manager/ui/theme.dart';

import '../fakes.dart';

/// Client factice : l'état se pilote depuis le test, les commandes sont
/// retenues.
class ClientFactice extends TelecommandeProjecteur {
  final _flux = StreamController<EtatLiaison>.broadcast();
  EtatLiaison _actuel = EtatLiaison.deconnecte;
  final commandes = <String>[];
  String? hote;

  void passer(EtatLiaison e) {
    _actuel = e;
    _flux.add(e);
  }

  @override
  Stream<EtatLiaison> get etats => _flux.stream;

  @override
  EtatLiaison get etat => _actuel;

  @override
  String? get jeton => 'jeton';

  @override
  Future<void> connecter(String hote, {String? jeton}) async {
    this.hote = hote;
    passer(EtatLiaison.codeDemande);
  }

  @override
  void donnerCode(String code) {
    commandes.add('code $code');
    passer(EtatLiaison.connecte);
  }

  @override
  void souris(double dx, double dy) => commandes.add('souris');

  @override
  void clic() => commandes.add('clic');

  @override
  void defiler(Sens sens, {double force = 1}) =>
      commandes.add('defiler ${sens.name}');

  @override
  void touche(Touche t) => commandes.add('touche ${t.code}');

  @override
  Future<void> fermer() async {}

  @override
  Future<void> dispose() async => _flux.close();
}

Future<ClientFactice> ouvrir(WidgetTester tester) async {
  await tester.runAsync(() => seedDevices(const []));
  final client = ClientFactice();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        telecommandeProvider.overrideWithValue(() => client),
        chercheurProjecteursProvider.overrideWithValue(
          () async => const [
            ProjecteurTrouve(nom: 'Veilleuse', hote: '192.168.1.42'),
          ],
        ),
      ],
      child: MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: const ProjecteurScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return client;
}

void main() {
  testWidgets('trouve le projecteur, demande le code puis se connecte', (
    tester,
  ) async {
    final client = await ouvrir(tester);
    expect(client.hote, '192.168.1.42');
    expect(find.text('Code du projecteur'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '4821');
    await tester.pumpAndSettle();
    expect(client.commandes, ['code 4821']);
    expect(find.text('Souris'), findsOneWidget);
  });

  testWidgets('pavé tactile, défilement et barre du bas', (tester) async {
    final client = await ouvrir(tester);
    client.passer(EtatLiaison.connecte);
    await tester.pumpAndSettle();

    await tester.drag(
      find.byKey(const Key('pave-tactile')),
      const Offset(40, 0),
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(client.commandes, contains('souris'));

    await tester.tap(find.byKey(const Key('pave-tactile')));
    await tester.tap(find.byTooltip('Défiler vers le bas'));
    await tester.tap(find.byTooltip('Retour'));
    await tester.pump();
    expect(
      client.commandes,
      containsAllInOrder(['clic', 'defiler bas', 'touche retour']),
    );
  });

  testWidgets('deux doigts défilent sur le côté, une touche à deux revient', (
    tester,
  ) async {
    final client = await ouvrir(tester);
    client.passer(EtatLiaison.connecte);
    await tester.pumpAndSettle();
    final centre = tester.getCenter(find.byKey(const Key('pave-tactile')));

    // Deux doigts qui glissent vers la gauche : la rangée défile vers la droite.
    final a = await tester.startGesture(centre);
    final b = await tester.startGesture(centre + const Offset(40, 0));
    for (var i = 0; i < 8; i++) {
      await a.moveBy(const Offset(-12, 0));
      await b.moveBy(const Offset(-12, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await a.up();
    await b.up();
    await tester.pump();
    expect(client.commandes, contains('defiler droite'));

    // Deux doigts posés puis levés sans bouger : Retour.
    final c = await tester.startGesture(centre);
    final d = await tester.startGesture(centre + const Offset(40, 0));
    await tester.pump(const Duration(milliseconds: 60));
    await c.up();
    await d.up();
    await tester.pump();
    expect(client.commandes.last, 'touche retour');
  });

  testWidgets('le mode Croix montre la croix et OK', (tester) async {
    final client = await ouvrir(tester);
    client.passer(EtatLiaison.connecte);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Croix'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pave-tactile')), findsNothing);
    await tester.tap(find.byTooltip('Haut'));
    await tester.tap(find.text('OK'));
    await tester.pump();
    expect(client.commandes, ['touche haut', 'touche ok']);
  });
}
