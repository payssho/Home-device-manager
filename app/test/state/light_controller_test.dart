import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_device_manager/core/device.dart';
import 'package:home_device_manager/core/light_state.dart';
import 'package:home_device_manager/data/device_repository.dart';
import 'package:home_device_manager/state/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../fakes.dart';

const lamp = Device(
  protocol: DeviceProtocol.istrip,
  address: 'AA:BB',
  name: 'Lampe',
);

Future<(ProviderContainer, FakeDriver)> setUpContainer({
  bool failConnect = false,
}) async {
  SharedPreferencesAsyncPlatform.instance =
      InMemorySharedPreferencesAsync.empty();
  await DeviceRepository(SharedPreferencesAsync()).save([lamp]);
  final driver = FakeDriver(failConnect: failConnect);
  final container = ProviderContainer(
    overrides: [driverFactoryProvider.overrideWithValue((_) => driver)],
  );
  addTearDown(container.dispose);
  await container.read(devicesProvider.future);
  return (container, driver);
}

Future<void> settle() => Future<void>.delayed(Duration.zero);

void main() {
  test('se connecte et lit l\'état de l\'appareil', () async {
    final (container, _) = await setUpContainer();
    container.listen(lightProvider(lamp.id), (_, _) {});
    await settle();
    final view = container.read(lightProvider(lamp.id));
    expect(view.status, LinkStatus.connected);
    expect(view.light.brightness, 40);
  });

  test('signale une erreur de connexion', () async {
    final (container, _) = await setUpContainer(failConnect: true);
    container.listen(lightProvider(lamp.id), (_, _) {});
    await settle();
    final view = container.read(lightProvider(lamp.id));
    expect(view.status, LinkStatus.error);
    expect(view.error, contains('hors de portée'));
  });

  test('pendant un envoi, seul le dernier état en attente part', () async {
    final (container, driver) = await setUpContainer();
    container.listen(lightProvider(lamp.id), (_, _) {});
    await settle();
    final controller = container.read(lightProvider(lamp.id).notifier);

    driver.gate = Completer();
    for (var b = 10; b <= 50; b += 10) {
      controller.update(LightState(brightness: b));
    }
    expect(container.read(lightProvider(lamp.id)).light.brightness, 50);
    driver.gate!.complete();
    await settle();
    await settle();
    expect(driver.applied.map((s) => s.brightness), [10, 50]);
  });

  test('supprimer l\'appareil ferme sa connexion', () async {
    final (container, driver) = await setUpContainer();
    container.listen(lightProvider(lamp.id), (_, _) {});
    await settle();
    await container.read(devicesProvider.notifier).remove(lamp.id);
    await settle();
    expect(driver.disposed, isTrue);
    expect(await container.read(devicesProvider.future), isEmpty);
  });

  test('une lampe signalée éteinte garde ses réglages', () async {
    final (container, driver) = await setUpContainer();
    container.listen(lightProvider(lamp.id), (_, _) {});
    await settle();
    final controller = container.read(lightProvider(lamp.id).notifier);
    controller.update(const LightState(color: Rgb(255, 0, 0), brightness: 60));
    await settle();
    driver.reported.add(
      const LightState(on: false, color: Rgb.white, brightness: 0),
    );
    await settle();
    final light = container.read(lightProvider(lamp.id)).light;
    expect(light.on, isFalse);
    expect(light.color, const Rgb(255, 0, 0));
    expect(light.brightness, 60);
  });

  test('un état lu à la connexion n\'écrase pas une action', () async {
    final (container, driver) = await setUpContainer();
    container.listen(lightProvider(lamp.id), (_, _) {});
    container
        .read(lightProvider(lamp.id).notifier)
        .update(const LightState(on: false));
    await settle();
    await settle();
    expect(container.read(lightProvider(lamp.id)).light.on, isFalse);
  });

  test('un appareil supprimé puis réajouté retrouve un driver', () async {
    final (container, driver) = await setUpContainer();
    container.listen(lightProvider(lamp.id), (_, _) {});
    await settle();
    final devices = container.read(devicesProvider.notifier);
    await devices.remove(lamp.id);
    await settle();
    expect(container.read(lightProvider(lamp.id)).status, LinkStatus.error);
    await devices.add(lamp);
    await settle();
    await settle();
    expect(container.read(lightProvider(lamp.id)).status, LinkStatus.connected);
  });
}
