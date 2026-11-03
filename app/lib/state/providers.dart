import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/device.dart';
import '../core/light_state.dart';
import '../data/device_repository.dart';
import '../drivers/istrip/istrip_driver.dart';
import '../drivers/light_driver.dart';
import '../drivers/wiz/wiz_driver.dart';

final deviceRepositoryProvider = Provider(
  (ref) => DeviceRepository(SharedPreferencesAsync()),
);

/// Crée le driver d'un appareil. Remplaçable dans les tests.
final driverFactoryProvider = Provider<LightDriver Function(Device)>(
  (ref) =>
      (device) => switch (device.protocol) {
        DeviceProtocol.istrip => IStripDriver(device.address),
        DeviceProtocol.wiz => WizDriver(device.address),
      },
);

/// Liste des appareils enregistrés.
final devicesProvider = AsyncNotifierProvider<DevicesNotifier, List<Device>>(
  DevicesNotifier.new,
);

class DevicesNotifier extends AsyncNotifier<List<Device>> {
  DeviceRepository get _repo => ref.read(deviceRepositoryProvider);

  @override
  Future<List<Device>> build() => _repo.load();

  /// Ajoute l'appareil, ou le remplace s'il est déjà enregistré.
  Future<void> add(Device device) => _update(
    (list) => [
      for (final d in list)
        if (d.id != device.id) d,
      device,
    ],
  );

  Future<void> rename(String id, String name) => _update(
    (list) => [for (final d in list) d.id == id ? d.copyWith(name: name) : d],
  );

  /// Le [LightController] de l'appareil se reconstruit tout seul et ferme
  /// sa connexion.
  Future<void> remove(String id) => _update(
    (list) => [
      for (final d in list)
        if (d.id != id) d,
    ],
  );

  Future<void> _update(List<Device> Function(List<Device>) change) async {
    final next = change(await future);
    state = AsyncData(next);
    await _repo.save(next);
  }
}

enum LinkStatus { connecting, connected, error }

/// Ce que l'interface affiche d'une lumière.
class LightView {
  const LightView({
    this.light = const LightState(),
    this.status = LinkStatus.connecting,
    this.error,
  });

  final LightState light;
  final LinkStatus status;
  final String? error;

  LightView copyWith({LightState? light, LinkStatus? status, String? error}) =>
      LightView(
        light: light ?? this.light,
        status: status ?? this.status,
        error: error,
      );
}

/// Une lumière, par identifiant d'appareil. La connexion reste ouverte tant
/// que l'appareil est enregistré.
final lightProvider =
    NotifierProvider.family<LightController, LightView, String>(
      LightController.new,
    );

class LightController extends Notifier<LightView> {
  LightController(this.deviceId);

  final String deviceId;
  late LightDriver _driver;
  LightState? _pending;
  bool _sending = false;

  /// Incrémenté à chaque action de l'utilisateur, pour ne pas écraser son
  /// choix par un état lu avant.
  int _edits = 0;

  List<LightEffect> get effects => _driver.effects;

  @override
  LightView build() {
    // Se reconstruit quand l'appareil est ajouté ou supprimé, pas quand il est
    // renommé : la connexion ne dépend que du protocole et de l'adresse.
    final registered = ref.watch(
      devicesProvider.select(
        (devices) => devices.value?.any((d) => d.id == deviceId) ?? false,
      ),
    );
    final device = registered
        ? ref
              .read(devicesProvider)
              .requireValue
              .firstWhere((d) => d.id == deviceId)
        : null;
    // L'appareil peut avoir été supprimé alors qu'un écran l'affiche encore.
    _driver = device == null
        ? _MissingDriver()
        : ref.read(driverFactoryProvider)(device);
    final sub = _driver.reportedStates.listen((light) {
      // Pendant un envoi, l'état local est plus récent que celui de la lampe.
      if (!_sending) _show(light);
    });
    ref.onDispose(() {
      sub.cancel();
      _driver.dispose();
    });
    Future.microtask(connect);
    return const LightView();
  }

  Future<void> connect() async {
    state = state.copyWith(status: LinkStatus.connecting);
    final edits = _edits;
    try {
      await _driver.connect();
      final light = await _driver.readState();
      if (!ref.mounted) return;
      state = state.copyWith(status: LinkStatus.connected);
      if (light != null && edits == _edits) _show(light);
    } catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(status: LinkStatus.error, error: '$e');
    }
  }

  /// Met à jour l'interface tout de suite, puis envoie à l'appareil. Pendant
  /// un glissement de curseur, seuls le premier et le dernier état partent :
  /// les intermédiaires sont remplacés tant qu'un envoi est en cours.
  void update(LightState light) {
    _edits++;
    state = state.copyWith(light: light, status: state.status);
    _pending = light;
    if (!_sending) _flush();
  }

  /// Affiche un état venu de l'appareil. Éteint, l'appareil ne dit rien de sa
  /// couleur (iStrip+ renvoie noir à 0 %) : on garde les réglages connus pour
  /// les retrouver au rallumage.
  void _show(LightState light) => state = state.copyWith(
    light: light.on ? light : state.light.copyWith(on: false),
    status: state.status,
  );

  Future<void> _flush() async {
    _sending = true;
    try {
      while (_pending != null) {
        final next = _pending!;
        _pending = null;
        try {
          await _driver.apply(next);
          if (!ref.mounted) return;
          state = state.copyWith(status: LinkStatus.connected);
        } catch (e) {
          if (!ref.mounted) return;
          state = state.copyWith(status: LinkStatus.error, error: '$e');
        }
      }
    } finally {
      _sending = false;
    }
  }
}

/// Remplace le driver d'un appareil qui n'est plus enregistré.
class _MissingDriver implements LightDriver {
  @override
  List<LightEffect> get effects => const [];

  @override
  Stream<LightState> get reportedStates => const Stream.empty();

  @override
  Future<void> connect() => throw StateError("Cet appareil n'existe plus.");

  @override
  Future<LightState?> readState() async => null;

  @override
  Future<void> apply(LightState state) => connect();

  @override
  Future<void> dispose() async {}
}
