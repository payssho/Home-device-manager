import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../projecteur/decouverte.dart';
import '../projecteur/memoire_projecteur.dart';
import '../projecteur/telecommande_client.dart';
import '../state/providers.dart';
import 'theme.dart';

/// Crée le client de télécommande. Remplaçable dans les tests.
final telecommandeProvider = Provider<TelecommandeProjecteur Function()>(
  (ref) =>
      () => TelecommandeProjecteur(nomTelephone: 'Galaxy S25'),
);

final memoireProjecteurProvider = Provider(
  (ref) => MemoireProjecteur(SharedPreferencesAsync()),
);

/// Recherche des projecteurs sur le réseau. Remplaçable dans les tests.
final chercheurProjecteursProvider =
    Provider<Future<List<ProjecteurTrouve>> Function()>(
      (ref) => chercherProjecteurs,
    );

void openProjecteur(BuildContext context) => Navigator.of(context)
    .push(MaterialPageRoute<void>(builder: (_) => const ProjecteurScreen()));

/// Télécommande du projecteur (lanceur Veilleuse) : pavé tactile pour le
/// pointeur, boutons de défilement, croix, retour, accueil, volume.
class ProjecteurScreen extends ConsumerStatefulWidget {
  const ProjecteurScreen({super.key});

  @override
  ConsumerState<ProjecteurScreen> createState() => _ProjecteurScreenState();
}

enum _Mode { souris, croix }

class _ProjecteurScreenState extends ConsumerState<ProjecteurScreen> {
  late final TelecommandeProjecteur _client = ref.read(telecommandeProvider)();
  late final MemoireProjecteur _memoire = ref.read(memoireProjecteurProvider);
  StreamSubscription<EtatLiaison>? _abonnement;
  EtatLiaison _etat = EtatLiaison.deconnecte;
  _Mode _mode = _Mode.souris;
  String? _hote;
  List<ProjecteurTrouve>? _trouves;
  bool _recherche = false;

  @override
  void initState() {
    super.initState();
    _abonnement = _client.etats.listen((e) {
      if (!mounted) return;
      setState(() => _etat = e);
      if (e == EtatLiaison.connecte && _hote != null) {
        _memoire.ecrire(hote: _hote!, jeton: _client.jeton);
      }
    });
    _reprendre();
  }

  @override
  void dispose() {
    _abonnement?.cancel();
    _client.dispose();
    super.dispose();
  }

  /// Se reconnecte au dernier projecteur, sinon le cherche.
  Future<void> _reprendre() async {
    final (:hote, :jeton) = await _memoire.lire();
    if (hote != null) {
      await _connecter(hote, jeton: jeton);
    } else {
      await _chercher();
    }
  }

  Future<void> _chercher() async {
    setState(() => _recherche = true);
    final trouves = await ref.read(chercheurProjecteursProvider)();
    if (!mounted) return;
    setState(() {
      _recherche = false;
      _trouves = trouves;
    });
    if (trouves.length == 1 && _etat != EtatLiaison.connecte) {
      await _connecter(trouves.single.hote);
    }
  }

  Future<void> _connecter(String hote, {String? jeton}) async {
    _hote = hote;
    try {
      await _client.connecter(hote, jeton: jeton);
    } on Object {
      if (mounted) _signaler('Projecteur injoignable à $hote.');
    }
  }

  Future<void> _oublier() async {
    await _client.fermer();
    await _memoire.oublier();
    setState(() {
      _hote = null;
      _etat = EtatLiaison.deconnecte;
    });
    await _chercher();
  }

  Future<void> _envoyerLampes() async {
    final lampes = await ref.read(devicesProvider.future);
    try {
      await _client.envoyerLampes(lampes);
      _signaler('${lampes.length} lumière(s) envoyée(s) au projecteur.');
    } on Object {
      _signaler('Envoi impossible : projecteur déconnecté.');
    }
  }

  void _signaler(String texte) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(texte)));

  @override
  Widget build(BuildContext context) {
    final connecte = _etat == EtatLiaison.connecte;
    return Scaffold(
      appBar: AppBar(
        title: Text(_client.nomProjecteur ?? 'Projecteur'),
        actions: [
          if (connecte)
            PopupMenuButton<String>(
              tooltip: 'Plus',
              onSelected: (v) => switch (v) {
                'lampes' => _envoyerLampes(),
                _ => _oublier(),
              },
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'lampes',
                  child: Text('Envoyer mes lumières'),
                ),
                PopupMenuItem(
                  value: 'oublier',
                  child: Text('Oublier ce projecteur'),
                ),
              ],
            ),
        ],
      ),
      body: SafeArea(
        child: switch (_etat) {
          EtatLiaison.connecte => _Telecommande(
            client: _client,
            mode: _mode,
            onMode: (m) => setState(() => _mode = m),
          ),
          EtatLiaison.codeDemande || EtatLiaison.mauvaisCode => _SaisieCode(
            faux: _etat == EtatLiaison.mauvaisCode,
            onCode: _client.donnerCode,
          ),
          EtatLiaison.connexion => const Center(
            child: CircularProgressIndicator(),
          ),
          _ => _Recherche(
            recherche: _recherche,
            trouves: _trouves,
            refuse: _etat == EtatLiaison.refuse,
            onChercher: _chercher,
            onConnecter: _connecter,
          ),
        },
      ),
    );
  }
}

/// Avant la connexion : projecteurs trouvés, ou adresse à saisir.
class _Recherche extends StatefulWidget {
  const _Recherche({
    required this.recherche,
    required this.trouves,
    required this.refuse,
    required this.onChercher,
    required this.onConnecter,
  });

  final bool recherche;
  final List<ProjecteurTrouve>? trouves;
  final bool refuse;
  final VoidCallback onChercher;
  final ValueChanged<String> onConnecter;

  @override
  State<_Recherche> createState() => _RechercheState();
}

class _RechercheState extends State<_Recherche> {
  final _adresse = TextEditingController();

  @override
  void dispose() {
    _adresse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final trouves = widget.trouves ?? const [];
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      children: [
        Text(
          widget.refuse
              ? 'Le projecteur a refusé la connexion. Réessaie.'
              : 'Le projecteur doit être allumé, sur le même Wi‑Fi, avec la '
                    'télécommande activée.',
          style: theme.textTheme.bodyLarge?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 16),
        for (final p in trouves)
          ListTile(
            leading: const Icon(Icons.videocam_outlined),
            title: Text(p.nom),
            subtitle: Text(p.hote),
            onTap: () => widget.onConnecter(p.hote),
          ),
        if (widget.trouves != null && trouves.isEmpty && !widget.recherche)
          Text('Aucun projecteur trouvé.', style: theme.textTheme.bodyMedium),
        const SizedBox(height: 16),
        TextField(
          controller: _adresse,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Adresse IP du projecteur',
            hintText: '192.168.1.42',
          ),
          onSubmitted: (v) {
            if (v.trim().isNotEmpty) widget.onConnecter(v.trim());
          },
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: FilledButton.tonalIcon(
                onPressed: widget.recherche ? null : widget.onChercher,
                icon: widget.recherche
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.search),
                label: const Text('Chercher'),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: () {
                final v = _adresse.text.trim();
                if (v.isNotEmpty) widget.onConnecter(v);
              },
              child: const Text('Se connecter'),
            ),
          ],
        ),
      ],
    );
  }
}

/// Premier contact : le code à 4 chiffres affiché sur le mur.
class _SaisieCode extends StatefulWidget {
  const _SaisieCode({required this.faux, required this.onCode});

  final bool faux;
  final ValueChanged<String> onCode;

  @override
  State<_SaisieCode> createState() => _SaisieCodeState();
}

class _SaisieCodeState extends State<_SaisieCode> {
  final _code = TextEditingController();

  @override
  void didUpdateWidget(_SaisieCode ancien) {
    super.didUpdateWidget(ancien);
    if (widget.faux) _code.clear();
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _valider() {
    if (_code.text.length == 4) widget.onCode(_code.text);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Code du projecteur', style: theme.textTheme.headlineSmall),
          const SizedBox(height: 8),
          Text(
            widget.faux
                ? 'Ce n’est pas le bon code. Regarde le mur et réessaie.'
                : 'Un code à 4 chiffres s’affiche sur le mur.',
            style: theme.textTheme.bodyLarge?.copyWith(
              color: widget.faux
                  ? theme.colorScheme.error
                  : theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 24),
          TextField(
            controller: _code,
            autofocus: true,
            keyboardType: TextInputType.number,
            maxLength: 4,
            textAlign: TextAlign.center,
            style: theme.textTheme.displayMedium,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(counterText: ''),
            onChanged: (v) {
              if (v.length == 4) _valider();
            },
          ),
          const Spacer(),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _valider,
              child: const Text('Valider'),
            ),
          ),
        ],
      ),
    );
  }
}

/// La télécommande elle-même.
class _Telecommande extends StatelessWidget {
  const _Telecommande({
    required this.client,
    required this.mode,
    required this.onMode,
  });

  final TelecommandeProjecteur client;
  final _Mode mode;
  final ValueChanged<_Mode> onMode;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Column(
        children: [
          SegmentedButton<_Mode>(
            segments: const [
              ButtonSegment(
                value: _Mode.souris,
                icon: Icon(Icons.mouse_outlined),
                label: Text('Souris'),
              ),
              ButtonSegment(
                value: _Mode.croix,
                icon: Icon(Icons.gamepad_outlined),
                label: Text('Croix'),
              ),
            ],
            selected: {mode},
            onSelectionChanged: (s) => onMode(s.single),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: Row(
              children: [
                Expanded(
                  child: mode == _Mode.souris
                      ? PaveTactile(client: client)
                      : _Croix(client: client),
                ),
                const SizedBox(width: 12),
                _Defilement(client: client),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _BarreBas(client: client),
        ],
      ),
    );
  }
}

/// Pavé tactile façon PC : un doigt déplace le pointeur (plus vite quand on
/// glisse vite), une touche clique, deux doigts font défiler dans les quatre
/// sens (les rangées de Netflix), une touche à deux doigts fait Retour.
class PaveTactile extends StatefulWidget {
  const PaveTactile({super.key, required this.client, this.sensibilite = 1.6});

  final TelecommandeProjecteur client;

  /// Pixels du projecteur par pixel du téléphone, à vitesse lente.
  final double sensibilite;

  @override
  State<PaveTactile> createState() => _PaveTactileState();
}

class _PaveTactileState extends State<PaveTactile> {
  double _dx = 0, _dy = 0;
  Offset _defilement = Offset.zero;
  Timer? _envoi;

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

  /// Accélération douce, comme un pavé de portable : les petits gestes
  /// restent précis, un geste rapide traverse l'écran.
  double _gain(Offset delta) {
    final vitesse = delta.distance;
    return widget.sensibilite * (1 + (vitesse / 12).clamp(0, 1.5));
  }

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
    if (_poses.isEmpty) {
      _debut = DateTime.now();
      _trajet = 0;
      _doigtsMax = 0;
    }
    _poses.add(e.pointer);
    _doigtsMax = math.max(_doigtsMax, _poses.length);
  }

  void _leve(PointerEvent e) {
    _poses.remove(e.pointer);
    if (_poses.isNotEmpty) return;
    final court = DateTime.now().difference(_debut).inMilliseconds < 350;
    if (_doigtsMax >= 2 && court && _trajet < 24) {
      HapticFeedback.lightImpact();
      widget.client.touche(Touche.retour);
    }
    _defilement = Offset.zero;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      label: 'Pavé tactile',
      child: Listener(
        onPointerDown: _pose,
        onPointerMove: (e) => _trajet += e.delta.distance,
        onPointerUp: _leve,
        onPointerCancel: _leve,
        child: GestureDetector(
          key: const Key('pave-tactile'),
          behavior: HitTestBehavior.opaque,
          onTap: () {
            // Le premier doigt d'une touche à deux doigts n'est pas un clic.
            if (_doigtsMax >= 2) return;
            HapticFeedback.selectionClick();
            widget.client.clic();
          },
          onScaleUpdate: (d) => d.pointerCount >= 2
              ? _deuxDoigts(d.focalPointDelta)
              : _bouger(d.focalPointDelta),
          onScaleEnd: (_) => _defilement = Offset.zero,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainer,
              borderRadius: BorderRadius.circular(Radii.panel),
              border: Border.all(color: theme.colorScheme.outline),
            ),
            child: Align(
              alignment: Alignment.bottomLeft,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: DefaultTextStyle.merge(
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  child: const Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _Geste(Icons.touch_app_outlined, 'Toucher pour cliquer'),
                      _Geste(
                        Icons.swipe_vertical_outlined,
                        'Deux doigts pour défiler',
                      ),
                      _Geste(
                        Icons.undo_rounded,
                        'Toucher à deux doigts pour revenir',
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Une ligne du rappel des gestes, discrète, en bas du pavé.
class _Geste extends StatelessWidget {
  const _Geste(this.icone, this.texte);

  final IconData icone;
  final String texte;

  @override
  Widget build(BuildContext context) {
    final couleur = Theme.of(context).colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icone, size: 16, color: couleur),
          const SizedBox(width: 8),
          Text(texte),
        ],
      ),
    );
  }
}

/// Croix et OK, pour les applis faites pour la télécommande.
class _Croix extends StatelessWidget {
  const _Croix({required this.client});

  final TelecommandeProjecteur client;

  @override
  Widget build(BuildContext context) {
    Widget fleche(Touche t, IconData icone, String nom) => _Bouton(
      icone: icone,
      libelle: nom,
      taille: 72,
      onAppui: () => client.touche(t),
    );
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          fleche(Touche.haut, Icons.keyboard_arrow_up, 'Haut'),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              fleche(Touche.gauche, Icons.keyboard_arrow_left, 'Gauche'),
              const SizedBox(width: 8),
              SizedBox.square(
                dimension: 88,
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
              const SizedBox(width: 8),
              fleche(Touche.droite, Icons.keyboard_arrow_right, 'Droite'),
            ],
          ),
          fleche(Touche.bas, Icons.keyboard_arrow_down, 'Bas'),
        ],
      ),
    );
  }
}

/// Boutons de défilement : maintenus, ils défilent en continu.
class _Defilement extends StatelessWidget {
  const _Defilement({required this.client});

  final TelecommandeProjecteur client;

  @override
  Widget build(BuildContext context) {
    Widget bouton(Sens s, IconData icone, String nom) => _Bouton(
      icone: icone,
      libelle: nom,
      taille: 64,
      repete: true,
      onAppui: () => client.defiler(s),
    );
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        bouton(
          Sens.haut,
          Icons.keyboard_double_arrow_up,
          'Défiler vers le haut',
        ),
        const SizedBox(height: 8),
        bouton(
          Sens.bas,
          Icons.keyboard_double_arrow_down,
          'Défiler vers le bas',
        ),
        const SizedBox(height: 24),
        bouton(
          Sens.gauche,
          Icons.keyboard_double_arrow_left,
          'Défiler vers la gauche',
        ),
        const SizedBox(height: 8),
        bouton(
          Sens.droite,
          Icons.keyboard_double_arrow_right,
          'Défiler vers la droite',
        ),
      ],
    );
  }
}

/// Retour, accueil, lecture, volume, applis, texte : à portée de pouce.
class _BarreBas extends StatelessWidget {
  const _BarreBas({required this.client});

  final TelecommandeProjecteur client;

  @override
  Widget build(BuildContext context) {
    Widget touche(
      Touche t,
      IconData icone,
      String nom, {
      bool repete = false,
    }) => _Bouton(
      icone: icone,
      libelle: nom,
      taille: 56,
      repete: repete,
      onAppui: () => client.touche(t),
    );
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            touche(Touche.retour, Icons.arrow_back, 'Retour'),
            touche(Touche.accueil, Icons.home_outlined, 'Accueil'),
            touche(Touche.lecture, Icons.play_arrow_outlined, 'Lecture'),
            touche(
              Touche.volumeMoins,
              Icons.volume_down_outlined,
              'Baisser le volume',
              repete: true,
            ),
            touche(
              Touche.volumePlus,
              Icons.volume_up_outlined,
              'Monter le volume',
              repete: true,
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: FilledButton.tonalIcon(
                onPressed: () => _ouvrirApplis(context),
                icon: const Icon(Icons.apps),
                label: const Text('Applis'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton.tonalIcon(
                onPressed: () => _ouvrirTexte(context),
                icon: const Icon(Icons.keyboard_outlined),
                label: const Text('Écrire'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _ouvrirApplis(BuildContext context) =>
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (context) => FutureBuilder(
          future: client.applis(),
          builder: (context, instantane) {
            final liste = instantane.data;
            if (instantane.hasError) {
              return const Padding(
                padding: EdgeInsets.all(24),
                child: Text('Liste indisponible.'),
              );
            }
            if (liste == null) {
              return const Padding(
                padding: EdgeInsets.all(48),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            return ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * 0.7,
              ),
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final a in liste)
                    ListTile(
                      title: Text(a.nom),
                      onTap: () {
                        client.lancer(a.paquet);
                        Navigator.of(context).pop();
                      },
                    ),
                ],
              ),
            );
          },
        ),
      );

  Future<void> _ouvrirTexte(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (context) => Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        0,
        24,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: TextField(
        autofocus: true,
        textInputAction: TextInputAction.send,
        decoration: const InputDecoration(
          labelText: 'Texte à écrire sur le projecteur',
          helperText: 'Choisis d’abord le champ de recherche sur le mur.',
        ),
        onSubmitted: (v) async {
          final ok = await client.ecrire(v).catchError((_) => false);
          if (!context.mounted) return;
          Navigator.of(context).pop();
          if (!ok) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Aucun champ de texte choisi.')),
            );
          }
        },
      ),
    ),
  );
}

/// Bouton rond de la télécommande ; [repete] : maintenu, il se répète.
class _Bouton extends StatefulWidget {
  const _Bouton({
    required this.icone,
    required this.libelle,
    required this.onAppui,
    this.taille = 56,
    this.repete = false,
  });

  final IconData icone;
  final String libelle;
  final VoidCallback onAppui;
  final double taille;
  final bool repete;

  @override
  State<_Bouton> createState() => _BoutonState();
}

class _BoutonState extends State<_Bouton> {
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
    return Listener(
      onPointerDown: (_) => _debut(),
      onPointerUp: (_) => _fin(),
      onPointerCancel: (_) => _fin(),
      child: SizedBox.square(
        dimension: widget.taille,
        child: IconButton.filledTonal(
          tooltip: widget.libelle,
          iconSize: widget.taille * 0.45,
          onPressed: () {
            HapticFeedback.selectionClick();
            widget.onAppui();
          },
          icon: Icon(widget.icone),
        ),
      ),
    );
  }
}
