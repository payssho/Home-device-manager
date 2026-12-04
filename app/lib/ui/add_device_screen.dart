import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/device.dart';
import '../drivers/istrip/istrip_protocol.dart';
import '../drivers/wiz/wiz_transport.dart';
import '../state/providers.dart';
import 'theme.dart';
import 'widgets/device_tile.dart';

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
    final chosen = await askName(context, initial: name, action: 'Ajouter');
    if (chosen == null || !mounted) return;
    await ref
        .read(devicesProvider.notifier)
        .add(Device(protocol: protocol, address: address, name: chosen));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('$chosen ajoutée à la maison')));
    Navigator.of(context).pop();
  }

  Future<void> _addWizByIp() async {
    final ip = await askName(
      context,
      initial: '192.168.1.',
      title: "Adresse IP de l'ampoule",
      action: 'Continuer',
      keyboard: const TextInputType.numberWithOptions(decimal: true),
    );
    if (ip == null || !mounted) return;
    if (InternetAddress.tryParse(ip) == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '« $ip » n’est pas une adresse IP. Exemple : 192.168.1.42',
          ),
        ),
      );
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
      appBar: AppBar(),
      body: RefreshIndicator(
        onRefresh: () async {
          _searchWiz();
          await _scanBle();
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
          children: [
            const AddHeader(
              subtitle:
                  'Les lumières proches apparaissent ici. Tire vers le bas '
                  'pour relancer la recherche.',
            ),
            StreamBuilder<bool>(
              stream: FlutterBluePlus.isScanning,
              initialData: false,
              builder: (_, snap) => AddSection(
                title: 'Lampes Bluetooth',
                searching: snap.data!,
                onRefresh: _scanBle,
              ),
            ),
            if (_adapter == BluetoothAdapterState.off)
              AddCard(
                icon: Icons.bluetooth_disabled,
                title: 'Le Bluetooth est coupé',
                subtitle: 'Il faut l’activer pour trouver la lampe.',
                trailing: FilledButton.tonal(
                  onPressed: FlutterBluePlus.turnOn,
                  child: const Text('Activer'),
                ),
              ),
            if (_bleError != null)
              AddCard(
                icon: Icons.error_outline,
                title: 'La recherche Bluetooth a échoué',
                subtitle: _bleError!,
              ),
            for (final r in istrip) _bleTile(r, known, recommended: true),
            if (istrip.isEmpty && _adapter == BluetoothAdapterState.on)
              const AddHint(
                'Allume la lampe et ferme l’app iStrip+ : la lampe '
                'n’accepte qu’une connexion à la fois.',
              ),
            if (others.isNotEmpty)
              SwitchListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                title: const Text('Montrer tous les appareils Bluetooth'),
                subtitle: const Text(
                  'Utile si ta lampe ne s’annonce pas comme iStrip+.',
                ),
                value: _showAllBle,
                onChanged: (v) => setState(() => _showAllBle = v),
              ),
            if (_showAllBle)
              for (final r in others) _bleTile(r, known, recommended: false),
            const SizedBox(height: 24),
            AddSection(
              title: 'Ampoules Wi‑Fi',
              searching: _wizSearching,
              onRefresh: _searchWiz,
            ),
            for (final bulb in _wizBulbs)
              AddCard(
                icon: Icons.lightbulb_outline,
                title: 'Ampoule WiZ',
                subtitle: '${bulb.ip}, ${bulb.mac}',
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
              const AddHint(
                'Aucune ampoule trouvée. Le téléphone doit être sur le même '
                'Wi‑Fi que les ampoules, déjà configurées avec l’app WiZ.',
              ),
            AddCard(
              icon: Icons.dialpad,
              title: 'Saisir l’adresse IP d’une ampoule',
              subtitle: 'Si elle n’apparaît pas dans la recherche.',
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
    return AddCard(
      icon: recommended ? Icons.wb_twilight : Icons.bluetooth,
      title: recommended ? 'Lampe iStrip+' : name,
      subtitle: '$name, signal ${r.rssi} dBm',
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
}

/// Titre de l'écran d'ajout, partagé avec la démo web.
class AddHeader extends StatelessWidget {
  const AddHeader({super.key, required this.subtitle});

  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Ajouter une lumière', style: theme.textTheme.headlineMedium),
          const SizedBox(height: 8),
          Text(
            subtitle,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

/// En-tête d'une famille d'appareils, avec sa recherche en cours.
class AddSection extends StatelessWidget {
  const AddSection({
    super.key,
    required this.title,
    required this.searching,
    required this.onRefresh,
  });

  final String title;
  final bool searching;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 8, bottom: 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            if (searching)
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Text(
                  'Recherche…',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              )
            else
              IconButton(
                tooltip: 'Relancer la recherche',
                onPressed: onRefresh,
                icon: const Icon(Icons.refresh),
              ),
          ],
        ),
        if (searching)
          const Padding(
            padding: EdgeInsets.only(top: 12, right: 8),
            child: LinearProgressIndicator(minHeight: 2),
          ),
      ],
    ),
  );
}

/// Un appareil trouvé, ou une action, sur une ligne arrondie.
class AddCard extends StatelessWidget {
  const AddCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.trailing,
    this.added = false,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget? trailing;
  final bool added;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(Radii.row),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          contentPadding: const EdgeInsets.fromLTRB(16, 4, 12, 4),
          leading: Icon(icon),
          title: Text(title),
          subtitle: Text(subtitle),
          trailing:
              trailing ??
              (added
                  ? Text(
                      'Déjà ajoutée',
                      style: Theme.of(context).textTheme.labelMedium
                          ?.copyWith(color: scheme.onSurfaceVariant),
                    )
                  : onTap == null
                  ? null
                  : Icon(Icons.add, color: scheme.primary)),
          onTap: added ? null : onTap,
        ),
      ),
    );
  }
}

class AddHint extends StatelessWidget {
  const AddHint(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
    child: Text(
      text,
      style: Theme.of(context).textTheme.bodySmall
          ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
    ),
  );
}
