# Home device manager

Application Android « Ma maison » pour piloter la maison depuis le téléphone, sans cloud ni compte : lampes iStrip+ (Bluetooth LE), ampoules WiZ (Wi‑Fi), télécommande des écrans Veilleuse (projecteur, bientôt la box télé).

> **Source de l'app : [payssho/Smart-TV-config](https://github.com/payssho/Smart-TV-config), dossier `telephone/`** (ADR 0028 de ce dépôt-là). `app/` ici en est une copie, posée par `scripts/telephone/recopier-dans-hdm.sh`. Ne pas modifier `app/` directement : changer `telephone/` là-bas, puis recopier.

| Appareil | Liaison | État |
| --- | --- | --- |
| Lampes et rubans iStrip+ | Bluetooth LE, commandes AES | Pris en charge |
| Ampoules WiZ | Wi‑Fi local, JSON sur UDP 38899 | Pris en charge |
| Projecteur HY300 Pro (lanceur Veilleuse) | Wi‑Fi, TCP 8765, mDNS `_veilleuse._tcp` | Télécommande |
| Box télé (OS maison) | Wi‑Fi, même protocole puis hub Rust | Prévu |
| Récepteur audio SONRU | Bluetooth classique | Prévu |

## Installer l'APK

Chaque push sur `main` qui touche `app/` publie une [release](https://github.com/payssho/Home-device-manager/releases) avec `ma-maison.apk`, à télécharger depuis le téléphone. Détail, build depuis Windows et clé de signature : [app/README.md](app/README.md).

## Suite prévue

Hub Rust sur la box télé (gRPC + mDNS, ADR 0012 de Smart-TV-config), développé ici, qui reprendra les drivers.
