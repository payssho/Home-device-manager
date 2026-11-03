import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:home_device_manager/core/light_state.dart';
import 'package:home_device_manager/drivers/light_driver.dart';
import 'package:home_device_manager/drivers/wiz/wiz_driver.dart';
import 'package:home_device_manager/drivers/wiz/wiz_protocol.dart';
import 'package:home_device_manager/drivers/wiz/wiz_transport.dart';

/// Fausse ampoule WiZ sur 127.0.0.1, qui garde l'état reçu par setPilot.
class FakeBulb {
  FakeBulb._(this.socket) {
    socket.listen((event) {
      if (event != RawSocketEvent.read) return;
      final d = socket.receive();
      if (d == null) return;
      final msg = jsonDecode(utf8.decode(d.data)) as Map<String, dynamic>;
      received.add(msg);
      if (dropNext > 0) {
        dropNext--;
        return;
      }
      final method = msg['method'];
      Map<String, dynamic> reply;
      if (method == 'setPilot') {
        pilot.addAll((msg['params'] as Map).cast<String, dynamic>());
        reply = {
          'method': method,
          'result': {'success': true},
        };
      } else {
        reply = {
          'method': method,
          'result': {...pilot, 'mac': 'a8bb50aabbcc'},
        };
      }
      socket.send(utf8.encode(jsonEncode(reply)), d.address, d.port);
    });
  }

  static Future<FakeBulb> start() async =>
      FakeBulb._(await RawDatagramSocket.bind(InternetAddress.loopbackIPv4, 0));

  final RawDatagramSocket socket;
  final received = <Map<String, dynamic>>[];
  final pilot = <String, dynamic>{
    'state': true,
    'dimming': 40,
    'sceneId': 0,
    'r': 1,
    'g': 2,
    'b': 3,
  };
  int dropNext = 0;

  int get port => socket.port;

  void close() => socket.close();
}

void main() {
  group('WizProtocol', () {
    test('extinction', () {
      expect(WizProtocol.setPilot(const LightState(on: false)), {
        'method': 'setPilot',
        'params': {'state': false},
      });
    });

    test('couleur fixe avec luminosité minimale de 10 %', () {
      final msg = WizProtocol.setPilot(
        const LightState(color: Rgb(10, 20, 30), brightness: 2),
      );
      expect(msg['params'], {
        'state': true,
        'dimming': 10,
        'r': 10,
        'g': 20,
        'b': 30,
      });
    });

    test('scène avec vitesse convertie en 10–200', () {
      final msg = WizProtocol.setPilot(
        LightState(effect: WizProtocol.scenes[2], speed: 100),
      );
      expect(msg['params'], {
        'state': true,
        'dimming': 100,
        'sceneId': 3,
        'speed': 200,
      });
    });

    test('lecture d\'un état getPilot', () {
      final s = WizProtocol.parsePilot({
        'state': true,
        'sceneId': 5,
        'dimming': 60,
        'speed': 105,
      });
      expect(s.on, isTrue);
      expect(s.effect?.name, 'Feu de cheminée');
      expect(s.brightness, 60);
      expect(s.speed, 50);
      expect(s.color, Rgb.white);
    });
  });

  group('WizProtocol conserve le mode de l\'ampoule', () {
    test('blanc en température', () {
      final s = WizProtocol.parsePilot({
        'state': true,
        'sceneId': 0,
        'temp': 2700,
        'dimming': 50,
      });
      expect(s.whiteTemperature, 2700);
      final msg = WizProtocol.setPilot(s.copyWith(brightness: 80));
      expect(msg['params'], {'state': true, 'dimming': 80, 'temp': 2700});
    });

    test('scène inconnue', () {
      final s = WizProtocol.parsePilot({'state': true, 'sceneId': 1000});
      expect(s.effect?.id, 1000);
      expect(WizProtocol.setPilot(s)['params']['sceneId'], 1000);
    });
  });

  group('WizDriver sur UDP', () {
    late FakeBulb bulb;
    late WizDriver driver;

    setUp(() async {
      bulb = await FakeBulb.start();
      driver = WizDriver(
        '127.0.0.1',
        transport: WizTransport(
          port: bulb.port,
          timeout: const Duration(milliseconds: 200),
        ),
      );
    });

    tearDown(() => bulb.close());

    test('lit l\'état de l\'ampoule', () async {
      final state = await driver.readState();
      expect(state?.color, const Rgb(1, 2, 3));
      expect(state?.brightness, 40);
    });

    test('applique un état puis le relit', () async {
      await driver.apply(
        const LightState(color: Rgb(200, 100, 50), brightness: 70),
      );
      final state = await driver.readState();
      expect(state?.color, const Rgb(200, 100, 50));
      expect(state?.brightness, 70);
    });

    test('renvoie la requête si un paquet est perdu', () async {
      bulb.dropNext = 1;
      await driver.readState();
      expect(bulb.received.length, 2);
    });

    test('échoue proprement si l\'ampoule ne répond pas', () async {
      bulb.dropNext = 99;
      await expectLater(
        driver.readState(),
        throwsA(isA<LightDriverException>()),
      );
      expect(bulb.received.length, 3);
    });

    test('découverte par diffusion', () async {
      final found = await WizTransport(port: bulb.port)
          .discover(
            duration: const Duration(milliseconds: 300),
            broadcastAddress: '127.0.0.1',
          )
          .toList();
      expect(found.single.mac, 'a8bb50aabbcc');
      expect(found.single.ip, '127.0.0.1');
    });
  });
}
