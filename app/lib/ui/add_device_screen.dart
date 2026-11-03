import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/device.dart';
import '../drivers/istrip/istrip_protocol.dart';
import '../drivers/wiz/wiz_transport.dart';
import '../state/providers.dart';
import 'widgets/device_card.dart';

/// Recherche les lampes BLE et les ampoules WiZ à proximité.
class AddDeviceScreen extends ConsumerStatefulWidget {
  const AddDeviceScreen({super.key});

  @override
  ConsumerState<AddDeviceScreen> createState() => _AddDeviceScreenState();
}

class _AddDeviceScreenState extends ConsumerState<AddDeviceScreen> {
  static final _istripService = Guid(IStripProtocol.serviceUuid);

  final _wizBulbs = <WizBulbInfo>[];
  List<ScanResult> _bleResults = [];
  StreamSubscription<List<ScanResult>>? _scanSub;
  StreamSubscription<WizBulbInfo>? _wizSub;
  BluetoothAdapterState _adapter = BluetoothAdapterState.unknown;
  StreamSubscription<BluetoothAdapterState>? _adapterSub;
  bool _wizSearching = false;
  bool _showAllBle = false;
  String? _bleError;

  @override
  void initState() {
    super.initState();
    _scanSub = FlutterBluePlus.onScanResults.listen((results) {
      if (mounted) setState(() => _bleResults = results);
    });
    _adapterSub = FlutterBluePlus.adapterState.listen((state) {
      if (!mounted) return;
      final turnedOn =
          state == BluetoothAdapterState.on &&
          _adapter != BluetoothAdapterState.on;
      setState(() => _adapter = state);
      if (turnedOn) _scanBle();
    });
    _searchWiz();
  }

  @override
  void dispose() {
    _scanSub?.cancel();
    _wizSub?.cancel();
    _adapterSub?.cancel();
    FlutterBluePlus.stopScan();
    super.dispose();
  }

  Future<void> _scanBle() async {
    setState(() => _bleError = null);
    try {
      await FlutterBluePlus.startScan(
        timeout: const Duration(seconds: 10),
        // Android 12+ : BLUETOOTH_SCAN est déclaré `neverForLocation`, la
        // localisation n'est donc pas nécessaire.
        androidCheckLocationServices: false,
      );
    } catch (e) {
      if (mounted) setState(() => _bleError = '$e');
    }
  }

  void _searchWiz() {
    _wizSub?.cancel();
    setState(() {
      _wizBulbs.clear();
      _wizSearching = true;
    });
    _wizSub = WizTransport().discover().listen(
      (bulb) => setState(() => _wizBulbs.add(bulb)),
      onError: (_) {},
      onDone: () {
        if (mounted) setState(() => _wizSearching = false);
      },
    );
  }

  bool _isIStrip(ScanResult r) =>
      r.advertisementData.serviceUuids.contains(_istripService) ||
      r.device.platformName.startsWith(IStripProtocol.namePrefix);

  Future<void> _add(
    DeviceProtocol protocol,
    String address,
    String name,
  ) async {
    final chosen = await askName(context, initial: name);
    if (chosen == null || !mounted) return;
    await ref
        .read(devicesProvider.notifier)
        .add(Device(protocol: protocol, address: address, name: chosen));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('$chosen ajouté')));
    Navigator.of(context).pop();
  }

  Future<void> _addWizByIp() async {
    final ip = await askName(
      context,
      initial: '192.168.1.',
      title: "Adresse IP de l'ampoule",
    );
    if (ip == null || !mounted) return;
    if (InternetAddress.tryParse(ip) == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Adresse IP invalide')));
      return;
    }
    await _add(DeviceProtocol.wiz, ip, 'Ampoule WiZ');
  }

  @override
  Widget build(BuildContext context) {
    final known = {
      for (final d in ref.watch(devicesProvider).value ?? const <Device>[])
        d.id,
    };
    final istrip = _bleResults.where(_isIStrip).toList();
    final others = _bleResults
        .where((r) => !_isIStrip(r) && r.device.platformName.isNotEmpty)
        .toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Ajouter un appareil')),
      body: RefreshIndicator(
        onRefresh: () async {
          _searchWiz();
          await _scanBle();
        },
        child: ListView(
          padding: const EdgeInsets.only(bottom: 32),
          children: [
            _SectionHeader(
              icon: Icons.bluetooth,
              title: 'Lampes Bluetooth (iStrip+)',
              trailing: StreamBuilder<bool>(
                stream: FlutterBluePlus.isScanning,
                initialData: false,
                builder: (_, snap) =>
                    _RefreshButton(busy: snap.data!, onPressed: _scanBle),
              ),
            ),
            if (_adapter == BluetoothAdapterState.off)
              ListTile(
                leading: const Icon(Icons.bluetooth_disabled),
                title: const Text('Le Bluetooth est désactivé'),
                trailing: FilledButton.tonal(
                  onPressed: FlutterBluePlus.turnOn,
                  child: const Text('Activer'),
                ),
              ),
            if (_bleError != null)
              ListTile(
                leading: const Icon(Icons.error_outline),
                title: const Text('Recherche Bluetooth impossible'),
                subtitle: Text(_bleError!),
              ),
            for (final r in istrip) _bleTile(r, known, recommended: true),
            if (istrip.isEmpty && _adapter == BluetoothAdapterState.on)
              const _Hint(
                'Allume la lampe et ferme l\'app iStrip+ : la lampe '
                "n'accepte qu'une connexion à la fois.",
              ),
            if (others.isNotEmpty)
              SwitchListTile(
                title: const Text('Afficher les autres appareils Bluetooth'),
                subtitle: const Text(
                  'Si ta lampe ne s\'annonce pas comme iStrip+.',
                ),
                value: _showAllBle,
                onChanged: (v) => setState(() => _showAllBle = v),
              ),
            if (_showAllBle)
              for (final r in others) _bleTile(r, known, recommended: false),
            const Divider(height: 32),
            _SectionHeader(
              icon: Icons.wifi,
              title: 'Ampoules Wi‑Fi (WiZ)',
              trailing: _RefreshButton(
                busy: _wizSearching,
                onPressed: _searchWiz,
              ),
            ),
            for (final bulb in _wizBulbs)
              _tile(
                icon: Icons.lightbulb,
                title: 'Ampoule WiZ',
                subtitle: '${bulb.ip} · ${bulb.mac}',
                added: known.contains(
                  Device.idFor(DeviceProtocol.wiz, bulb.ip),
                ),
                onTap: () => _add(
                  DeviceProtocol.wiz,
                  bulb.ip,
                  'Ampoule ${bulb.mac.substring(bulb.mac.length - 4)}',
                ),
              ),
            if (_wizBulbs.isEmpty && !_wizSearching)
              const _Hint(
                'Aucune ampoule trouvée. Le téléphone doit être sur le même '
                'Wi‑Fi que les ampoules, configurées avec l\'app WiZ.',
              ),
            ListTile(
              leading: const Icon(Icons.edit_note),
              title: const Text('Ajouter une ampoule WiZ par adresse IP'),
              onTap: _addWizByIp,
            ),
          ],
        ),
      ),
    );
  }

  Widget _bleTile(
    ScanResult r,
    Set<String> known, {
    required bool recommended,
  }) {
    final name = r.device.platformName.isEmpty
        ? r.device.remoteId.str
        : r.device.platformName;
    return _tile(
      icon: recommended ? Icons.wb_twilight : Icons.bluetooth,
      title: name,
      subtitle: '${r.device.remoteId.str} · ${r.rssi} dBm',
      added: known.contains(
        Device.idFor(DeviceProtocol.istrip, r.device.remoteId.str),
      ),
      onTap: () => _add(
        DeviceProtocol.istrip,
        r.device.remoteId.str,
        recommended ? 'Lampe coucher de soleil' : name,
      ),
    );
  }

  Widget _tile({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool added,
    required VoidCallback onTap,
  }) => ListTile(
    leading: Icon(icon),
    title: Text(title),
    subtitle: Text(subtitle),
    trailing: added
        ? const Chip(label: Text('Ajouté'))
        : const Icon(Icons.add_circle_outline),
    onTap: added ? null : onTap,
  );
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.icon,
    required this.title,
    required this.trailing,
  });

  final IconData icon;
  final String title;
  final Widget trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 8, 4),
    child: Row(
      children: [
        Icon(icon, size: 20, color: Theme.of(context).colorScheme.primary),
        const SizedBox(width: 12),
        Expanded(
          child: Text(title, style: Theme.of(context).textTheme.titleMedium),
        ),
        trailing,
      ],
    ),
  );
}

class _Hint extends StatelessWidget {
  const _Hint(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    child: Text(text, style: Theme.of(context).textTheme.bodySmall),
  );
}

/// Bouton de relance, remplacé par un indicateur pendant la recherche.
class _RefreshButton extends StatelessWidget {
  const _RefreshButton({required this.busy, required this.onPressed});

  final bool busy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => busy
      ? const Padding(
          padding: EdgeInsets.all(14),
          child: SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        )
      : IconButton(
          tooltip: 'Relancer la recherche',
          onPressed: onPressed,
          icon: const Icon(Icons.refresh),
        );
}
