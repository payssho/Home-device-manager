import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:home_device_manager/core/light_state.dart';
import 'package:home_device_manager/drivers/istrip/istrip_protocol.dart';

String hex(List<int> bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

void main() {
  final protocol = IStripProtocol();

  // Vecteurs calculés avec l'implémentation Python de référence
  // (istrip_plus_HA, pycryptodome).
  test('trame "rejoindre le groupe" identique à la référence', () {
    expect(hex(protocol.joinGroup()), '814070cf48ab60e4b8079d5e273c78a0');
  });

  test('couleur fixe identique à la référence', () {
    const state = LightState(color: Rgb(255, 0, 0), brightness: 50, speed: 40);
    expect(hex(protocol.stateFrame(state)), 'a513bfb8f6ca2c31aa6e6740185958b0');
  });

  test('extinction identique à la référence', () {
    expect(
      hex(protocol.stateFrame(const LightState(on: false))),
      '5777b6c62c36d2a3d2e5fd23d187bd0b',
    );
  });

  test('effet identique à la référence', () {
    final state = LightState(
      effect: IStripProtocol.effects.firstWhere((e) => e.id == 1),
      brightness: 80,
      speed: 10,
    );
    expect(hex(protocol.stateFrame(state)), '59c49e113075ad0b023616f5e4331397');
  });

  test('parseState relit un état envoyé', () {
    const sent = LightState(color: Rgb(12, 34, 56), brightness: 70, speed: 30);
    expect(protocol.parseState(protocol.stateFrame(sent)), sent);
  });

  test('une lampe éteinte garde ses réglages connus', () {
    const before = LightState(color: Rgb(255, 0, 0), brightness: 60);
    final parsed = protocol.parseState(
      protocol.stateFrame(const LightState(on: false)),
      previous: before,
    );
    expect(parsed, before.copyWith(on: false));
  });

  test('le noir est envoyé comme une couleur, pas comme « éteint »', () {
    final parsed = protocol.parseState(
      protocol.stateFrame(const LightState(color: Rgb(0, 0, 0))),
    );
    expect(parsed?.on, isTrue);
  });

  test('parseState relit un effet', () {
    final effect = IStripProtocol.effects.last;
    final parsed = protocol.parseState(
      protocol.stateFrame(LightState(effect: effect, speed: 90)),
    );
    expect(parsed?.effect, effect);
    expect(parsed?.speed, 90);
  });

  test('parseState rejette une trame invalide', () {
    expect(protocol.parseState(Uint8List(16)), isNull);
    expect(protocol.parseState(Uint8List(3)), isNull);
  });
}
