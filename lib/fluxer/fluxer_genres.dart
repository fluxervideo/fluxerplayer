// FluxerPlayer: los géneros que significan lo mismo en un solo género en
// castellano (TMDb da los de España o los de Latinoamérica, TheTVDB en inglés,
// las bibliotecas en catalán en catalán). Al abrirlo se busca por todos sus
// nombres a la vez, lo que vale también con varios servidores.

import 'dart:convert';

import '../ui/widgets/genre_grid_card.dart';

/// Nombre en minúsculas y sin acentos → géneros a los que pertenece.
const Map<String, List<String>> _aliases = {
  'accion': ['Acción'],
  'action': ['Acción'],
  'accio': ['Acción'],
  'action & adventure': ['Acción', 'Aventura'],
  'aventura': ['Aventura'],
  'adventure': ['Aventura'],
  'aventures': ['Aventura'],
  'animacion': ['Animación'],
  'animation': ['Animación'],
  'animacio': ['Animación'],
  'ciencia ficcion': ['Ciencia ficción'],
  'science fiction': ['Ciencia ficción'],
  'sci-fi': ['Ciencia ficción'],
  'ciencia-ficcio': ['Ciencia ficción'],
  'sci-fi & fantasy': ['Ciencia ficción', 'Fantasía'],
  'fantasia': ['Fantasía'],
  'fantasy': ['Fantasía'],
  'comedia': ['Comedia'],
  'comedy': ['Comedia'],
  'crimen': ['Crimen'],
  'crime': ['Crimen'],
  'crim': ['Crimen'],
  'documental': ['Documental'],
  'documentary': ['Documental'],
  'drama': ['Drama'],
  'familia': ['Familia'],
  'familiar': ['Familia'],
  'family': ['Familia'],
  'kids': ['Familia'],
  'children': ['Familia'],
  'infantil': ['Familia'],
  'historia': ['Historia'],
  'historica': ['Historia'],
  'history': ['Historia'],
  'misterio': ['Misterio'],
  'mystery': ['Misterio'],
  'misteri': ['Misterio'],
  'musica': ['Música'],
  'music': ['Música'],
  'musical': ['Música'],
  'belica': ['Bélica'],
  'war': ['Bélica'],
  'guerra': ['Bélica'],
  'war & politics': ['Bélica'],
  'oeste': ['Western'],
  'western': ['Western'],
  'romance': ['Romance'],
  'romantica': ['Romance'],
  'terror': ['Terror'],
  'horror': ['Terror'],
  'suspense': ['Suspense'],
  'thriller': ['Suspense'],
  'pelicula de tv': ['Película de TV'],
  'pelicula de television': ['Película de TV'],
  'tv movie': ['Película de TV'],
  'noticias': ['Noticias'],
  'news': ['Noticias'],
  'telerrealidad': ['Telerrealidad'],
  'reality': ['Telerrealidad'],
  'programa de entrevistas': ['Programa de entrevistas'],
  'talk': ['Programa de entrevistas'],
  'talk show': ['Programa de entrevistas'],
  'telenovela': ['Telenovela'],
  'soap': ['Telenovela'],
  'martial arts': ['Artes marciales'],
  'artes marciales': ['Artes marciales'],
  'mini-series': ['Miniserie'],
  'miniseries': ['Miniserie'],
  'miniserie': ['Miniserie'],
  'sport': ['Deporte'],
  'sports': ['Deporte'],
  'deporte': ['Deporte'],
};

String _key(String name) {
  const from = 'áàäâéèëêíìïîóòöôúùüûç';
  const to = 'aaaaeeeeiiiioooouuuuc';
  final lower = name.trim().toLowerCase();
  final out = StringBuffer();
  for (final ch in lower.split('')) {
    final i = from.indexOf(ch);
    out.write(i >= 0 ? to[i] : ch);
  }
  return out.toString();
}

const _idPrefix = 'fxg:';

/// Un id de género que lleva sus nombres (para buscar por nombre).
String _namesId(List<String> names) => _idPrefix + base64Url.encode(utf8.encode(jsonEncode(names)));

/// Los nombres de un género juntado, o null si es un id normal.
List<String>? fluxerGenreNames(String? genreId) {
  if (genreId == null || !genreId.startsWith(_idPrefix)) return null;
  try {
    final list = jsonDecode(utf8.decode(base64Url.decode(genreId.substring(_idPrefix.length))));
    return list is List ? list.whereType<String>().toList() : null;
  } catch (_) {
    return null;
  }
}

/// Para las consultas: por id si es normal, por nombres si está juntado.
List<String>? fluxerGenreIdsArg(String id) => fluxerGenreNames(id) == null ? [id] : null;
List<String>? fluxerGenreNamesArg(String id) => fluxerGenreNames(id);

/// Junta los géneros iguales. Los que se juntan (o cambian de nombre) quedan
/// con el recuento a 0 para volver a contarlo por nombres (sin repetidos).
List<GenreCardData> fluxerGroupGenres(List<GenreCardData> genres) {
  final groups = <String, List<GenreCardData>>{};
  for (final genre in genres) {
    final targets = _aliases[_key(genre.name)] ?? [genre.name];
    for (final target in targets) {
      (groups[target] ??= []).add(genre);
    }
  }
  final result = <GenreCardData>[];
  groups.forEach((name, members) {
    if (members.length == 1 && members.first.name == name) {
      result.add(members.first);
      return;
    }
    // La imagen, del que más títulos tiene y tiene imagen propia.
    final sorted = [...members]..sort((a, b) => b.itemCount.compareTo(a.itemCount));
    final art = sorted.firstWhere((g) => !g.isGenreFallback, orElse: () => sorted.first);
    result.add(
      GenreCardData(
        id: _namesId([for (final g in members) g.name]),
        name: name,
        itemCount: 0,
        imageUrl: art.isGenreFallback ? null : art.imageUrl,
        backdropUrl: art.isGenreFallback ? null : art.backdropUrl,
        isGenreFallback: art.isGenreFallback,
      ),
    );
  });
  result.sort((a, b) => _key(a.name).compareTo(_key(b.name)));
  return result;
}
