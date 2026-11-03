import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_device_manager/core/device.dart';
import 'package:home_device_manager/data/device_repository.dart';
import 'package:home_device_manager/main.dart';
import 'package:home_device_manager/state/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../fakes.dart';

const lamp = Device(
  protocol: DeviceProtocol.istrip,
  address: 'AA:BB',
  name: 'Lampe salon',
);

Future<FakeDriver> pumpApp(WidgetTester tester, List<Device> devices) async {
  SharedPreferencesAsyncPlatform.instance =
      InMemorySharedPreferencesAsync.empty();
  await tester.runAsync(
    () => DeviceRepository(SharedPreferencesAsync()).save(devices),
  );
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
    expect(find.text('Aucun appareil'), findsOneWidget);
    expect(find.text('Ajouter un appareil'), findsOneWidget);
  });

  testWidgets('la carte allume et éteint la lampe', (tester) async {
    final driver = await pumpApp(tester, [lamp]);
    expect(find.text('Lampe salon'), findsOneWidget);
    expect(find.text('Allumée · 40 %'), findsOneWidget);

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(driver.applied.last.on, isFalse);
    expect(find.text('Éteinte'), findsOneWidget);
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
