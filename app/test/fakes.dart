import 'dart:async';

import 'package:home_device_manager/core/light_state.dart';
import 'package:home_device_manager/drivers/light_driver.dart';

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
