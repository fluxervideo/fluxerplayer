// FluxerPlayer: con el plugin de Moonfin en el servidor, en cuentas de Fluxer
// no se lee ni se sube ningún ajuste: todo se queda en el aparato. Así no se
// mezcla con el Moonfin oficial del mismo usuario (el plugin solo acepta sus
// perfiles y sus claves, no se puede guardar aparte).

import 'hub/fluxer_servers.dart';

/// Claves del perfil de Moonfin que se leen y se suben en cuentas de Fluxer:
/// ninguna.
const fluxerSyncedKeys = <String>{};

/// ¿Cuenta de Fluxer? Entonces la sincronización no lee ni sube nada.
bool get fluxerAppearanceOnlySync => FluxerServers.activeIsFluxer;

/// El perfil que se sube, sin nada en cuentas de Fluxer.
Map<String, dynamic> fluxerFilterProfile(Map<String, dynamic> profile) =>
    fluxerAppearanceOnlySync
        ? {for (final e in profile.entries) if (fluxerSyncedKeys.contains(e.key)) e.key: e.value}
        : profile;
