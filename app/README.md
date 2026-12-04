# Ma maison, l'app du téléphone

App Android (Flutter) du Galaxy S25, sans cloud ni compte :

- **Lumières** : lampe et rubans iStrip+ (Bluetooth LE), ampoules WiZ (Wi‑Fi). Toucher le rond allume ou éteint, toucher la ligne ouvre la couleur, la luminosité et les effets, appui long pour renommer ou supprimer.
- **Télécommande** des écrans Veilleuse : le projecteur aujourd'hui, la box télé demain. Pavé tactile (un doigt bouge, une touche clique, deux doigts défilent, toucher à deux doigts revient), ou croix et OK. Retour, accueil, lecture, texte, applis, volume. Premier contact : le code à 4 chiffres affiché sur l'écran.

C'est la source de l'app : le dépôt Home-device-manager en reçoit une copie (ADR 0028).

## Installer sur le S25

### Depuis GitHub, sans PC

1. Sur le téléphone, ouvrir les [releases](https://github.com/payssho/Smart-TV-config/releases?q=telephone) et télécharger `ma-maison.apk` de la plus récente.
2. Autoriser l'installation depuis le navigateur. Sur Samsung, couper « Blocage automatique » le temps de l'installation.
3. Au premier lancement, accepter « Appareils à proximité » (Bluetooth).

Une release part à chaque push sur `main` qui touche `telephone/`. Sans clé de signature fixe (voir plus bas), désinstaller l'ancienne version avant d'installer la nouvelle.

### Depuis le PC (Windows)

Flutter 3.50.0 et le SDK Android d'Android Studio installés, S25 branché en USB avec le débogage USB actif :

```powershell
git clone https://github.com/payssho/Smart-TV-config
cd Smart-TV-config\telephone
flutter pub get
flutter run --release
```

## Développer

```sh
cd telephone
flutter test                                        # protocoles, télécommande, écrans
flutter analyze
dart format lib test
flutter run -d chrome -t lib/demo/main_demo.dart    # démo : lumières et projecteur simulés
```

- `core/`, `drivers/`, `data/`, `state/` : lumières (contrat `LightDriver`, un dossier par protocole, trames testées sans matériel).
- `telecommande/` : client TCP 8765 (un JSON par ligne), recherche mDNS `_veilleuse._tcp`, mémoire de l'écran et du jeton. Le serveur de référence est `projecteur/lanceur/.../Serveur.kt` (ADR 0027) : changer les deux dans la même PR.
- `ui/` : écrans. Tokens et typo dans `ui/theme.dart`, jamais de couleur en dur.

## Clé de signature fixe (une fois)

Pour que chaque release s'installe par-dessus la précédente :

```sh
keytool -genkey -v -keystore ma-maison.jks -keyalg RSA -keysize 2048 -validity 10000 -alias ma-maison
```

Puis dans *Settings > Secrets and variables > Actions* du dépôt : `ANDROID_KEYSTORE_BASE64` (le fichier en base64), `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS` (`ma-maison`). Mettre les mêmes dans Home-device-manager. Garder le `.jks` hors du dépôt.

## Crédits

- Protocole iStrip+ : [istrip_plus_HA](https://github.com/vakintosh/istrip_plus_HA) (MIT).
- Bluetooth : [flutter_blue_plus](https://pub.dev/packages/flutter_blue_plus), gratuit pour un usage personnel.
- Police Bricolage Grotesque (OFL, `assets/fonts/OFL.txt`).
