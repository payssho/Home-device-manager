import 'package:flex_color_picker/flex_color_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/device.dart';
import '../core/light_state.dart';
import '../state/providers.dart';
import 'theme.dart';
import 'widgets/ambiance.dart';
import 'widgets/device_tile.dart';
import 'widgets/dimmer.dart';
import 'widgets/light_colors.dart';

/// Teintes proposées d'un geste ; la roue reste disponible pour le reste.
const _presets = [
  ('Bougie', Rgb(255, 147, 41)),
  ('Coucher de soleil', Rgb(255, 64, 0)),
  ('Framboise', Rgb(255, 0, 80)),
  ('Violet', Rgb(160, 0, 255)),
  ('Bleu nuit', Rgb(0, 90, 255)),
  ('Lagon', Rgb(0, 220, 200)),
  ('Vert', Rgb(40, 255, 40)),
  ('Blanc', Rgb.white),
];

class LightScreen extends ConsumerStatefulWidget {
  const LightScreen({super.key, required this.device});

  final Device device;

  @override
  ConsumerState<LightScreen> createState() => _LightScreenState();
}

class _LightScreenState extends ConsumerState<LightScreen> {
  late bool _showEffects =
      ref.read(lightProvider(widget.device.id)).light.effect != null;

  @override
  Widget build(BuildContext context) {
    final provider = lightProvider(widget.device.id);
    // L'appareil à jour (après un renommage depuis cet écran).
    final device = ref.watch(deviceProvider(widget.device.id)) ?? widget.device;
    final view = ref.watch(provider);
    final controller = ref.read(provider.notifier);
    final light = view.light;
    final theme = Theme.of(context);
    final reachable = view.status == LinkStatus.connected;
    final glow = glowOf(light, reachable: reachable);
    final dimmerHeight = (MediaQuery.sizeOf(context).height * 0.42).clamp(
      200.0,
      400.0,
    );
    void update(LightState next) => controller.update(next);

    return Scaffold(
      body: Ambiance(
        glows: [glow],
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Row(
                  children: [
                    const BackButton(),
                    const Spacer(),
                    IconButton(
                      tooltip: 'Options',
                      onPressed: () => showDeviceMenu(context, ref, device),
                      icon: const Icon(Icons.more_horiz),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: CustomScrollView(
                  slivers: [
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              device.name,
                              style: theme.textTheme.headlineMedium,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              statusLabel(view),
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: view.status == LinkStatus.error
                                    ? theme.colorScheme.error
                                    : theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            if (view.status == LinkStatus.error) ...[
                              const SizedBox(height: 16),
                              _Unreachable(
                                device: device,
                                detail: view.error,
                                onRetry: controller.connect,
                              ),
                            ],
                            const Spacer(),
                            const SizedBox(height: 24),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Dimmer(
                                  value: light.brightness.clamp(1, 100),
                                  color: glow.color,
                                  lit: glow.strength > 0,
                                  height: dimmerHeight,
                                  onChanged: (v) => update(
                                    light.copyWith(on: true, brightness: v),
                                  ),
                                ),
                                const SizedBox(width: 32),
                                Flexible(
                                  child: _PowerColumn(
                                    light: light,
                                    glow: glow,
                                    busy: view.status == LinkStatus.connecting,
                                    onToggle: () {
                                      HapticFeedback.selectionClick();
                                      update(light.copyWith(on: !light.on));
                                    },
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              _ControlPanel(
                showEffects: _showEffects,
                onMode: (effects) => setState(() => _showEffects = effects),
                child: _showEffects
                    ? _Effects(
                        effects: controller.effects,
                        light: light,
                        onChanged: update,
                      )
                    : _Colors(light: light, onChanged: update),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// La valeur lue en grand, et l'interrupteur juste dessous, sous le pouce.
class _PowerColumn extends StatelessWidget {
  const _PowerColumn({
    required this.light,
    required this.glow,
    required this.busy,
    required this.onToggle,
  });

  final LightState light;
  final Glow glow;
  final bool busy;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // La valeur en grand, seule : le variateur dit déjà ce qu'elle règle.
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            light.on ? '${light.brightness} %' : 'Éteinte',
            style: text.displayMedium,
          ),
        ),
        const SizedBox(height: 32),
        BulbButton(
          icon: Icons.power_settings_new,
          color: glow.color,
          strength: glow.strength,
          busy: busy,
          size: 72,
          label: light.on ? 'Éteindre' : 'Allumer',
          onPressed: onToggle,
        ),
      ],
    );
  }
}

class _Unreachable extends StatelessWidget {
  const _Unreachable({
    required this.device,
    required this.detail,
    required this.onRetry,
  });

  final Device device;
  final String? detail;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hint = switch (device.protocol) {
      DeviceProtocol.istrip =>
        "Vérifie que la lampe est branchée, à portée, et que l'app iStrip+ "
            "est fermée : la lampe n'accepte qu'une connexion à la fois.",
      DeviceProtocol.wiz =>
        "Vérifie que l'ampoule est alimentée et que le téléphone est sur le "
            'même Wi‑Fi.',
    };
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 8, 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(Radii.row),
        border: Border.all(color: theme.colorScheme.error),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Text(hint, style: theme.textTheme.bodyMedium),
          ),
          if (detail != null && detail!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4, right: 8),
              child: Text(
                detail!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: onRetry,
              child: const Text('Reconnecter'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Le panneau du bas : choix couleur ou effet, dans la zone du pouce.
class _ControlPanel extends StatelessWidget {
  const _ControlPanel({
    required this.showEffects,
    required this.onMode,
    required this.child,
  });

  final bool showEffects;
  final ValueChanged<bool> onMode;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainer,
      borderRadius: const BorderRadius.vertical(
        top: Radius.circular(Radii.panel),
      ),
    ),
    padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
    child: SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(
                value: false,
                icon: Icon(Icons.palette_outlined),
                label: Text('Couleur'),
              ),
              ButtonSegment(
                value: true,
                icon: Icon(Icons.waves),
                label: Text('Effets'),
              ),
            ],
            selected: {showEffects},
            onSelectionChanged: (s) => onMode(s.first),
          ),
          const SizedBox(height: 16),
          AnimatedSize(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: child,
          ),
        ],
      ),
    ),
  );
}

class _Colors extends StatelessWidget {
  const _Colors({required this.light, required this.onChanged});

  final LightState light;
  final ValueChanged<LightState> onChanged;

  void _pick(Rgb rgb) => onChanged(
    light.copyWith(
      on: true,
      color: rgb,
      effect: () => null,
      whiteTemperature: () => null,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final current = light.effect == null && light.whiteTemperature == null
        ? light.color
        : null;
    return SizedBox(
      height: 56,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          _Swatch(
            label: 'Choisir sur la roue',
            selected: current != null && !_presets.any((p) => p.$2 == current),
            color: current?.toColor(),
            onTap: () => _openWheel(context),
          ),
          for (final (name, rgb) in _presets)
            _Swatch(
              label: name,
              color: rgb.toColor(),
              selected: current == rgb,
              onTap: () {
                HapticFeedback.selectionClick();
                _pick(rgb);
              },
            ),
        ],
      ),
    );
  }

  Future<void> _openWheel(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Choisir une couleur',
              style: Theme.of(sheet).textTheme.headlineSmall,
            ),
            const SizedBox(height: 16),
            Center(
              child: ColorPicker(
                color: light.color.toColor(),
                onColorChanged: (c) => _pick(c.toRgb()),
                pickersEnabled: const {
                  ColorPickerType.wheel: true,
                  ColorPickerType.primary: false,
                  ColorPickerType.accent: false,
                },
                enableShadesSelection: false,
                wheelDiameter: 260,
                wheelWidth: 24,
                wheelHasBorder: false,
                padding: EdgeInsets.zero,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Pastille de couleur ; la première ouvre la roue.
class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.label,
    required this.selected,
    required this.onTap,
    this.color,
  });

  final String label;
  final Color? color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final wheel = label == 'Choisir sur la roue';
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Tooltip(
        message: label,
        child: Semantics(
          button: true,
          selected: selected,
          label: label,
          child: InkResponse(
            onTap: onTap,
            radius: 28,
            child: Container(
              width: 56,
              height: 56,
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: selected ? scheme.onSurface : Colors.transparent,
                  width: 2,
                ),
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: wheel ? null : color,
                  gradient: wheel
                      ? const SweepGradient(
                          colors: [
                            Color(0xFFFF0000),
                            Color(0xFFFFFF00),
                            Color(0xFF00FF00),
                            Color(0xFF00FFFF),
                            Color(0xFF0000FF),
                            Color(0xFFFF00FF),
                            Color(0xFFFF0000),
                          ],
                        )
                      : null,
                  border: color == null || wheel
                      ? null
                      : Border.all(color: scheme.outline),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Effects extends StatelessWidget {
  const _Effects({
    required this.effects,
    required this.light,
    required this.onChanged,
  });

  final List<LightEffect> effects;
  final LightState light;
  final ValueChanged<LightState> onChanged;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 156),
          child: SingleChildScrollView(
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final effect in effects)
                  ChoiceChip(
                    label: Text(effect.name),
                    selected: light.effect == effect,
                    showCheckmark: false,
                    onSelected: (_) {
                      HapticFeedback.selectionClick();
                      onChanged(light.copyWith(on: true, effect: () => effect));
                    },
                  ),
              ],
            ),
          ),
        ),
        if (light.effect != null) ...[
          const SizedBox(height: 16),
          Row(
            children: [
              Text('Vitesse', style: text.titleSmall),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Slider(
                    value: light.speed.toDouble(),
                    max: 100,
                    label: '${light.speed} %',
                    onChanged: (v) =>
                        onChanged(light.copyWith(speed: v.round())),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}
