import 'dart:async';

import 'package:moonfin/fluxer/gaming/fluxer_gaming.dart';

/// Las pruebas van en modo clásico: el modo Gaming fija el menú a la izquierda.
/// Las suyas lo encienden con `FluxerGaming.available = true`.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  FluxerGaming.available = false;
  await testMain();
}
