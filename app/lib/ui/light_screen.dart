import 'package:flex_color_picker/flex_color_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/device.dart';
import '../core/light_state.dart';
import '../state/providers.dart';
import 'widgets/device_card.dart';
import 'widgets/light_colors.dart';

const _presets = [
  Rgb(255, 147, 41), // bougie
  Rgb(255, 64, 0), // coucher de soleil
  Rgb(255, 0, 80),
  Rgb(160, 0, 255),
  Rgb(0, 90, 255),
  Rgb(0, 220, 200),
  Rgb(40, 255, 40),
  Rgb.white,
];

class LightScreen extends ConsumerStatefulWidget {
  const LightScreen({super.key, required this.device});

  final Device device;

  @override
  ConsumerState<LightScreen> createState() => _LightScreenState();
}

class _LightScreenState extends ConsumerState<LightScreen> {
  bool _showEffects = false;

  @override
  void initState() {
    super.initState();
    final effect = ref.read(lightProvider(widget.device.id)).light.effect;
    _showEffects = effect != null;
  }

  @override
  Widget build(BuildContext context) {
    final provider = lightProvider(widget.device.id);
    // L'appareil à jour (après un renommage depuis cet écran).
    final device =
        ref
            .watch(devicesProvider)
            .value
            ?.where((d) => d.id == widget.device.id)
            .firstOrNull ??
        widget.device;
    final view = ref.watch(provider);
    final controller = ref.read(provider.notifier);
    final light = view.light;
    final theme = Theme.of(context);
    void update(LightState next) => controller.update(next);

    return Scaffold(
      appBar: AppBar(
        title: Text(device.name),
        actions: [
          if (view.status == LinkStatus.error)
            IconButton(
              tooltip: 'Reconnecter',
              onPressed: controller.connect,
              icon: const Icon(Icons.refresh),
            ),
          IconButton(
            tooltip: 'Options',
            onPressed: () => showDeviceMenu(context, ref, device),
            icon: const Icon(Icons.more_vert),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          if (view.status == LinkStatus.error)
            Card(
              color: theme.colorScheme.errorContainer,
              child: ListTile(
                leading: const Icon(Icons.portable_wifi_off),
                title: const Text('Appareil injoignable'),
                subtitle: Text(view.error ?? ''),
                trailing: TextButton(
                  onPressed: controller.connect,
                  child: const Text('Réessayer'),
                ),
              ),
            ),
          _PowerOrb(
            light: light,
            busy: view.status == LinkStatus.connecting,
            onToggle: () => update(light.copyWith(on: !light.on)),
          ),
          const SizedBox(height: 24),
          _Labeled(
            label: 'Luminosité',
            value: '${light.brightness} %',
            child: Slider(
              value: light.brightness.clamp(1, 100).toDouble(),
              min: 1,
              max: 100,
              onChanged: (v) =>
                  update(light.copyWith(on: true, brightness: v.round())),
            ),
          ),
          const SizedBox(height: 16),
          Center(
            child: SegmentedButton<bool>(
              segments: const [
                ButtonSegment(
                  value: false,
                  icon: Icon(Icons.palette_outlined),
                  label: Text('Couleur'),
                ),
                ButtonSegment(
                  value: true,
                  icon: Icon(Icons.auto_awesome),
                  label: Text('Effets'),
                ),
              ],
              selected: {_showEffects},
              onSelectionChanged: (s) => setState(() => _showEffects = s.first),
            ),
          ),
          const SizedBox(height: 16),
          if (_showEffects)
            _Effects(
              effects: controller.effects,
              light: light,
              onChanged: update,
            )
          else
            _ColorChooser(light: light, onChanged: update),
        ],
      ),
    );
  }
}

class _PowerOrb extends StatelessWidget {
  const _PowerOrb({
    required this.light,
    required this.busy,
    required this.onToggle,
  });

  final LightState light;
  final bool busy;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final glow = displayColor(light);
    final intensity = light.on ? 0.25 + 0.75 * light.brightness / 100 : 0.0;
    return Center(
      child: Semantics(
        button: true,
        label: light.on ? 'Éteindre' : 'Allumer',
        child: GestureDetector(
          onTap: onToggle,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            width: 180,
            height: 180,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: light.on ? glow : scheme.surfaceContainerHighest,
              boxShadow: [
                if (light.on)
                  BoxShadow(
                    color: glow.withValues(alpha: 0.7 * intensity),
                    blurRadius: 60 * intensity + 10,
                    spreadRadius: 12 * intensity,
                  ),
              ],
            ),
            child: busy
                ? const Padding(
                    padding: EdgeInsets.all(72),
                    child: CircularProgressIndicator(),
                  )
                : Icon(
                    Icons.power_settings_new,
                    size: 64,
                    color: light.on
                        ? (glow.computeLuminance() > 0.5
                              ? Colors.black87
                              : Colors.white)
                        : scheme.onSurfaceVariant,
                  ),
          ),
        ),
      ),
    );
  }
}

class _ColorChooser extends StatelessWidget {
  const _ColorChooser({required this.light, required this.onChanged});

  final LightState light;
  final ValueChanged<LightState> onChanged;

  void _pick(Rgb rgb) {
    // Un noir complet éteindrait la lampe iStrip+ : on garde un minimum.
    if (rgb == const Rgb(0, 0, 0)) return;
    onChanged(
      light.copyWith(
        on: true,
        color: rgb,
        effect: () => null,
        whiteTemperature: () => null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      ColorPicker(
        color: light.color.toColor(),
        onColorChanged: (c) => _pick(c.toRgb()),
        pickersEnabled: const {
          ColorPickerType.wheel: true,
          ColorPickerType.primary: false,
          ColorPickerType.accent: false,
        },
        enableShadesSelection: false,
        wheelDiameter: 260,
        wheelWidth: 22,
        wheelHasBorder: false,
        padding: EdgeInsets.zero,
      ),
      const SizedBox(height: 16),
      Wrap(
        spacing: 12,
        runSpacing: 12,
        alignment: WrapAlignment.center,
        children: [
          for (final preset in _presets)
            InkWell(
              customBorder: const CircleBorder(),
              onTap: () => _pick(preset),
              child: CircleAvatar(
                radius: 18,
                backgroundColor: preset.toColor(),
                child: light.effect == null && light.color == preset
                    ? const Icon(Icons.check, color: Colors.black54)
                    : null,
              ),
            ),
        ],
      ),
    ],
  );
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
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final effect in effects)
            ChoiceChip(
              label: Text(effect.name),
              selected: light.effect == effect,
              onSelected: (_) =>
                  onChanged(light.copyWith(on: true, effect: () => effect)),
            ),
        ],
      ),
      if (light.effect != null) ...[
        const SizedBox(height: 16),
        _Labeled(
          label: 'Vitesse',
          value: '${light.speed} %',
          child: Slider(
            value: light.speed.toDouble(),
            max: 100,
            onChanged: (v) => onChanged(light.copyWith(speed: v.round())),
          ),
        ),
      ],
    ],
  );
}

class _Labeled extends StatelessWidget {
  const _Labeled({
    required this.label,
    required this.value,
    required this.child,
  });

  final String label;
  final String value;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            children: [
              Text(label, style: text.titleSmall),
              const Spacer(),
              Text(value, style: text.bodyMedium),
            ],
          ),
        ),
        child,
      ],
    );
  }
}
