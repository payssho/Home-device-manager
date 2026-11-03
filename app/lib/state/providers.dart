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
    (list) => [for (final d in list) d.id == id ? d.withName(name) : d],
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

/// Un appareil enregistré, par identifiant, ou `null` s'il n'existe pas.
final deviceProvider = Provider.family<Device?, String>(
  (ref, id) => ref.watch(
    devicesProvider.select(
      (devices) => devices.value?.where((d) => d.id == id).firstOrNull,
    ),
  ),
);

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

  /// Message de la dernière erreur, seulement quand [status] vaut `error`.
  final String? error;

  LightView withLight(LightState light) =>
      LightView(light: light, status: status, error: error);

  LightView withStatus(LinkStatus status, [String? error]) =>
      LightView(light: light, status: status, error: error);

  @override
  bool operator ==(Object other) =>
      other is LightView &&
      other.light == light &&
      other.status == status &&
      other.error == error;

  @override
  int get hashCode => Object.hash(light, status, error);
}

/// Une lumière, par identifiant d'appareil. La connexion reste ouverte tant
/// qu'un écran l'affiche (les cartes de l'accueil la gardent ouverte).
final lightProvider = NotifierProvider.autoDispose
    .family<LightController, LightView, String>(LightController.new);

class LightController extends Notifier<LightView> {
  LightController(this.deviceId);

  final String deviceId;

  /// `null` si l'appareil a été supprimé alors qu'un écran l'affiche encore.
  LightDriver? _driver;
  LightState? _pending;
  bool _sending = false;

  /// Incrémenté à chaque action de l'utilisateur, pour ne pas écraser son
  /// choix par un état lu avant.
  int _edits = 0;

  List<LightEffect> get effects => _driver?.effects ?? const [];

  @override
  LightView build() {
    // Se reconstruit quand l'appareil est ajouté ou supprimé, pas quand il est
    // renommé : la connexion ne dépend que du protocole et de l'adresse.
    final target = ref.watch(
      deviceProvider(deviceId)
          .select((d) => d == null ? null : (d.protocol, d.address)),
    );
    if (target == null) {
      _driver = null;
      return const LightView(
        status: LinkStatus.error,
        error: "Cet appareil n'existe plus.",
      );
    }
    final device = ref.read(deviceProvider(deviceId))!;
    final driver = _driver = ref.read(driverFactoryProvider)(device);
    final sub = driver.reportedStates.listen((light) {
      // Pendant un envoi, l'état local est plus récent que celui de la lampe.
      if (!_sending) state = state.withLight(light);
    });
    ref.onDispose(() {
      sub.cancel();
      driver.dispose();
    });
    Future.microtask(connect);
    return const LightView();
  }

  Future<void> connect() async {
    final driver = _driver;
    if (driver == null) return;
    state = state.withStatus(LinkStatus.connecting);
    final edits = _edits;
    try {
      await driver.connect();
      final light = await driver.readState();
      if (!ref.mounted) return;
      state = state.withStatus(LinkStatus.connected);
      if (light != null && edits == _edits) state = state.withLight(light);
    } catch (e) {
      if (!ref.mounted) return;
      state = state.withStatus(LinkStatus.error, '$e');
    }
  }

  /// Met à jour l'interface tout de suite, puis envoie à l'appareil. Pendant
  /// un glissement de curseur, seuls le premier et le dernier état partent :
  /// les intermédiaires sont remplacés tant qu'un envoi est en cours.
  void update(LightState light) {
    if (_driver == null || light == state.light) return;
    _edits++;
    state = state.withLight(light);
    _pending = light;
    if (!_sending) _flush();
  }

  Future<void> _flush() async {
    _sending = true;
    try {
      while (_pending != null) {
        final next = _pending!;
        _pending = null;
        try {
          await _driver?.apply(next);
          if (!ref.mounted) return;
          state = state.withStatus(LinkStatus.connected);
        } catch (e) {
          if (!ref.mounted) return;
          state = state.withStatus(LinkStatus.error, '$e');
        }
      }
    } finally {
      _sending = false;
    }
  }
}
