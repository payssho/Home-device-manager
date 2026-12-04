# Contexte de reprise : app « Ma maison »

Document de passation pour reprendre l'app dans un autre projet Claude. Il résume tout ce qui a été fait et décidé dans le projet Claude « Home device manager » entre le 3 novembre et le 4 décembre 2026. À lire avec `CLAUDE.md` (règles du dépôt) et `README.md`.

Statuts : **Décidé** (ne pas rediscuter sans raison nouvelle), **Proposé** (choix par défaut à confirmer), **À vérifier** (hypothèse non testée sur le matériel).

---

## 1. Qui et comment travailler

- **Marius** (GitHub `payssho`), développeur. Il veut les technos les plus adaptées, même complexes. Pas besoin de simplifier.
- Tout en **français** : réponses, commentaires de code, interface.
- Téléphone : **Samsung Galaxy S25** (Android). PC : Windows, projets dans `C:\Users\mariu\IdeaProjects`, Flutter et SDK Android installés.
- L'agent code, Marius teste sur le vrai matériel et rapporte. Il aime les PR propres, testées, avec CI verte.
- Wi‑Fi accepté pour les appareils et l'app quand c'est plus simple ou moins cher.

## 2. Le but

Une app Android pour piloter les appareils de la maison depuis le S25, **sans cloud ni compte** : lampes, ampoules, plus tard le récepteur audio et la box télé maison. À terme, un hub sur la box télé reprendra les drivers et l'app lui parlera.

## 3. Décisions

| Sujet | Décision | Statut |
| --- | --- | --- |
| Framework | **Flutter** (Dart), Riverpod 3, flutter_blue_plus | Décidé (plan validé le 3 nov. 2026) |
| Architecture cible | Hub **Rust** sur la box télé (gRPC + mDNS) qui reprend les drivers ; l'app parle au hub, BLE direct en secours | Proposé |
| Distribution | APK construit par GitHub Actions ; release GitHub à chaque push sur `main` | Décidé |
| Identité visuelle | « Veilleuse » : l'écran s'éclaire de la couleur réelle des lumières ; ambre pour les actions ; police Bricolage Grotesque | Décidé (refonte du 3 nov.) |
| Ergonomie | Actions fréquentes en bas (pouce), feuilles du bas plutôt que dialogues | Décidé |
| Télé | Projet séparé (dépôt `payssho/Smart-TV-config`, autre projet Claude). Box Amlogic S905X3, OS Linux maison | Hors périmètre ici |

## 4. Appareils et protocoles

| Appareil | Liaison | État dans l'app |
| --- | --- | --- |
| Lampe coucher de soleil (app iStrip+), rubans iStrip+ | Bluetooth LE | Pris en charge, **pas encore testé sur la vraie lampe** |
| Ampoules WiZ | Wi‑Fi local, UDP 38899 | Pris en charge, testé contre une fausse ampoule |
| Projecteur HY300 Pro (lanceur Veilleuse) | TCP 8765 + mDNS | PR #1 ouverte (voir §7) |
| Récepteur SONRU Bluetooth 6.0 (jack/RCA) | Bluetooth classique (sink A2DP) | Prévu. Pas pilotable tel quel : prise connectée ou mod ESP32 |

### iStrip+ (BLE)

Source : [vakintosh/istrip_plus_HA](https://github.com/vakintosh/istrip_plus_HA) (MIT, `docs/ble-protocol.md`). Code : `app/lib/drivers/istrip/`.

- Service `0000ac50-1212-efde-1523-785fedbeda25`, écriture sur **`ac52`** uniquement. `ae01` est le service OTA : il accepte l'écriture et l'ignore.
- Trame de 16 octets chiffrée en **AES-128-ECB**, clé fixe `34 52 2A 5B 7A 6E 49 2C 08 09 0A 9D 8D 2A 23 F8`.
- Octets : 0–3 en-tête `54 52 00 57`, 4 commande (1 = joinGroup, 2 = rgb), 5 groupe (toujours 1), 6 mode d'effet (0 = couleur fixe), 7–9 RGB, 10 luminosité 0–100, 11 vitesse 0–100.
- **`joinGroup` une fois par connexion**, avant toute commande, sinon la lampe ignore tout.
- « Éteint » = trame rgb avec luminosité 0 et sans couleur. Le noir sans effet est lu comme « éteint », donc le driver envoie (1,1,1) à la place.
- La lampe renvoie son état par notification ; le driver s'abonne à toutes les caractéristiques notify/indicate du service.
- Une seule connexion à la fois : **fermer l'app iStrip+** avant d'utiliser Ma maison. Nom annoncé souvent `SSL-XXXXXX`.
- 12 effets intégrés (fondus, respirations, flashs, stroboscopes).

### WiZ (Wi‑Fi)

Code : `app/lib/drivers/wiz/`.

- JSON sur **UDP 38899**, sans compte. `getPilot` pour lire l'état, `setPilot` pour l'appliquer. Découverte par diffusion d'un `getPilot` sur `255.255.255.255`, ou ajout par IP.
- Luminosité minimale **10 %**, vitesse des scènes **10–200** (l'app expose 0–100 et convertit).
- 32 scènes, température de blanc (`temp`) gérée en plus du RGB.
- UDP perd des paquets : 3 tentatives, 800 ms chacune.

## 5. Architecture du code (`app/lib`)

- `core/` : modèles purs (`Device`, `DeviceProtocol`, `LightState`, `Rgb`, `LightEffect`), sans Flutter.
- `drivers/light_driver.dart` : contrat `LightDriver` (`connect`, `readState`, `apply`, `reportedStates`, `dispose`). Les drivers appliquent toujours un **`LightState` complet**, jamais des deltas.
- `drivers/*/*_protocol.dart` : format des trames, testable sans matériel. Transport à part (BLE via flutter_blue_plus, UDP via `WizTransport`).
- `data/device_repository.dart` : appareils enregistrés dans shared_preferences.
- `state/providers.dart` : `devicesProvider`, `deviceProvider(id)`, `driverFactoryProvider`, `lightProvider(id)` (autoDispose : garde la connexion tant qu'un écran l'affiche ; se reconstruit à l'ajout ou la suppression d'un appareil, pas au renommage). `LightController` fusionne les commandes rapides des curseurs pour ne pas saturer la lampe.
- `ui/` : `home_screen` (une ligne par lumière, « Tout éteindre » et « Ajouter » en bas), `light_screen` (variateur vertical, panneau couleurs/effets), `add_device_screen` (recherche BLE + Wi‑Fi, IP manuelle), `theme.dart` (tokens et échelle typo : jamais de couleur en dur dans un écran), `widgets/` (`Ambiance` = halo de couleur, `Dimmer`, etc.).
- `demo/main_demo.dart` : la vraie interface avec trois lumières simulées, pour le web.
- Les particularités d'un protocole restent dans son driver, jamais dans le contrôleur ou l'UI.

**Ajouter un type d'appareil** : une valeur dans `DeviceProtocol`, un driver qui implémente `LightDriver`, une ligne dans `driverFactoryProvider`, sa détection dans `add_device_screen.dart`. Pour un appareil qui n'est pas une lumière (récepteur, projecteur), il faudra un contrat à côté de `LightDriver`.

Android : package `com.payssho.home_device_manager`, nom « Ma maison », permissions `BLUETOOTH_SCAN` (neverForLocation), `BLUETOOTH_CONNECT`, `INTERNET` (+ anciennes permissions jusqu'à SDK 30).

## 6. Builder, tester, lancer

```bash
cd app
flutter pub get
flutter test                  # protocoles (vecteurs de l'implémentation Python), contrôleur, écrans
flutter analyze               # doit passer
dart format lib test          # doit passer (la CI vérifie)
flutter run                   # S25 branché, débogage USB
flutter run -d chrome -t lib/demo/main_demo.dart   # démo web, lumières simulées
```

- **CI** : `.github/workflows/app.yml`, Flutter **3.47.9**, Java 17. Format, analyse, tests, puis APK (artefact `ma-maison-apk`, 30 jours). Sur un push vers `main`, publie la release `v1.0.<n°de run>` avec `ma-maison.apk`.
- **Signature** : la CI signe avec une clé fixe si les secrets `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS` existent, sinon avec la clé debug. Sans clé fixe, il faut désinstaller l'ancienne version avant d'installer la nouvelle.
- **Environnement cloud Claude** : `dl.google.com` est bloqué, donc pas de SDK Android ni d'APK en local ; l'APK se construit dans GitHub Actions. Sur le PC de Marius, tout se construit en local.
- **Installer sur le S25** : release GitHub → `ma-maison.apk` → autoriser les sources inconnues (désactiver « Blocage automatique » Samsung le temps de l'installation) → accepter « Appareils à proximité » au premier lancement.
- Plugin Claude Code `dart-flutter@dart-flutter` déclaré dans `.claude/settings.json`. Skills utilisés pour l'interface : `interface-mobile-soignee`, `frontend-design`.

## 7. État au 4 décembre 2026

Fait et sur `main` :

- v1 de l'app : iStrip+ (BLE + AES) et WiZ (UDP), ajout par recherche ou IP, allumer/éteindre, couleur (roue + couleurs rapides), luminosité, effets et vitesse, renommer/reconnecter/supprimer (appui long).
- Revue de code (10 bugs corrigés) et nettoyage.
- Refonte complète de l'interface « veilleuse », clair et sombre.
- Démo web : <https://claude.ai/artifact/9m1zykMftkoWWjrg9EA9fk>.
- CI + release automatique. Dernière release : [v1.0.7](https://github.com/payssho/Home-device-manager/releases/tag/v1.0.7) (3 nov. 2026).
- 33 tests (iStrip+ 9, WiZ 11, contrôleur 7, écrans 6).

En cours, hors de ce projet :

- **[PR #1](https://github.com/payssho/Home-device-manager/pull/1)** « Télécommande du projecteur » (branche `claude/project-thread-8xvng4`, ouverte le 2 déc. depuis l'autre projet) : écran Projecteur pour le HY300 Pro (pavé tactile, défilement, croix, applis, saisie de texte, envoi des lumières). Client TCP port 8765, un JSON par ligne, appairage par code à 4 chiffres affiché au mur, découverte mDNS `_veilleuse._tcp`. Serveur côté lanceur Veilleuse (dépôt Smart-TV-config, ADR 0027, PR Smart-TV-config#58). CI verte le 3 déc., mergeable. Reste à tester avec le vrai projecteur et le S25.

## 8. Reste à faire

Actions de Marius (réglages GitHub, impossibles depuis l'agent) :

1. **Branche par défaut** : elle est encore `claude/project-thread-7e53j4`. La passer à `main` dans [Settings > Branches](https://github.com/payssho/Home-device-manager/settings/branches), puis supprimer `claude/project-thread-7e53j4` (identique à `main`).
2. **Clé de signature fixe** : créer un keystore (`keytool -genkey -v -keystore release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias ma-maison`), puis ajouter les trois secrets ci-dessus dans Settings > Secrets and variables > Actions (le keystore en base64). Garder le fichier `.jks` en lieu sûr.
3. Décider du sort de la PR #1 après test sur le projecteur.

Tests sur le matériel (À vérifier) :

- Lampe iStrip+ réelle : connexion, `joinGroup`, couleurs, effets, notifications d'état.
- Ampoules WiZ réelles : découverte en diffusion sur la Livebox, latence des curseurs.

Évolutions prévues :

- **Récepteur SONRU** : choisir entre prise connectée (Wi‑Fi, pilotable comme une ampoule) et mod ESP32 (BLE ou Wi‑Fi). Nécessite un contrat d'appareil autre que `LightDriver`.
- **Hub Rust** sur la box télé : reprendre les drivers (bluer pour BLE, UDP WiZ), exposer gRPC, annoncer en mDNS ; l'app passe par le hub, BLE direct en secours.
- Scènes et groupes (plusieurs lumières à la fois), automatisations horaires.
- Généraliser la notion d'appareil au-delà des lumières (projecteur, audio).

## 9. Liens

- Dépôt : <https://github.com/payssho/Home-device-manager>
- Étude de faisabilité (matériel, télé, architecture) : <https://claude.ai/artifact/8rJk3npyxtbpHpWY4RvpoK>
- Démo web : <https://claude.ai/artifact/9m1zykMftkoWWjrg9EA9fk>
- Protocole iStrip+ : <https://github.com/vakintosh/istrip_plus_HA>
- Plugin Flutter officiel pour Claude Code : <https://github.com/flutter/agent-plugins>
- Projet télé : dépôt `payssho/Smart-TV-config` ; notes de passation dans les fichiers du projet Claude (`tele/contexte-projet-tele.md`, `tele/lancement-projet-tele.md`).
