import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../theme.dart';
import 'light_colors.dart';

/// Variateur vertical, comme un variateur mural : on fait glisser le pouce
/// vers le haut pour monter la lumière. Le remplissage prend la couleur de la
/// lumière ; éteinte, il reste gris.
class Dimmer extends StatefulWidget {
  const Dimmer({
    super.key,
    required this.value,
    required this.color,
    required this.lit,
    required this.onChanged,
    this.min = 1,
    this.height = 300,
  });

  /// Luminosité de [min] à 100.
  final int value;
  final Color color;
  final bool lit;
  final int min;
  final double height;
  final ValueChanged<int> onChanged;

  @override
  State<Dimmer> createState() => _DimmerState();
}

class _DimmerState extends State<Dimmer> {
  static const _width = 120.0;
  int? _dragValue;

  int _valueAt(double dy) {
    final ratio = 1 - (dy / widget.height).clamp(0.0, 1.0);
    return (ratio * 100).round().clamp(widget.min, 100);
  }

  void _set(int value) {
    final previous = _dragValue ?? widget.value;
    if (value == previous) return;
    // Un cran tactile tous les 10 %.
    if (value ~/ 10 != previous ~/ 10) HapticFeedback.selectionClick();
    setState(() => _dragValue = value);
    widget.onChanged(value);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final value = _dragValue ?? widget.value;
    final fill = widget.lit ? widget.color : scheme.outline;
    final ratio = value / 100;
    final fillHeight = widget.height * ratio;
    final labelOnFill = fillHeight > 56;

    return Semantics(
      slider: true,
      label: 'Luminosité',
      value: '$value %',
      increasedValue: '${(value + 10).clamp(widget.min, 100)} %',
      decreasedValue: '${(value - 10).clamp(widget.min, 100)} %',
      onIncrease: () => widget.onChanged((value + 10).clamp(widget.min, 100)),
      onDecrease: () => widget.onChanged((value - 10).clamp(widget.min, 100)),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onVerticalDragStart: (d) => _set(_valueAt(d.localPosition.dy)),
        onVerticalDragUpdate: (d) => _set(_valueAt(d.localPosition.dy)),
        onVerticalDragEnd: (_) => setState(() => _dragValue = null),
        onVerticalDragCancel: () => setState(() => _dragValue = null),
        onTapUp: (d) {
          _set(_valueAt(d.localPosition.dy));
          setState(() => _dragValue = null);
        },
        child: Container(
          width: _width,
          height: widget.height,
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(Radii.panel + 8),
            boxShadow: [
              if (widget.lit)
                BoxShadow(
                  color: widget.color.withValues(alpha: 0.35 * ratio),
                  blurRadius: 48,
                  spreadRadius: -4,
                  offset: const Offset(0, 12),
                ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          alignment: Alignment.bottomCenter,
          child: Stack(
            alignment: Alignment.bottomCenter,
            children: [
              // Pas d'animation pendant le glissement : le doigt mène.
              AnimatedContainer(
                duration: _dragValue != null
                    ? Duration.zero
                    : const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                height: fillHeight,
                width: _width,
                color: fill,
              ),
              // Poignée : un trait au sommet du remplissage.
              Positioned(
                bottom: (fillHeight - 14).clamp(8, widget.height - 14),
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: labelOnFill
                        ? inkOn(fill).withValues(alpha: 0.6)
                        : scheme.onSurfaceVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
