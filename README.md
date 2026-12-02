# Home device manager

Application Android (Flutter) pour piloter les appareils de la maison depuis le téléphone, sans cloud ni compte.

| Appareil | Liaison | État |
| --- | --- | --- |
| Lampes et rubans iStrip+ (lampe coucher de soleil…) | Bluetooth LE, commandes AES | Pris en charge |
| Ampoules WiZ | Wi‑Fi local, JSON sur UDP 38899 | Pris en charge |
| Récepteur audio SONRU | Bluetooth classique | Prévu |
| Box télé (OS maison) | Wi‑Fi, hub sur la box | Prévu, dans un autre dépôt |
| Projecteur HY300 Pro (lanceur Veilleuse) | Wi‑Fi, TCP 8765, mDNS `_veilleuse._tcp` | Télécommande |

## Fonctionnalités

- Ajout des appareils par recherche Bluetooth et Wi‑Fi, ou par adresse IP pour une ampoule WiZ.
- Allumer et éteindre depuis l'accueil.
- Écran de contrôle : couleur (roue et couleurs rapides), luminosité, effets intégrés et leur vitesse.
- Renommer, reconnecter, supprimer un appareil (appui long sur sa carte).
- Télécommande du projecteur (bouton caméra de l'accueil) : pavé tactile pour le pointeur, boutons de défilement (maintenus, ils défilent en continu), mode croix avec OK, retour, accueil, lecture, volume, liste des applis, saisie de texte, envoi des lumières au projecteur. Premier contact : code à 4 chiffres affiché sur le mur. Le serveur vit dans le lanceur du projecteur (dépôt Smart-TV-config, ADR 0027).

## Installer l'APK

Chaque push lance le workflow **App mobile**, qui analyse, teste et construit l'APK. Il se télécharge dans l'onglet *Actions* de GitHub, sous l'artefact `ma-maison-apk`. Sur le téléphone, autorise l'installation d'applications de sources inconnues pour l'installer.

## Démo web

`lib/demo/main_demo.dart` lance la vraie interface avec des lumières simulées, pour tester sans téléphone :

```bash
cd app
flutter run -d chrome -t lib/demo/main_demo.dart
```

## Développer

```bash
cd app
flutter pub get
flutter test          # tests des protocoles, du contrôleur et des écrans
flutter run           # téléphone Android branché, débogage USB activé
```

Structure de `app/lib` :

- `core/` : modèles (`Device`, `LightState`), indépendants de Flutter.
- `drivers/` : un dossier par protocole, derrière l'interface `LightDriver`. Le format des trames est isolé dans `*_protocol.dart`, testable sans matériel.
- `data/` : stockage des appareils sur le téléphone.
- `state/` : providers Riverpod. `LightController` fusionne les commandes rapides (curseurs) pour ne pas saturer la lampe.
- `ui/` : écrans.

Ajouter un type d'appareil : une valeur dans `DeviceProtocol`, un driver qui implémente `LightDriver`, une ligne dans `driverFactoryProvider`, puis sa détection dans `add_device_screen.dart`.

## Crédits et licences

- Protocole iStrip+ décodé par [istrip_plus_HA](https://github.com/vakintosh/istrip_plus_HA) (MIT).
- Bluetooth via [flutter_blue_plus](https://pub.dev/packages/flutter_blue_plus) : gratuit pour un usage personnel, licence payante pour un usage commercial. Sa licence prévoit un envoi d'informations à la compilation (nom et version de l'app).
