import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/device.dart';
import '../../state/providers.dart';
import '../light_screen.dart';
import '../theme.dart';
import 'ambiance.dart';
import 'light_colors.dart';

IconData deviceIcon(DeviceProtocol protocol) => switch (protocol) {
  DeviceProtocol.istrip => Icons.wb_twilight,
  DeviceProtocol.wiz => Icons.lightbulb_outline,
};

/// Une lumière de la maison : son nom, son état, et l'ampoule qui l'allume.
/// La ligne se teinte de la couleur réelle de la lumière, à proportion de sa
/// luminosité.
class DeviceTile extends ConsumerWidget {
  const DeviceTile({super.key, required this.device});

  final Device device;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(lightProvider(device.id));
    final controller = ref.read(lightProvider(device.id).notifier);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final light = view.light;
    final reachable = view.status == LinkStatus.connected;
    final glow = glowOf(light, reachable: reachable);
    final color = glow.color;
    final reduce = MediaQuery.disableAnimationsOf(context);

    return Material(
      color: scheme.surfaceContainer,
      borderRadius: BorderRadius.circular(Radii.row),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => LightScreen(device: device)),
        ),
        onLongPress: () => showDeviceMenu(context, ref, device),
        child: AnimatedContainer(
          duration: reduce ? Duration.zero : const Duration(milliseconds: 250),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.centerRight,
              end: Alignment.centerLeft,
              colors: [
                color.withValues(alpha: 0.30 * glow.strength),
                color.withValues(alpha: 0),
              ],
              stops: const [0, 0.75],
            ),
          ),
          padding: const EdgeInsets.fromLTRB(20, 16, 12, 16),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      device.name,
                      style: text.titleMedium,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      statusLabel(view),
                      style: text.bodySmall?.copyWith(
                        color: view.status == LinkStatus.error
                            ? scheme.error
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              BulbButton(
                icon: deviceIcon(device.protocol),
                color: color,
                strength: glow.strength,
                busy: view.status == LinkStatus.connecting,
                label: '${light.on ? 'Éteindre' : 'Allumer'} ${device.name}',
                onPressed: view.status == LinkStatus.error
                    ? controller.connect
                    : () {
                        HapticFeedback.selectionClick();
                        controller.update(light.copyWith(on: !light.on));
                      },
                errorIcon: view.status == LinkStatus.error,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// L'interrupteur d'une lumière : un disque qui prend sa couleur et rayonne
/// quand elle est allumée.
class BulbButton extends StatelessWidget {
  const BulbButton({
    super.key,
    required this.icon,
    required this.color,
    required this.strength,
    required this.label,
    required this.onPressed,
    this.busy = false,
    this.errorIcon = false,
    this.size = 56,
  });

  final IconData icon;
  final Color color;
  final double strength;
  final String label;
  final VoidCallback onPressed;
  final bool busy;
  final bool errorIcon;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final lit = strength > 0;
    final reduce = MediaQuery.disableAnimationsOf(context);
    final fill = lit ? color : scheme.surfaceContainerHigh;
    return Semantics(
      button: true,
      label: errorIcon ? 'Reconnecter' : label,
      child: GestureDetector(
        onTap: busy ? null : onPressed,
        child: AnimatedContainer(
          duration: reduce ? Duration.zero : const Duration(milliseconds: 250),
          curve: Curves.easeOutCubic,
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: fill,
            border: lit ? null : Border.all(color: scheme.outline),
            boxShadow: [
              if (lit)
                BoxShadow(
                  color: color.withValues(alpha: 0.6 * strength),
                  blurRadius: 28 * strength,
                  spreadRadius: 2 * strength,
                ),
            ],
          ),
          child: busy
              ? Padding(
                  padding: EdgeInsets.all(size * 0.32),
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: scheme.onSurfaceVariant,
                  ),
                )
              : Icon(
                  errorIcon ? Icons.refresh : icon,
                  size: size * 0.42,
                  color: lit ? inkOn(fill) : scheme.onSurfaceVariant,
                ),
        ),
      ),
    );
  }
}

String statusLabel(LightView view) => switch (view.status) {
  LinkStatus.connecting => 'Connexion…',
  LinkStatus.error => 'Injoignable, touche pour réessayer',
  LinkStatus.connected when !view.light.on => 'Éteinte',
  LinkStatus.connected when view.light.effect != null =>
    'Effet ${view.light.effect!.name}',
  LinkStatus.connected => 'Allumée à ${view.light.brightness} %',
};

Future<void> showDeviceMenu(
  BuildContext context,
  WidgetRef ref,
  Device device,
) {
  return showModalBottomSheet<void>(
    context: context,
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    device.name,
                    style: Theme.of(sheet).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${device.protocol.label}, ${device.address}',
                    style: Theme.of(sheet).textTheme.bodySmall?.copyWith(
                      color: Theme.of(sheet).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              leading: const Icon(Icons.refresh),
              title: const Text('Reconnecter'),
              onTap: () {
                Navigator.pop(sheet);
                ref.read(lightProvider(device.id).notifier).connect();
              },
            ),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              leading: const Icon(Icons.edit_outlined),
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
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              leading: Icon(
                Icons.delete_outline,
                color: Theme.of(sheet).colorScheme.error,
              ),
              title: Text(
                'Retirer de la maison',
                style: TextStyle(color: Theme.of(sheet).colorScheme.error),
              ),
              onTap: () {
                Navigator.pop(sheet);
                Navigator.of(context).popUntil((route) => route.isFirst);
                ref.read(devicesProvider.notifier).remove(device.id);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('${device.name} retirée')),
                );
              },
            ),
          ],
        ),
      ),
    ),
  );
}

/// Demande un nom (ou une adresse), ou `null` si l'utilisateur annule.
Future<String?> askName(
  BuildContext context, {
  required String initial,
  String title = 'Nommer la lumière',
  String action = 'Enregistrer',
  TextInputType keyboard = TextInputType.text,
}) => showModalBottomSheet<String>(
  context: context,
  isScrollControlled: true,
  builder: (_) => _NameSheet(
    initial: initial,
    title: title,
    action: action,
    keyboard: keyboard,
  ),
);

class _NameSheet extends StatefulWidget {
  const _NameSheet({
    required this.initial,
    required this.title,
    required this.action,
    required this.keyboard,
  });

  final String initial;
  final String title;
  final String action;
  final TextInputType keyboard;

  @override
  State<_NameSheet> createState() => _NameSheetState();
}

class _NameSheetState extends State<_NameSheet> {
  late final _controller = TextEditingController(text: widget.initial)
    ..selection = TextSelection(
      baseOffset: 0,
      extentOffset: widget.keyboard == TextInputType.text
          ? widget.initial.length
          : 0,
    );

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
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      24,
      0,
      24,
      24 + MediaQuery.viewInsetsOf(context).bottom,
    ),
    child: SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.title, style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 16),
          TextField(
            controller: _controller,
            autofocus: true,
            keyboardType: widget.keyboard,
            textCapitalization: TextCapitalization.sentences,
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 16),
          FilledButton(onPressed: _submit, child: Text(widget.action)),
        ],
      ),
    ),
  );
}
