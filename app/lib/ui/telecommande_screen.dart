import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../state/providers.dart';
import '../telecommande/client.dart';
import '../telecommande/decouverte.dart';
import '../telecommande/memoire.dart';
import 'theme.dart';
import 'widgets/telecommande_widgets.dart';

/// Crée le client de télécommande. Remplaçable dans les tests.
final telecommandeProvider = Provider<ClientTelecommande Function()>(
  (ref) =>
      () => ClientTelecommande(nomTelephone: 'Téléphone'),
);

final memoireTelecommandeProvider = Provider(
  (ref) => MemoireTelecommande(SharedPreferencesAsync()),
);

/// Recherche des écrans Veilleuse sur le réseau. Remplaçable dans les tests.
final chercheurEcransProvider = Provider<Future<List<EcranTrouve>> Function()>(
  (ref) => chercherEcrans,
);

void openTelecommande(BuildContext context) => Navigator.of(context)
    .push(MaterialPageRoute<void>(builder: (_) => const TelecommandeScreen()));

/// Télécommande des écrans Veilleuse (le projecteur aujourd'hui, la box télé
/// demain) : pavé tactile ou croix, et les quelques touches du soir en bas,
/// sous le pouce.
class TelecommandeScreen extends ConsumerStatefulWidget {
  const TelecommandeScreen({super.key});

  @override
  ConsumerState<TelecommandeScreen> createState() => _TelecommandeScreenState();
}

enum _Mode { pave, croix }

class _TelecommandeScreenState extends ConsumerState<TelecommandeScreen>
    with WidgetsBindingObserver {
  late final ClientTelecommande _client = ref.read(telecommandeProvider)();
  late final MemoireTelecommande _memoire = ref.read(
    memoireTelecommandeProvider,
  );
  StreamSubscription<EtatLiaison>? _abonnement;
  EtatLiaison _etat = EtatLiaison.deconnecte;
  _Mode _mode = _Mode.pave;
  String? _hote;
  List<EcranTrouve>? _trouves;
  bool _recherche = false;
  bool _injoignable = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _abonnement = _client.etats.listen((e) {
      if (!mounted) return;
      setState(() => _etat = e);
      if (e == EtatLiaison.connecte && _hote != null) {
        HapticFeedback.mediumImpact();
        _memoire.ecrire(hote: _hote!, jeton: _client.jeton);
      }
    });
    _reprendre();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _abonnement?.cancel();
    _client.dispose();
    super.dispose();
  }

  /// Au retour dans l'app, la liaison a souvent été coupée par Android :
  /// on la reprend sans rien demander.
  /// Si elle a l'air encore ouverte, on vérifie qu'elle répond : une liaison
  /// coupée en silence avalait toutes les touches sans rien dire.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    switch (_etat) {
      case EtatLiaison.deconnecte:
        _reprendre();
      case EtatLiaison.connecte:
        _client.verifier().then((ok) {
          if (!ok && mounted) _reprendre();
        });
      default:
    }
  }

  /// Se reconnecte au dernier écran, sinon le cherche.
  Future<void> _reprendre() async {
    final (:hote, :jeton) = await _memoire.lire();
    if (!mounted) return;
    if (hote != null) {
      await _connecter(hote, jeton: jeton);
    } else {
      await _chercher();
    }
  }

  Future<void> _chercher() async {
    setState(() {
      _recherche = true;
      _injoignable = false;
    });
    final trouves = await ref.read(chercheurEcransProvider)();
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
    setState(() => _injoignable = false);
    try {
      await _client.connecter(hote, jeton: jeton);
    } on Object {
      if (mounted) setState(() => _injoignable = true);
    }
  }

  Future<void> _oublier() async {
    await _client.fermer();
    await _memoire.oublier();
    if (!mounted) return;
    setState(() {
      _hote = null;
      _etat = EtatLiaison.deconnecte;
    });
    await _chercher();
  }

  Future<void> _envoyerLampes() async {
    final lampes = await ref.read(devicesProvider.future);
    var ok = false;
    try {
      ok = await _client.envoyerLampes(lampes);
    } on Object {
      ok = false;
    }
    _signaler(ok ? 'Lumières envoyées' : 'Envoi impossible, écran déconnecté');
  }

  void _signaler(String texte) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(texte)));
  }

  void _plus() => showModalBottomSheet<void>(
    context: context,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.lightbulb_outline),
            title: const Text('Envoyer mes lumières'),
            onTap: () {
              Navigator.of(context).pop();
              _envoyerLampes();
            },
          ),
          ListTile(
            leading: const Icon(Icons.link_off),
            title: const Text('Oublier cet écran'),
            onTap: () {
              Navigator.of(context).pop();
              _oublier();
            },
          ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final connecte = _etat == EtatLiaison.connecte;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: Text(
          connecte ? (_client.nomEcran ?? 'Écran') : 'Télécommande',
          style: text.titleMedium,
        ),
        actions: [
          if (connecte)
            IconButton(
              tooltip: 'Plus',
              onPressed: _plus,
              icon: const Icon(Icons.more_horiz),
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(
        top: false,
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
            injoignable: _injoignable ? _hote : null,
            onChercher: _chercher,
            onConnecter: _connecter,
          ),
        },
      ),
    );
  }
}

/// Avant la connexion : les écrans trouvés, ou l'adresse à saisir.
class _Recherche extends StatelessWidget {
  const _Recherche({
    required this.recherche,
    required this.trouves,
    required this.refuse,
    required this.injoignable,
    required this.onChercher,
    required this.onConnecter,
  });

  final bool recherche;
  final List<EcranTrouve>? trouves;
  final bool refuse;

  /// Adresse qui n'a pas répondu, s'il y en a une.
  final String? injoignable;
  final VoidCallback onChercher;
  final void Function(String hote) onConnecter;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final liste = trouves ?? const <EcranTrouve>[];
    final (titre, detail) = switch (this) {
      _ when recherche => ('Recherche…', null),
      _ when refuse => (
        'Trop d’essais',
        'Relance la recherche pour réessayer.',
      ),
      _ when injoignable != null => (
        'Pas de réponse',
        'L’écran est-il allumé, sur le même Wi‑Fi ?',
      ),
      _ when liste.isEmpty && trouves != null => (
        'Aucun écran trouvé',
        'Allume le projecteur, sur le même Wi‑Fi.',
      ),
      _ => ('Choisir un écran', null),
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Spacer(),
          Icon(Icons.cast_outlined, size: 48, color: scheme.onSurfaceVariant),
          const SizedBox(height: 16),
          Text(
            titre,
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall,
          ),
          if (detail != null) ...[
            const SizedBox(height: 8),
            Text(
              detail,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: 24),
          for (final e in liste)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Material(
                color: scheme.surfaceContainer,
                borderRadius: BorderRadius.circular(Radii.row),
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  minTileHeight: 64,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                  title: Text(e.nom),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => onConnecter(e.hote),
                ),
              ),
            ),
          const Spacer(flex: 2),
          FilledButton(
            onPressed: recherche ? null : onChercher,
            child: const Text('Chercher'),
          ),
          const SizedBox(height: 4),
          TextButton(
            onPressed: () => _saisirAdresse(context),
            child: const Text('Saisir l’adresse'),
          ),
        ],
      ),
    );
  }

  Future<void> _saisirAdresse(BuildContext context) =>
      showModalBottomSheet<void>(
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
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textInputAction: TextInputAction.go,
            decoration: const InputDecoration(hintText: '192.168.1.46'),
            onSubmitted: (v) {
              Navigator.of(context).pop();
              if (v.trim().isNotEmpty) onConnecter(v.trim());
            },
          ),
        ),
      );
}

/// Le code à 4 chiffres affiché sur l'écran Veilleuse, saisi en grand.
class _SaisieCode extends StatefulWidget {
  const _SaisieCode({required this.faux, required this.onCode});

  final bool faux;
  final void Function(String code) onCode;

  @override
  State<_SaisieCode> createState() => _SaisieCodeState();
}

class _SaisieCodeState extends State<_SaisieCode> {
  final _champ = TextEditingController();
  final _focus = FocusNode();

  @override
  void didUpdateWidget(_SaisieCode ancien) {
    super.didUpdateWidget(ancien);
    // Code refusé : on vide pour la nouvelle saisie.
    if (widget.faux && !ancien.faux) {
      HapticFeedback.heavyImpact();
      _champ.clear();
    }
  }

  @override
  void dispose() {
    _champ.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return GestureDetector(
      onTap: _focus.requestFocus,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const Spacer(),
            Text(
              widget.faux ? 'Code faux' : 'Code affiché à l’écran',
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineSmall?.copyWith(
                color: widget.faux ? scheme.error : null,
              ),
            ),
            const SizedBox(height: 32),
            // Un champ invisible reçoit la saisie ; les cases la montrent.
            Stack(
              alignment: Alignment.center,
              children: [
                Opacity(
                  opacity: 0,
                  child: SizedBox(
                    width: 1,
                    child: TextField(
                      key: const Key('code'),
                      controller: _champ,
                      focusNode: _focus,
                      autofocus: true,
                      keyboardType: TextInputType.number,
                      maxLength: 4,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      onChanged: (v) {
                        setState(() {});
                        if (v.length == 4) widget.onCode(v);
                      },
                    ),
                  ),
                ),
                ListenableBuilder(
                  listenable: _champ,
                  builder: (context, _) => Semantics(
                    label: 'Code, ${_champ.text.length} chiffres sur 4',
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (var i = 0; i < 4; i++)
                          _Case(
                            chiffre: i < _champ.text.length
                                ? _champ.text[i]
                                : null,
                            active: i == _champ.text.length,
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const Spacer(flex: 2),
          ],
        ),
      ),
    );
  }
}

class _Case extends StatelessWidget {
  const _Case({required this.chiffre, required this.active});

  final String? chiffre;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 64,
      height: 80,
      margin: const EdgeInsets.symmetric(horizontal: 6),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(Radii.row),
        border: Border.all(
          color: active ? scheme.primary : Colors.transparent,
          width: 2,
        ),
      ),
      child: Text(
        chiffre ?? '',
        style: Theme.of(context).textTheme.displaySmall,
      ),
    );
  }
}

/// Connecté : pavé ou croix, puis les touches du soir sous le pouce.
class _Telecommande extends StatelessWidget {
  const _Telecommande({
    required this.client,
    required this.mode,
    required this.onMode,
  });

  final ClientTelecommande client;
  final _Mode mode;
  final ValueChanged<_Mode> onMode;

  @override
  Widget build(BuildContext context) {
    Widget touche(
      Touche t,
      IconData icone,
      String nom, {
      bool repete = false,
    }) => BoutonRond(
      icone: icone,
      libelle: nom,
      repete: repete,
      onAppui: () => client.touche(t),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Column(
        children: [
          Center(
            child: SegmentedButton<_Mode>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: _Mode.pave,
                  icon: Icon(Icons.touch_app_outlined),
                  tooltip: 'Pavé tactile',
                ),
                ButtonSegment(
                  value: _Mode.croix,
                  icon: Icon(Icons.gamepad_outlined),
                  tooltip: 'Croix',
                ),
              ],
              selected: {mode},
              onSelectionChanged: (s) {
                HapticFeedback.selectionClick();
                onMode(s.single);
              },
            ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: switch (mode) {
              _Mode.pave => PaveTactile(client: client),
              _Mode.croix => Croix(client: client),
            },
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              touche(Touche.retour, Icons.arrow_back_rounded, 'Retour'),
              touche(Touche.accueil, Icons.home_outlined, 'Accueil'),
              touche(Touche.lecture, Icons.play_arrow_rounded, 'Lecture'),
              BoutonRond(
                icone: Icons.keyboard_outlined,
                libelle: 'Écrire',
                onAppui: () => _ouvrirTexte(context),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: () => _ouvrirApplis(context),
                  icon: const Icon(Icons.apps_rounded),
                  label: const Text('Applis'),
                ),
              ),
              const SizedBox(width: 12),
              touche(
                Touche.volumeMoins,
                Icons.volume_down_rounded,
                'Baisser le volume',
                repete: true,
              ),
              const SizedBox(width: 8),
              touche(
                Touche.volumePlus,
                Icons.volume_up_rounded,
                'Monter le volume',
                repete: true,
              ),
            ],
          ),
        ],
      ),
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
                padding: EdgeInsets.fromLTRB(24, 8, 24, 48),
                child: Text('Liste indisponible, écran déconnecté'),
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
                padding: const EdgeInsets.only(bottom: 24),
                children: [
                  for (final a in liste)
                    ListTile(
                      minTileHeight: 56,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 24,
                      ),
                      title: Text(a.nom),
                      onTap: () {
                        HapticFeedback.selectionClick();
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
        decoration: const InputDecoration(hintText: 'Rechercher…'),
        onSubmitted: (v) async {
          final ok = await client.ecrire(v).catchError((_) => false);
          if (!context.mounted) return;
          Navigator.of(context).pop();
          if (!ok) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Choisis d’abord un champ de texte à l’écran'),
              ),
            );
          }
        },
      ),
    ),
  );
}
