import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'wiz_protocol.dart';

/// Une ampoule WiZ trouvée sur le réseau local.
class WizBulbInfo {
  const WizBulbInfo({required this.ip, required this.mac});

  final String ip;
  final String mac;
}

/// Échanges UDP avec les ampoules WiZ.
class WizTransport {
  WizTransport({
    this.port = WizProtocol.port,
    this.timeout = const Duration(milliseconds: 800),
    this.attempts = 3,
  });

  /// Port des ampoules ; modifiable pour les tests.
  final int port;

  /// Délai d'attente d'une réponse, par tentative.
  final Duration timeout;

  /// UDP perd parfois des paquets : on renvoie la requête jusqu'à [attempts]
  /// fois.
  final int attempts;

  /// Envoie [message] à [ip] et renvoie le champ `result` de la réponse.
  Future<Map<String, dynamic>> request(
    String ip,
    Map<String, dynamic> message,
  ) async {
    final target = InternetAddress(ip);
    final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    var reply = Completer<Map<String, dynamic>>();
    socket.listen((event) {
      if (event != RawSocketEvent.read) return;
      final datagram = socket.receive();
      if (datagram == null || datagram.address != target) return;
      final decoded = _decode(datagram.data);
      if (decoded != null &&
          decoded['method'] == message['method'] &&
          !reply.isCompleted) {
        reply.complete(decoded);
      }
    });
    try {
      final payload = utf8.encode(jsonEncode(message));
      for (var i = 0; i < attempts; i++) {
        socket.send(payload, target, port);
        try {
          final decoded = await reply.future.timeout(timeout);
          final error = decoded['error'];
          if (error != null) throw WizException('$ip a refusé : $error');
          return (decoded['result'] as Map?)?.cast<String, dynamic>() ?? {};
        } on TimeoutException {
          reply = Completer();
        }
      }
      throw WizException('$ip ne répond pas');
    } finally {
      socket.close();
    }
  }

  /// Diffuse un `getPilot` sur le réseau et liste les ampoules qui répondent
  /// pendant [duration].
  Stream<WizBulbInfo> discover({
    Duration duration = const Duration(seconds: 3),
    String broadcastAddress = '255.255.255.255',
  }) async* {
    final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0)
      ..broadcastEnabled = true;
    final found = StreamController<WizBulbInfo>();
    final seen = <String>{};
    final sub = socket.listen((event) {
      if (event != RawSocketEvent.read) return;
      final datagram = socket.receive();
      if (datagram == null) return;
      final result = (_decode(datagram.data)?['result'] as Map?);
      final mac = result?['mac'] as String?;
      if (mac != null && !found.isClosed && seen.add(mac)) {
        found.add(WizBulbInfo(ip: datagram.address.address, mac: mac));
      }
    });
    final payload = utf8.encode(jsonEncode(WizProtocol.getPilot()));
    final target = InternetAddress(broadcastAddress);
    final ticks = Timer.periodic(duration ~/ 3, (_) {
      socket.send(payload, target, port);
    });
    socket.send(payload, target, port);
    Timer(duration, () {
      ticks.cancel();
      found.close();
    });
    try {
      yield* found.stream;
    } finally {
      ticks.cancel();
      await sub.cancel();
      socket.close();
    }
  }

  static Map<String, dynamic>? _decode(List<int> data) {
    try {
      final json = jsonDecode(utf8.decode(data));
      return json is Map<String, dynamic> ? json : null;
    } on FormatException {
      return null;
    }
  }
}

class WizException implements Exception {
  WizException(this.message);

  final String message;

  @override
  String toString() => message;
}
