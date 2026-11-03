import '../../core/light_state.dart';
import '../light_driver.dart';
import 'wiz_protocol.dart';
import 'wiz_transport.dart';

/// Ampoule WiZ pilotée en Wi‑Fi local.
class WizDriver implements LightDriver {
  WizDriver(this.ip, {WizTransport? transport})
    : _transport = transport ?? WizTransport();

  final String ip;
  final WizTransport _transport;

  @override
  List<LightEffect> get effects => WizProtocol.scenes;

  /// WiZ ne pousse pas ses changements : on relit l'état avec [readState].
  @override
  Stream<LightState> get reportedStates => const Stream.empty();

  /// UDP n'a pas de connexion : on vérifie juste que l'ampoule répond.
  @override
  Future<void> connect() async {
    await readState();
  }

  @override
  Future<LightState?> readState() async => WizProtocol.parsePilot(
    await _transport.request(ip, WizProtocol.getPilot()),
  );

  @override
  Future<void> apply(LightState state) =>
      _transport.request(ip, WizProtocol.setPilot(state));

  @override
  Future<void> dispose() async {}
}
