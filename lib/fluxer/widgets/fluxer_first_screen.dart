// FluxerPlayer: casita o flecha arriba a la izquierda. La primera pantalla
// encima del inicio lleva la casita; las que se abren desde otra, la flecha,
// que vuelve paso a paso hasta esa primera.

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../ui/navigation/destinations.dart';

/// Si la pantalla de [context] es la primera encima del inicio (o no tiene
/// nada debajo). Volver atrás desde ella es ir al inicio.
bool fluxerFirstScreen(BuildContext context) {
  final router = GoRouter.maybeOf(context);
  final settings = ModalRoute.of(context)?.settings;
  if (router == null || settings is! Page) return false;
  final matches = router.routerDelegate.currentConfiguration.matches;
  final index = matches.indexWhere((m) => m.pageKey == settings.key);
  if (index < 0) return false;
  if (index == 0) return true;
  return matches[index - 1].matchedLocation == Destinations.home;
}

/// [Icons.home] en la primera pantalla y [Icons.arrow_back] en las demás.
IconData fluxerBackIcon(BuildContext context) =>
    fluxerFirstScreen(context) ? Icons.home : Icons.arrow_back;
