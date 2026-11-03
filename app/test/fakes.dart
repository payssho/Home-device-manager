import 'dart:async';

import 'package:home_device_manager/core/device.dart';
import 'package:home_device_manager/core/light_state.dart';
import 'package:home_device_manager/data/device_repository.dart';
import 'package:home_device_manager/drivers/light_driver.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

/// Remplace le stockage par une mémoire vide contenant [devices].
Future<void> seedDevices(List<Device> devices) {
  SharedPreferencesAsyncPlatform.instance =
      InMemorySharedPreferencesAsync.empty();
  return DeviceRepository(SharedPreferencesAsync()).save(devices);
}

/// Driver en mémoire : enregistre les états appliqués.
class FakeDriver implements LightDriver {
  FakeDriver({this.failConnect = false});

  bool failConnect;
  final applied = <LightState>[];
  final reported = StreamController<LightState>.broadcast();
  LightState current = const LightState(brightness: 40);
  Completer<void>? gate;
  bool disposed = false;

  @override
  List<LightEffect> get effects => const [LightEffect(1, 'Fondu')];

  @override
  Stream<LightState> get reportedStates => reported.stream;

  @override
  Future<void> connect() async {
    if (failConnect) throw Exception('hors de portée');
  }

  @override
  Future<LightState?> readState() async => current;

  @override
  Future<void> apply(LightState state) async {
    applied.add(state);
    await gate?.future;
    current = state;
  }

  @override
  Future<void> dispose() async => disposed = true;
}
