import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_device_manager/core/device.dart';
import 'package:home_device_manager/main.dart';
import 'package:home_device_manager/state/providers.dart';
import 'package:home_device_manager/ui/widgets/dimmer.dart';

import '../fakes.dart';

const lamp = Device(
  protocol: DeviceProtocol.istrip,
  address: 'AA:BB',
  name: 'Lampe salon',
);

Future<FakeDriver> pumpApp(WidgetTester tester, List<Device> devices) async {
  await tester.runAsync(() => seedDevices(devices));
  final driver = FakeDriver();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [driverFactoryProvider.overrideWithValue((_) => driver)],
      child: const HomeDeviceManagerApp(),
    ),
  );
  await tester.pumpAndSettle();
  return driver;
}

void main() {
  testWidgets('accueil vide propose d\'ajouter un appareil', (tester) async {
    await pumpApp(tester, []);
    expect(find.text('Aucune lumière'), findsOneWidget);
    expect(find.text('Ajouter une lumière'), findsOneWidget);
    // La télécommande reste sous le pouce, même sans lumière.
    expect(find.text('Télécommande'), findsOneWidget);
    expect(find.byTooltip('Tout éteindre'), findsNothing);
  });

  testWidgets('la carte allume et éteint la lampe', (tester) async {
    final driver = await pumpApp(tester, [lamp]);
    expect(find.text('Lampe salon'), findsOneWidget);
    expect(find.text('Allumée à 40 %'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Éteindre Lampe salon'));
    await tester.pumpAndSettle();
    expect(driver.applied.last.on, isFalse);
    expect(find.text('Éteinte'), findsOneWidget);
  });

  testWidgets('« Tout éteindre » éteint chaque lumière allumée', (
    tester,
  ) async {
    final driver = await pumpApp(tester, [lamp]);
    await tester.tap(find.byTooltip('Tout éteindre'));
    await tester.pumpAndSettle();
    expect(driver.applied.last.on, isFalse);
  });

  testWidgets('le variateur règle la luminosité', (tester) async {
    final driver = await pumpApp(tester, [lamp]);
    await tester.tap(find.text('Lampe salon'));
    await tester.pumpAndSettle();
    expect(find.text('40 %'), findsOneWidget);

    final dimmer = find.byType(Dimmer);
    await tester.drag(dimmer, const Offset(0, -2000));
    await tester.pumpAndSettle();
    expect(driver.applied.last.brightness, 100);
    expect(find.text('100 %'), findsOneWidget);
  });

  testWidgets('l\'accueil tient sur un petit écran en police agrandie', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await pumpApp(tester, [lamp]);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Lampe salon'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('l\'écran lumière applique un effet', (tester) async {
    final driver = await pumpApp(tester, [lamp]);
    await tester.tap(find.text('Lampe salon'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Effets'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fondu'));
    await tester.pumpAndSettle();
    expect(driver.applied.last.effect?.name, 'Fondu');
    expect(find.text('Vitesse'), findsOneWidget);
  });
}
