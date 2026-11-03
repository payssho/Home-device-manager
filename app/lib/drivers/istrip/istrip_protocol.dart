import 'dart:typed_data';

import 'package:pointycastle/export.dart';

import '../../core/light_state.dart';

/// Protocole BLE des lampes iStrip+ (lampes coucher de soleil, rubans LED).
///
/// Décodé par le projet MIT https://github.com/vakintosh/istrip_plus_HA
/// (voir son `docs/ble-protocol.md`). Chaque commande est une trame de
/// 16 octets chiffrée en AES-128-ECB avec une clé fixe :
///
/// | Octets | Contenu                                  |
/// | ------ | ---------------------------------------- |
/// | 0–3    | en-tête `54 52 00 57`                    |
/// | 4      | type de commande ([IStripCommand])       |
/// | 5      | groupe, toujours 1                       |
/// | 6      | mode d'effet (0 = couleur fixe)          |
/// | 7–9    | rouge, vert, bleu                        |
/// | 10     | luminosité 0–100                         |
/// | 11     | vitesse 0–100                            |
class IStripProtocol {
  IStripProtocol()
    : _encrypter = ECBBlockCipher(AESEngine())..init(true, KeyParameter(_key)),
      _decrypter = ECBBlockCipher(AESEngine())..init(false, KeyParameter(_key));

  static const serviceUuid = '0000ac50-1212-efde-1523-785fedbeda25';

  /// Caractéristique de commande. Ne jamais écrire sur `ae01` (service OTA) :
  /// la lampe accepte l'écriture et l'ignore silencieusement.
  static const writeCharacteristicUuid = '0000ac52-1212-efde-1523-785fedbeda25';

  /// Les lampes s'annoncent souvent sous le nom `SSL-XXXXXX`.
  static const namePrefix = 'SSL-';

  static const frameLength = 16;

  static final Uint8List _key = Uint8List.fromList(const [
    0x34, 0x52, 0x2A, 0x5B, 0x7A, 0x6E, 0x49, 0x2C, //
    0x08, 0x09, 0x0A, 0x9D, 0x8D, 0x2A, 0x23, 0xF8,
  ]);

  static const _header = [0x54, 0x52, 0x00, 0x57];
  static const _groupId = 1;

  static const effects = [
    LightEffect(1, 'Fondu 7 couleurs'),
    LightEffect(2, 'Fondu 3 couleurs'),
    LightEffect(5, 'Respiration 7 couleurs'),
    LightEffect(6, 'Respiration 3 couleurs'),
    LightEffect(3, 'Respiration rouge'),
    LightEffect(11, 'Respiration verte'),
    LightEffect(7, 'Respiration bleue'),
    LightEffect(9, 'Flash 7 couleurs'),
    LightEffect(10, 'Flash 3 couleurs'),
    LightEffect(4, 'Stroboscope rouge'),
    LightEffect(12, 'Stroboscope vert'),
    LightEffect(8, 'Stroboscope bleu'),
  ];

  final BlockCipher _encrypter;
  final BlockCipher _decrypter;

  /// À envoyer une fois par connexion, avant toute autre commande : sans elle,
  /// la lampe ignore tout le reste.
  Uint8List joinGroup() => _encrypt(_frame(IStripCommand.joinGroup));

  /// Trame pour un état complet : éteint, effet ou couleur fixe.
  Uint8List stateFrame(LightState state) {
    if (!state.on) {
      return _encrypt(_frame(IStripCommand.rgb, brightness: 0));
    }
    // Une couleur noire sans effet serait lue comme « éteint » par la lampe.
    final c = state.color == const Rgb(0, 0, 0) && state.effect == null
        ? const Rgb(1, 1, 1)
        : state.color;
    return _encrypt(
      _frame(
        IStripCommand.rgb,
        mode: state.effect?.id ?? 0,
        r: c.r,
        g: c.g,
        b: c.b,
        brightness: state.brightness,
        speed: state.speed,
      ),
    );
  }

  /// Déchiffre une notification et en extrait l'état, ou `null` si la trame
  /// n'est pas un état valide.
  ///
  /// Une trame « éteint » ne contient ni couleur ni luminosité : on reprend
  /// alors celles de [previous] pour les retrouver au rallumage.
  LightState? parseState(List<int> encrypted, {LightState? previous}) {
    if (encrypted.length != frameLength) return null;
    final p = _decrypter.process(Uint8List.fromList(encrypted));
    for (var i = 0; i < _header.length; i++) {
      if (p[i] != _header[i]) return null;
    }
    final mode = p[6];
    final color = Rgb(p[7], p[8], p[9]);
    if (mode == 0 && color == const Rgb(0, 0, 0)) {
      return (previous ?? const LightState()).copyWith(on: false);
    }
    return LightState(
      color: mode == 0 ? color : (previous?.color ?? Rgb.white),
      brightness: p[10].clamp(0, 100),
      effect: effects.where((e) => e.id == mode).firstOrNull,
      speed: p[11].clamp(0, 100),
    );
  }

  Uint8List _encrypt(Uint8List plain) => _encrypter.process(plain);

  static Uint8List _frame(
    IStripCommand command, {
    int mode = 0,
    int r = 0,
    int g = 0,
    int b = 0,
    int brightness = 0,
    int speed = 100,
  }) {
    final f = Uint8List(frameLength);
    f.setAll(0, _header);
    f[4] = command.code;
    f[5] = _groupId;
    if (command == IStripCommand.joinGroup) return f;
    f[6] = mode;
    f[7] = r;
    f[8] = g;
    f[9] = b;
    f[10] = brightness;
    f[11] = speed;
    return f;
  }
}

/// Types de commande iStrip+ utilisés. L'app officielle en a d'autres :
/// rythme (3), minuterie (4), séquence (5), vitesse (6), luminosité (7).
enum IStripCommand {
  joinGroup(1),
  rgb(2);

  const IStripCommand(this.code);

  final int code;
}
