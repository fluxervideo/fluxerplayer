// FluxerPlayer: Rutas propias.

import 'package:go_router/go_router.dart';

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

/// Un documento (PDF) de los extras de una ficha.
final GoRoute fluxerDocumentRoute = GoRoute(
  path: FluxerDocuments.route,
  builder: (context, state) => FluxerDocumentScreen(id: int.tryParse(state.pathParameters['id'] ?? '') ?? 0),
);
