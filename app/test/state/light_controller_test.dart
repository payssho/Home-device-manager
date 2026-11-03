import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_device_manager/core/device.dart';
import 'package:home_device_manager/core/light_state.dart';
import 'package:home_device_manager/state/providers.dart';

import '../fakes.dart';

const lamp = Device(
  protocol: DeviceProtocol.istrip,
  address: 'AA:BB',
  name: 'Lampe',
);

final light = lightProvider(lamp.id);

/// Conteneur avec [lamp] enregistrée. Écoute la lumière (sans quoi elle
/// serait libérée) et attend la fin de la connexion si [settled].
Future<(ProviderContainer, FakeDriver)> setUpContainer({
  bool failConnect = false,
  bool settled = true,
}) async {
  await seedDevices([lamp]);
  final driver = FakeDriver(failConnect: failConnect);
  final container = ProviderContainer.test(
    overrides: [driverFactoryProvider.overrideWithValue((_) => driver)],
  );
  await container.read(devicesProvider.future);
  container.listen(light, (_, _) {});
  if (settled) await settle();
  return (container, driver);
}

Future<void> settle() => Future<void>.delayed(Duration.zero);

void main() {
  test('se connecte et lit l\'état de l\'appareil', () async {
    final (container, _) = await setUpContainer();
    final view = container.read(light);
    expect(view.status, LinkStatus.connected);
    expect(view.light.brightness, 40);
  });

  test('signale une erreur de connexion', () async {
    final (container, _) = await setUpContainer(failConnect: true);
    final view = container.read(light);
    expect(view.status, LinkStatus.error);
    expect(view.error, contains('hors de portée'));
  });

  test('pendant un envoi, seul le dernier état en attente part', () async {
    final (container, driver) = await setUpContainer();
    final controller = container.read(light.notifier);

    driver.gate = Completer();
    for (var b = 10; b <= 50; b += 10) {
      controller.update(LightState(brightness: b));
    }
    expect(container.read(light).light.brightness, 50);
    driver.gate!.complete();
    await settle();
    await settle();
    expect(driver.applied.map((s) => s.brightness), [10, 50]);
  });

  test('supprimer l\'appareil ferme sa connexion', () async {
    final (container, driver) = await setUpContainer();
    await container.read(devicesProvider.notifier).remove(lamp.id);
    await settle();
    expect(driver.disposed, isTrue);
    expect(await container.read(devicesProvider.future), isEmpty);
  });

  test('un état lu à la connexion n\'écrase pas une action', () async {
    final (container, _) = await setUpContainer(settled: false);
    container.read(light.notifier).update(const LightState(on: false));
    await settle();
    await settle();
    expect(container.read(light).light.on, isFalse);
  });

  test('un appareil supprimé puis réajouté retrouve un driver', () async {
    final (container, driver) = await setUpContainer();
    final devices = container.read(devicesProvider.notifier);
    await devices.remove(lamp.id);
    await settle();
    expect(container.read(light).status, LinkStatus.error);
    await devices.add(lamp);
    await settle();
    await settle();
    expect(container.read(light).status, LinkStatus.connected);
  });
}
