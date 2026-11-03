import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../core/device.dart';

/// Stocke les appareils enregistrés sur le téléphone.
class DeviceRepository {
  DeviceRepository(this._prefs);

  static const _key = 'devices.v1';

  final SharedPreferencesAsync _prefs;

  Future<List<Device>> load() async {
    final raw = await _prefs.getString(_key);
    if (raw == null) return [];
    final list = jsonDecode(raw) as List<dynamic>;
    return [
      for (final item in list) Device.fromJson(item as Map<String, dynamic>),
    ];
  }

  Future<void> save(List<Device> devices) =>
      _prefs.setString(_key, jsonEncode([for (final d in devices) d.toJson()]));
}
