// FluxerPlayer: Rutas propias.

import 'package:go_router/go_router.dart';

import '../ui/navigation/destinations.dart';
import 'app_login/fluxer_profiles_screen.dart';
import 'documents/fluxer_document_screen.dart';
import 'documents/fluxer_documents.dart';

/// Entrada: usuarios guardados o "Entrar con Fluxer" (código aceptado en el Hub).
/// Con `?add=1`, el código directamente («Añadir usuario»).
const String fluxerLoginPath = '/fluxer-login';

final GoRoute fluxerLoginRoute = GoRoute(
  path: fluxerLoginPath,
  builder: (context, state) => FluxerStartScreen(adding: state.uri.queryParameters['add'] == '1'),
);

/// Sin la administración del servidor (FluxerFeatures.serverAdmin), un enlace
/// a ella lleva al inicio.
final List<RouteBase> fluxerNoAdminRoutes = [
  GoRoute(path: Destinations.admin, redirect: (_, _) => Destinations.home),
  GoRoute(path: '${Destinations.admin}/:rest(.*)', redirect: (_, _) => Destinations.home),
];

/// Un documento (PDF) de los extras de una ficha.
final GoRoute fluxerDocumentRoute = GoRoute(
  path: FluxerDocuments.route,
  builder: (context, state) => FluxerDocumentScreen(id: int.tryParse(state.pathParameters['id'] ?? '') ?? 0),
);
