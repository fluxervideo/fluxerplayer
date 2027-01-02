// FluxerPlayer: Configuración propia de FluxerPlayer.

/// Dirección de FluxerHub, donde el cliente acepta el código de la app.
/// Para probar con otro: --dart-define=FLUXER_HUB=…
const String fluxerHubUrl = String.fromEnvironment('FLUXER_HUB', defaultValue: 'https://hub.fluxer.video');
