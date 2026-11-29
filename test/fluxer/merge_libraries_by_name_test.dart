import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/data/models/aggregated_library.dart';
import 'package:moonfin/data/utils/merged_copies.dart';

AggregatedLibrary lib(String id, String name, String type, String server) =>
    AggregatedLibrary(id: id, name: name, collectionType: type, serverId: server);

void main() {
  test('junta las bibliotecas del mismo tipo y nombre de varios servidores', () {
    final out = fluxerMergeLibrariesByName([
      lib('a1', 'Películas', 'movies', 'amber'),
      lib('a2', 'Infantil', 'movies', 'amber'),
      lib('a3', 'Series', 'tvshows', 'amber'),
      lib('n1', 'películas ', 'movies', 'negrite'),
      lib('n2', 'Películas 4k', 'movies', 'negrite'),
    ]);

    expect(out.map((l) => l.name).toList(), ['Películas', 'Infantil', 'Series', 'Películas 4k']);
    final merged = out.first;
    expect(merged.id, fluxerMergedLibraryId('movies', 'Películas'));
    expect(mergedLibraryType(merged.id), 'movies');
    expect(fluxerMergedLibraryName(merged.id), 'películas');
    expect(merged.imageItemId, 'a1');
    expect(out[1].id, 'a2');
  });

  test('no junta otros tipos ni dos del mismo servidor', () {
    final out = fluxerMergeLibrariesByName([
      lib('a1', 'Música', 'music', 'amber'),
      lib('n1', 'Música', 'music', 'negrite'),
      lib('a2', 'Cine', 'movies', 'amber'),
      lib('a3', 'Cine', 'movies', 'amber'),
    ]);
    expect(out.map((l) => l.id).toList(), ['a1', 'n1', 'a2', 'a3']);
  });

  test('el tipo de una juntada por tipo de Moonfin sigue igual', () {
    expect(mergedLibraryType(mergedLibraryId('tvshows')), 'tvshows');
    expect(fluxerMergedLibraryName(mergedLibraryId('tvshows')), isNull);
  });
}
