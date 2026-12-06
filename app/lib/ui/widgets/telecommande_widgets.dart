import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../telecommande/client.dart';
import '../theme.dart';

/// Pavé tactile façon ordinateur portable : un doigt bouge le pointeur, une
/// touche clique, deux doigts défilent, une touche à deux doigts revient.
///
/// Un rail sur le bord droit défile aussi, pour qui ne veut pas de gestes à
/// deux doigts (les flèches du rail se répètent quand on les maintient).
class PaveTactile extends StatefulWidget {
  const PaveTactile({super.key, required this.client, this.sensibilite = 1.6});

  final ClientTelecommande client;

  /// Pixels de l'écran Veilleuse par pixel du téléphone, à vitesse lente.
  final double sensibilite;

  @override
  State<PaveTactile> createState() => _PaveTactileState();
}

class _PaveTactileState extends State<PaveTactile> {
  double _dx = 0, _dy = 0;
  Offset _defilement = Offset.zero;
  Timer? _envoi;
  bool _touche = false;

  // Doigts posés, suivis à la main : une touche à deux doigts sans bouger
  // ne déclenche aucun geste de Flutter (ni glissé, ni pincement).
  final _poses = <int>{};
  int _doigtsMax = 0;
  double _trajet = 0;
  DateTime _debut = DateTime.now();

  @override
  void dispose() {
    _envoi?.cancel();
    super.dispose();
  }

  /// Accélération douce : les petits gestes restent précis, un geste rapide
  /// traverse l'écran.
  double _gain(Offset delta) =>
      widget.sensibilite * (1 + (delta.distance / 12).clamp(0, 1.5));

  /// Regroupe les mouvements : un message toutes les 16 ms au plus.
  void _bouger(Offset delta) {
    final g = _gain(delta);
    _dx += delta.dx * g;
    _dy += delta.dy * g;
    _envoi ??= Timer(const Duration(milliseconds: 16), () {
      _envoi = null;
      widget.client.souris(_dx, _dy);
      _dx = 0;
      _dy = 0;
    });
  }

  void _deuxDoigts(Offset delta) {
    _defilement += delta;
    const seuil = 60.0;
    if (_defilement.dy.abs() >= seuil &&
        _defilement.dy.abs() >= _defilement.dx.abs()) {
      // Deux doigts qui montent : on descend dans la page, comme sur un écran.
      widget.client.defiler(
        _defilement.dy < 0 ? Sens.bas : Sens.haut,
        force: 0.6,
      );
      _defilement = Offset.zero;
    } else if (_defilement.dx.abs() >= seuil) {
      widget.client.defiler(
        _defilement.dx < 0 ? Sens.droite : Sens.gauche,
        force: 0.6,
      );
      _defilement = Offset.zero;
    }
  }

  void _pose(PointerDownEvent e) {
    if (!_touche) setState(() => _touche = true);
    if (_poses.isEmpty) {
      _debut = DateTime.now();
      _trajet = 0;
      _doigtsMax = 0;
    }
    _poses.add(e.pointer);
    _doigtsMax = math.max(_doigtsMax, _poses.length);
  }

  /// Le clic et la touche à deux doigts se décident ici, au lever, d'après
  /// la durée et le trajet. Avant le 6/12, le clic passait par le `onTap` de
  /// Flutter, perdu dès que le doigt bougeait un peu (entre 18 et 36 px, ni
  /// toucher ni glissé) : le pavé semblait ne pas cliquer.
  void _leve(PointerEvent e) {
    _poses.remove(e.pointer);
    if (_poses.isNotEmpty) return;
    final court = DateTime.now().difference(_debut).inMilliseconds < 350;
    if (court && _trajet < 24 && e is PointerUpEvent) {
      if (_doigtsMax >= 2) {
        HapticFeedback.lightImpact();
        widget.client.touche(Touche.retour);
      } else {
        HapticFeedback.selectionClick();
        widget.client.clic();
      }
    }
    _defilement = Offset.zero;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final reduce = MediaQuery.disableAnimationsOf(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(Radii.panel),
      child: ColoredBox(
        color: scheme.surfaceContainer,
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                label: 'Pavé tactile',
                hint:
                    'Glisser pour bouger le pointeur, toucher pour cliquer, '
                    'deux doigts pour défiler.',
                child: Listener(
                  onPointerDown: _pose,
                  onPointerMove: (e) => _trajet += e.delta.distance,
                  onPointerUp: _leve,
                  onPointerCancel: _leve,
                  child: GestureDetector(
                    key: const Key('pave-tactile'),
                    behavior: HitTestBehavior.opaque,
                    onScaleUpdate: (d) => d.pointerCount >= 2
                        ? _deuxDoigts(d.focalPointDelta)
                        : _bouger(d.focalPointDelta),
                    onScaleEnd: (_) => _defilement = Offset.zero,
                    // Le rappel des gestes s'efface au premier contact.
                    child: AnimatedOpacity(
                      opacity: _touche ? 0 : 1,
                      duration: reduce
                          ? Duration.zero
                          : const Duration(milliseconds: 300),
                      child: Center(
                        child: ExcludeSemantics(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.touch_app_outlined,
                                size: 32,
                                color: scheme.onSurfaceVariant,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Glisser, toucher',
                                style: text.bodyMedium?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            _RailDefilement(client: widget.client),
          ],
        ),
      ),
    );
  }
}

/// Bord droit du pavé : glisser dessus défile, ses flèches aussi.
class _RailDefilement extends StatefulWidget {
  const _RailDefilement({required this.client});

  final ClientTelecommande client;

  @override
  State<_RailDefilement> createState() => _RailDefilementState();
}

class _RailDefilementState extends State<_RailDefilement> {
  double _cumul = 0;

  void _glisser(DragUpdateDetails d) {
    _cumul += d.delta.dy;
    const seuil = 40.0;
    if (_cumul.abs() < seuil) return;
    // Le doigt monte : on descend dans la page.
    widget.client.defiler(_cumul < 0 ? Sens.bas : Sens.haut, force: 0.5);
    HapticFeedback.selectionClick();
    _cumul = 0;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      key: const Key('rail-defilement'),
      behavior: HitTestBehavior.opaque,
      onVerticalDragUpdate: _glisser,
      onVerticalDragEnd: (_) => _cumul = 0,
      child: Container(
        width: 64,
        // Un filet suffit à séparer le rail du pavé.
        decoration: BoxDecoration(
          border: Border(left: BorderSide(color: scheme.outline)),
        ),
        child: Column(
          children: [
            BoutonRond(
              icone: Icons.keyboard_arrow_up_rounded,
              libelle: 'Défiler vers le haut',
              repete: true,
              plat: true,
              onAppui: () => widget.client.defiler(Sens.haut),
            ),
            Expanded(
              child: Center(
                child: Container(
                  width: 4,
                  height: 48,
                  decoration: BoxDecoration(
                    color: scheme.outline,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
            BoutonRond(
              icone: Icons.keyboard_arrow_down_rounded,
              libelle: 'Défiler vers le bas',
              repete: true,
              plat: true,
              onAppui: () => widget.client.defiler(Sens.bas),
            ),
          ],
        ),
      ),
    );
  }
}

/// Croix et OK en un seul disque, comme le pavé cliquable d'une
/// télécommande : pour les applis faites pour la télécommande.
class Croix extends StatelessWidget {
  const Croix({super.key, required this.client});

  final ClientTelecommande client;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, contraintes) {
        final d = math.min(
          320.0,
          math.min(contraintes.maxWidth, contraintes.maxHeight),
        );
        Widget fleche(Touche t, IconData icone, String nom) => BoutonRond(
          icone: icone,
          libelle: nom,
          taille: 72,
          plat: true,
          onAppui: () => client.touche(t),
        );
        return Center(
          child: Container(
            width: d,
            height: d,
            decoration: BoxDecoration(
              color: scheme.surfaceContainer,
              shape: BoxShape.circle,
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Align(
                  alignment: Alignment.topCenter,
                  child: fleche(
                    Touche.haut,
                    Icons.keyboard_arrow_up_rounded,
                    'Haut',
                  ),
                ),
                Align(
                  alignment: Alignment.bottomCenter,
                  child: fleche(
                    Touche.bas,
                    Icons.keyboard_arrow_down_rounded,
                    'Bas',
                  ),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: fleche(
                    Touche.gauche,
                    Icons.keyboard_arrow_left_rounded,
                    'Gauche',
                  ),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: fleche(
                    Touche.droite,
                    Icons.keyboard_arrow_right_rounded,
                    'Droite',
                  ),
                ),
                SizedBox.square(
                  dimension: d * 0.36,
                  child: FilledButton(
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      client.touche(Touche.ok);
                    },
                    style: FilledButton.styleFrom(
                      shape: const CircleBorder(),
                      padding: EdgeInsets.zero,
                    ),
                    child: const Text('OK'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Bouton rond de la télécommande ; [repete] : maintenu, il se répète.
/// [plat] : sans fond, posé sur une surface (rail, croix).
class BoutonRond extends StatefulWidget {
  const BoutonRond({
    super.key,
    required this.icone,
    required this.libelle,
    required this.onAppui,
    this.taille = 56,
    this.repete = false,
    this.plat = false,
  });

  final IconData icone;
  final String libelle;
  final VoidCallback onAppui;
  final double taille;
  final bool repete;
  final bool plat;

  @override
  State<BoutonRond> createState() => _BoutonRondState();
}

class _BoutonRondState extends State<BoutonRond> {
  Timer? _repetition;

  void _debut() {
    if (!widget.repete) return;
    _repetition = Timer.periodic(
      const Duration(milliseconds: 350),
      (_) => widget.onAppui(),
    );
  }

  void _fin() {
    _repetition?.cancel();
    _repetition = null;
  }

  @override
  void dispose() {
    _fin();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    void appui() {
      HapticFeedback.selectionClick();
      widget.onAppui();
    }

    final icone = Icon(widget.icone);
    return Listener(
      onPointerDown: (_) => _debut(),
      onPointerUp: (_) => _fin(),
      onPointerCancel: (_) => _fin(),
      child: SizedBox.square(
        dimension: widget.taille,
        child: widget.plat
            ? IconButton(
                tooltip: widget.libelle,
                iconSize: widget.taille * 0.5,
                onPressed: appui,
                icon: icone,
              )
            : IconButton.filledTonal(
                tooltip: widget.libelle,
                iconSize: widget.taille * 0.42,
                onPressed: appui,
                icon: icone,
              ),
      ),
    );
  }
}
