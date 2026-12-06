import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_device_manager/telecommande/decouverte.dart';
import 'package:home_device_manager/telecommande/client.dart';
import 'package:home_device_manager/ui/telecommande_screen.dart';
import 'package:home_device_manager/ui/theme.dart';

import '../fakes.dart';

/// Client factice : l'état se pilote depuis le test, les commandes sont
/// retenues.
class ClientFactice extends ClientTelecommande {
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
        chercheurEcransProvider.overrideWithValue(
          () async => const [
            EcranTrouve(nom: 'Veilleuse', hote: '192.168.1.42'),
          ],
        ),
      ],
      child: MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: const TelecommandeScreen(),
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
    expect(find.text('Code affiché à l’écran'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('code')), '4821');
    await tester.pumpAndSettle();
    expect(client.commandes, ['code 4821']);
    expect(find.byKey(const Key('pave-tactile')), findsOneWidget);
  });

  testWidgets('pavé tactile, rail de défilement et touches du bas', (
    tester,
  ) async {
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

  testWidgets('une touche qui bouge un peu clique quand même', (tester) async {
    final client = await ouvrir(tester);
    client.passer(EtatLiaison.connecte);
    await tester.pumpAndSettle();
    final centre = tester.getCenter(find.byKey(const Key('pave-tactile')));
    // 20 px : trop pour un « toucher » de Flutter, trop peu pour un glissé.
    final doigt = await tester.startGesture(centre);
    await doigt.moveBy(const Offset(20, 0));
    await tester.pump(const Duration(milliseconds: 40));
    await doigt.up();
    await tester.pump(const Duration(milliseconds: 50));
    expect(client.commandes.last, 'clic');
  });

  testWidgets('un glissé ne clique pas', (tester) async {
    final client = await ouvrir(tester);
    client.passer(EtatLiaison.connecte);
    await tester.pumpAndSettle();
    await tester.drag(
      find.byKey(const Key('pave-tactile')),
      const Offset(120, 0),
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(client.commandes, isNot(contains('clic')));
    expect(client.commandes, contains('souris'));
  });

  testWidgets('le mode Croix montre la croix et OK', (tester) async {
    final client = await ouvrir(tester);
    client.passer(EtatLiaison.connecte);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Croix'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pave-tactile')), findsNothing);
    await tester.tap(find.byTooltip('Haut'));
    await tester.tap(find.text('OK'));
    await tester.pump();
    expect(client.commandes, ['touche haut', 'touche ok']);
  });

  testWidgets('le rail défile quand on y glisse le doigt', (tester) async {
    final client = await ouvrir(tester);
    client.passer(EtatLiaison.connecte);
    await tester.pumpAndSettle();
    await tester.drag(
      find.byKey(const Key('rail-defilement')),
      const Offset(0, -120),
    );
    await tester.pump();
    expect(client.commandes, contains('defiler bas'));
  });

  testWidgets('un code faux vide les cases et le dit', (tester) async {
    final client = await ouvrir(tester);
    client.passer(EtatLiaison.mauvaisCode);
    await tester.pumpAndSettle();
    expect(find.text('Code faux'), findsOneWidget);
  });

  testWidgets('aucun écran trouvé : on peut chercher ou saisir l’adresse', (
    tester,
  ) async {
    await tester.runAsync(() => seedDevices(const []));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          telecommandeProvider.overrideWithValue(ClientFactice.new),
          chercheurEcransProvider.overrideWithValue(() async => const []),
        ],
        child: MaterialApp(
          theme: buildTheme(Brightness.dark),
          home: const TelecommandeScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Aucun écran trouvé'), findsOneWidget);
    expect(find.text('Chercher'), findsOneWidget);
    expect(find.text('Saisir l’adresse'), findsOneWidget);
  });

  testWidgets('la télécommande tient sur un petit écran en police agrandie', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final client = await ouvrir(tester);
    expect(tester.takeException(), isNull);
    client.passer(EtatLiaison.connecte);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('Croix'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
