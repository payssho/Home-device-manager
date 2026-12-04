# CLAUDE.md

Projet personnel de Marius : app Android (Galaxy S25) pour piloter ses appareils (lampe iStrip+, ampoules WiZ, plus tard récepteur audio et box télé maison). Répondre et écrire l'interface en français.

**L'app vit désormais dans `payssho/Smart-TV-config` (`telephone/`, ADR 0028).** `app/` est une copie recopiée par `scripts/telephone/recopier-dans-hdm.sh` : toute modification se fait là-bas, puis on recopie ici dans une PR.

## Commandes (depuis `app/`)

- `flutter test` : tous les tests. Les protocoles sont vérifiés contre des vecteurs de l'implémentation Python de référence ; le driver WiZ est testé contre une fausse ampoule UDP en local.
- `flutter analyze` et `dart format lib test` : doivent passer (la CI échoue sinon).
- Le SDK Android n'est pas téléchargeable dans l'environnement cloud (dl.google.com bloqué) : l'APK se construit dans GitHub Actions (`.github/workflows/app.yml`, Flutter 3.50.0, copie du workflow `telephone.yml` de Smart-TV-config).

## Architecture

- `LightDriver` (`lib/drivers/light_driver.dart`) : contrat commun. Les drivers appliquent toujours un `LightState` complet, jamais des deltas.
- Protocoles purs dans `*_protocol.dart`, transport à part (BLE via flutter_blue_plus, UDP via `WizTransport`).
- `lightProvider(deviceId)` (autoDispose) garde la connexion ouverte tant qu'un écran l'affiche ; il se reconstruit quand l'appareil est ajouté ou supprimé (`deviceProvider`), pas quand il est renommé.
- Les particularités d'un protocole restent dans son driver (ex. iStrip+ : trame « éteint » sans couleur, noir interdit), jamais dans le contrôleur ou l'UI.
- iStrip+ : écrire sur `ac52` uniquement (`ae01` est le service OTA, qui ignore les commandes). Envoyer `joinGroup` une fois par connexion avant toute commande.
- WiZ : luminosité minimale 10 %, vitesse des scènes 10–200.

## Interface

- Identité « veilleuse » : l'écran s'éclaire de la couleur réelle des lumières (halo `Ambiance`), seul accent fort ; l'ambre sert aux actions. Tokens et échelle typo dans `lib/ui/theme.dart`, jamais de couleur en dur dans un écran.
- Police Bricolage Grotesque (OFL) embarquée en instances statiques : `Bricolage` (texte) et `BricolageDisplay` (titres).
- Actions fréquentes en bas de l'écran (pouce), feuilles du bas plutôt que dialogues. Skills à utiliser : `interface-mobile-soignee`, `frontend-design`, plugin `dart-flutter`.

## Suite prévue

Hub Rust sur la box télé (gRPC + mDNS) qui reprendra les drivers ; l'app parlera alors au hub, avec le BLE direct en secours. L'OS télé vit dans un autre dépôt.
