/// Protocoles supportés. Chaque protocole a son driver dans `lib/drivers/`.
enum DeviceProtocol {
  /// Lampes et rubans LED pilotés par l'app iStrip+ (BLE, commandes AES).
  istrip('Bluetooth · iStrip+'),

  /// Ampoules WiZ (Wi‑Fi local, JSON sur UDP).
  wiz('Wi‑Fi · WiZ');

  const DeviceProtocol(this.label);

  /// Libellé affiché dans l'interface.
  final String label;
}

/// Un appareil enregistré par l'utilisateur.
class Device {
  const Device({
    required this.protocol,
    required this.address,
    required this.name,
  });

  factory Device.fromJson(Map<String, dynamic> json) => Device(
    protocol: DeviceProtocol.values.byName(json['protocol'] as String),
    address: json['address'] as String,
    name: json['name'] as String,
  );

  final DeviceProtocol protocol;

  /// Identifiant propre au protocole : adresse MAC BLE (Android) ou IP WiZ.
  final String address;

  final String name;

  /// Identifiant stable, unique par protocole et adresse.
  String get id => idFor(protocol, address);

  static String idFor(DeviceProtocol protocol, String address) =>
      '${protocol.name}:$address';

  Device withName(String name) =>
      Device(protocol: protocol, address: address, name: name);

  Map<String, dynamic> toJson() => {
    'protocol': protocol.name,
    'address': address,
    'name': name,
  };

  @override
  bool operator ==(Object other) =>
      other is Device &&
      other.protocol == protocol &&
      other.address == address &&
      other.name == name;

  @override
  int get hashCode => Object.hash(protocol, address, name);
}
