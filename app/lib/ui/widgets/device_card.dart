import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/device.dart';
import '../../state/providers.dart';
import '../light_screen.dart';
import 'light_colors.dart';

IconData deviceIcon(DeviceProtocol protocol) => switch (protocol) {
  DeviceProtocol.istrip => Icons.wb_twilight,
  DeviceProtocol.wiz => Icons.lightbulb,
};

class DeviceCard extends ConsumerWidget {
  const DeviceCard({super.key, required this.device});

  final Device device;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(lightProvider(device.id));
    final controller = ref.read(lightProvider(device.id).notifier);
    final theme = Theme.of(context);
    final light = view.light;
    final lit = view.status == LinkStatus.connected && light.on;
    final glow = displayColor(light);

    return Card.filled(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => LightScreen(device: device)),
        ),
        onLongPress: () => showDeviceMenu(context, ref, device),
        child: Ink(
          decoration: BoxDecoration(
            gradient: lit
                ? RadialGradient(
                    center: const Alignment(-0.6, -0.6),
                    radius: 1.2,
                    colors: [glow.withValues(alpha: 0.45), Colors.transparent],
                  )
                : null,
          ),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    deviceIcon(device.protocol),
                    size: 32,
                    color: lit ? glow : theme.colorScheme.onSurfaceVariant,
                  ),
                  const Spacer(),
                  Switch(
                    value: light.on,
                    onChanged: view.status == LinkStatus.error
                        ? null
                        : (on) => controller.update(light.copyWith(on: on)),
                  ),
                ],
              ),
              const Spacer(),
              Text(
                device.name,
                style: theme.textTheme.titleMedium,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 4),
              Text(
                statusLabel(view),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: view.status == LinkStatus.error
                      ? theme.colorScheme.error
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String statusLabel(LightView view) => switch (view.status) {
  LinkStatus.connecting => 'Connexion…',
  LinkStatus.error => 'Injoignable',
  LinkStatus.connected when !view.light.on => 'Éteinte',
  LinkStatus.connected =>
    'Allumée · ${view.light.effect?.name ?? '${view.light.brightness} %'}',
};

Future<void> showDeviceMenu(
  BuildContext context,
  WidgetRef ref,
  Device device,
) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheet) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            title: Text(device.name),
            subtitle: Text('${device.protocol.label} · ${device.address}'),
          ),
          ListTile(
            leading: const Icon(Icons.refresh),
            title: const Text('Reconnecter'),
            onTap: () {
              Navigator.pop(sheet);
              ref.read(lightProvider(device.id).notifier).connect();
            },
          ),
          ListTile(
            leading: const Icon(Icons.edit),
            title: const Text('Renommer'),
            onTap: () async {
              Navigator.pop(sheet);
              final name = await askName(context, initial: device.name);
              if (name != null) {
                await ref
                    .read(devicesProvider.notifier)
                    .rename(device.id, name);
              }
            },
          ),
          ListTile(
            leading: const Icon(Icons.delete_outline),
            title: const Text('Supprimer'),
            onTap: () {
              Navigator.pop(sheet);
              Navigator.of(context).popUntil((route) => route.isFirst);
              ref.read(devicesProvider.notifier).remove(device.id);
            },
          ),
        ],
      ),
    ),
  );
}

/// Demande un nom d'appareil, ou `null` si l'utilisateur annule.
Future<String?> askName(
  BuildContext context, {
  required String initial,
  String title = "Nom de l'appareil",
}) => showDialog<String>(
  context: context,
  builder: (_) => _NameDialog(initial: initial, title: title),
);

class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.initial, required this.title});

  final String initial;
  final String title;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _controller.text.trim();
    if (name.isNotEmpty) Navigator.pop(context, name);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: TextField(
      controller: _controller,
      autofocus: true,
      textCapitalization: TextCapitalization.sentences,
      onSubmitted: (_) => _submit(),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Annuler'),
      ),
      FilledButton(onPressed: _submit, child: const Text('Valider')),
    ],
  );
}
