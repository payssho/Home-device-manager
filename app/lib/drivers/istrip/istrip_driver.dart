import 'dart:async';

import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import '../../core/light_state.dart';
import '../light_driver.dart';
import 'istrip_protocol.dart';

/// Lampe iStrip+ pilotée en BLE depuis le téléphone.
class IStripDriver implements LightDriver {
  IStripDriver(String address, {IStripProtocol? protocol})
    : _device = BluetoothDevice.fromId(address),
      _protocol = protocol ?? IStripProtocol();

  static final _service = Guid(IStripProtocol.serviceUuid);
  static final _writeChar = Guid(IStripProtocol.writeCharacteristicUuid);

  final BluetoothDevice _device;
  final IStripProtocol _protocol;
  final _states = StreamController<LightState>.broadcast();
  final _subscriptions = <StreamSubscription<dynamic>>[];
  BluetoothCharacteristic? _write;
  LightState? _lastReported;
  Future<void>? _connecting;

  @override
  List<LightEffect> get effects => IStripProtocol.effects;

  @override
  Stream<LightState> get reportedStates => _states.stream;

  bool get _ready => _write != null && _device.isConnected;

  @override
  Future<void> connect() {
    if (_ready) return Future.value();
    return _connecting ??= _connect().whenComplete(() => _connecting = null);
  }

  Future<void> _connect() async {
    await _clearSubscriptions();
    _write = null;
    // `nonprofit` = usage personnel, selon la licence de flutter_blue_plus.
    await _device.connect(license: License.nonprofit, mtu: null);
    _subscriptions.add(
      _device.connectionState.listen((s) {
        if (s == BluetoothConnectionState.disconnected) _write = null;
      }),
    );

    final services = await _device.discoverServices();
    final service = services.where((s) => s.uuid == _service).firstOrNull;
    if (service == null) {
      await _device.disconnect();
      throw IStripException(
        "Cet appareil n'expose pas le service iStrip+ (ac50).",
      );
    }

    // Comme l'app officielle : notifications découvertes par propriété.
    for (final c in service.characteristics) {
      if (c.properties.notify || c.properties.indicate) {
        _subscriptions.add(c.onValueReceived.listen(_onNotification));
        await c.setNotifyValue(true);
      }
    }

    final write = service.characteristics
        .where((c) => c.uuid == _writeChar)
        .firstOrNull;
    if (write == null) {
      await _device.disconnect();
      throw IStripException(
        'Caractéristique de commande (ac52) introuvable sur cette lampe.',
      );
    }
    await _send(write, _protocol.joinGroup());
    _write = write;
  }

  void _onNotification(List<int> value) {
    final state = _protocol.parseState(value);
    if (state != null) {
      _lastReported = state;
      _states.add(state);
    }
  }

  /// La lampe renvoie son état par notification après chaque commande ; on
  /// garde le dernier reçu.
  @override
  Future<LightState?> readState() async => _lastReported;

  @override
  Future<void> apply(LightState state) async {
    await connect();
    await _send(_write!, _protocol.stateFrame(state));
  }

  Future<void> _send(BluetoothCharacteristic c, List<int> frame) =>
      c.write(frame, withoutResponse: c.properties.writeWithoutResponse);

  Future<void> _clearSubscriptions() async {
    for (final s in _subscriptions) {
      await s.cancel();
    }
    _subscriptions.clear();
  }

  @override
  Future<void> dispose() async {
    await _clearSubscriptions();
    await _states.close();
    await _device.disconnect();
  }
}

class IStripException implements Exception {
  IStripException(this.message);

  final String message;

  @override
  String toString() => message;
}
