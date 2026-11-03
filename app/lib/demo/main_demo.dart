import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/device.dart';
import '../core/light_state.dart';
import '../data/device_repository.dart';
import '../drivers/istrip/istrip_protocol.dart';
import '../drivers/light_driver.dart';
import '../drivers/wiz/wiz_protocol.dart';
import '../main.dart';
import '../state/providers.dart';
import '../ui/home_screen.dart';
import '../ui/add_device_screen.dart';
import '../ui/widgets/device_tile.dart';

/// Démo web : la vraie interface, avec des appareils simulés en mémoire.
///
/// `flutter build web -t lib/demo/main_demo.dart`
void main() => runApp(
  ProviderScope(
    overrides: [
      deviceRepositoryProvider.overrideWithValue(_MemoryRepository()),
      driverFactoryProvider.overrideWithValue(_SimulatedLight.new),
      addDeviceScreenProvider.overrideWithValue((_) => const _DemoAddScreen()),
    ],
    child: const HomeDeviceManagerApp(),
  ),
);

const _seed = [
  Device(
    protocol: DeviceProtocol.istrip,
    address: 'SSL-C551BE',
    name: 'Lampe coucher de soleil',
  ),
  Device(protocol: DeviceProtocol.wiz, address: '192.168.1.42', name: 'Salon'),
  Device(
    protocol: DeviceProtocol.wiz,
    address: '192.168.1.43',
    name: 'Chambre',
  ),
];

const _initialStates = {
  'SSL-C551BE': LightState(color: Rgb(255, 64, 0), brightness: 80),
  '192.168.1.42': LightState(color: Rgb(255, 147, 41), brightness: 60),
  '192.168.1.43': LightState(on: false),
};

class _MemoryRepository implements DeviceRepository {
  List<Device> _devices = _seed;

  @override
  Future<List<Device>> load() async => _devices;

  @override
  Future<void> save(List<Device> devices) async => _devices = devices;
}

/// Lumière simulée, avec un petit délai comme un vrai appareil.
class _SimulatedLight implements LightDriver {
  _SimulatedLight(this.device)
    : _state = _initialStates[device.address] ?? const LightState();

  final Device device;
  LightState _state;

  static const _latency = Duration(milliseconds: 120);

  @override
  List<LightEffect> get effects => switch (device.protocol) {
    DeviceProtocol.istrip => IStripProtocol.effects,
    DeviceProtocol.wiz => WizProtocol.scenes,
  };

  @override
  Stream<LightState> get reportedStates => const Stream.empty();

  @override
  Future<void> connect() => Future.delayed(_latency * 4);

  @override
  Future<LightState?> readState() async => _state;

  @override
  Future<void> apply(LightState state) async {
    await Future<void>.delayed(_latency);
    _state = state;
  }

  @override
  Future<void> dispose() async {}
}

class _DemoAddScreen extends ConsumerWidget {
  const _DemoAddScreen();

  static const _candidates = [
    (DeviceProtocol.istrip, 'SSL-060F4C', 'Ruban LED bureau'),
    (DeviceProtocol.wiz, '192.168.1.44', 'Cuisine'),
    (DeviceProtocol.wiz, '192.168.1.45', 'Entrée'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final known = {
      for (final d in ref.watch(devicesProvider).value ?? const <Device>[])
        d.id,
    };
    return Scaffold(
      appBar: AppBar(),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [
          const AddHeader(
            subtitle:
                'Démo : ces lumières sont simulées. Sur le téléphone, cet '
                'écran trouve les vraies lampes en Bluetooth et les ampoules '
                'WiZ sur le Wi‑Fi.',
          ),
          AddSection(
            title: 'Trouvées à proximité',
            searching: false,
            onRefresh: () {},
          ),
          for (final (protocol, address, name) in _candidates)
            AddCard(
              icon: deviceIcon(protocol),
              title: name,
              subtitle: '${protocol.label}, $address',
              added: known.contains(Device.idFor(protocol, address)),
              onTap: () async {
                final chosen = await askName(
                  context,
                  initial: name,
                  action: 'Ajouter',
                );
                if (chosen == null) return;
                await ref
                    .read(devicesProvider.notifier)
                    .add(
                      Device(
                        protocol: protocol,
                        address: address,
                        name: chosen,
                      ),
                    );
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('$chosen ajoutée à la maison')),
                );
                Navigator.of(context).pop();
              },
            ),
        ],
      ),
    );
  }
}
