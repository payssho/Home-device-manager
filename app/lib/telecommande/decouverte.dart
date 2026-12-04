import 'dart:async';

import 'package:flutter/services.dart';
import 'package:multicast_dns/multicast_dns.dart';

/// Un écran Veilleuse (projecteur, plus tard la box télé) annoncé sur le
/// réseau local.
class EcranTrouve {
  const EcranTrouve({required this.nom, required this.hote});

  final String nom;
  final String hote;
}

/// Cherche les écrans Veilleuse qui s'annoncent en mDNS (`_veilleuse._tcp`).
///
/// Android jette les paquets multicast tant qu'aucune appli ne tient un
/// « verrou multicast » : on le prend le temps de la recherche
/// (`MainActivity.kt`).
Future<List<EcranTrouve>> chercherEcrans({
  Duration duree = const Duration(seconds: 3),
}) async {
  const canal = MethodChannel('maison/multicast');
  final trouves = <String, EcranTrouve>{};
  final client = MDnsClient();
  try {
    await canal.invokeMethod<void>('prendre');
  } on Object {
    // Pas d'Android (tests, web) : on cherche quand même.
  }
  try {
    await client.start();
    const service = '_veilleuse._tcp.local';
    await for (final ptr in client.lookup<PtrResourceRecord>(
      ResourceRecordQuery.serverPointer(service),
      timeout: duree,
    )) {
      await for (final srv in client.lookup<SrvResourceRecord>(
        ResourceRecordQuery.service(ptr.domainName),
        timeout: duree,
      )) {
        await for (final ip in client.lookup<IPAddressResourceRecord>(
          ResourceRecordQuery.addressIPv4(srv.target),
          timeout: duree,
        )) {
          final nom = ptr.domainName.split('.').first;
          trouves[ip.address.address] = EcranTrouve(
            nom: nom,
            hote: ip.address.address,
          );
        }
      }
    }
  } on Object {
    // Réseau absent ou multicast refusé : la saisie de l'adresse reste.
  } finally {
    client.stop();
    try {
      await canal.invokeMethod<void>('rendre');
    } on Object {
      // Idem.
    }
  }
  return trouves.values.toList();
}
