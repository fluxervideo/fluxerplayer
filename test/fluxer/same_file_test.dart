import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/data/models/aggregated_item.dart';
import 'package:moonfin/data/utils/merged_copies.dart';
import 'package:moonfin/fluxer/hub/fluxer_same_file.dart';
import 'package:moonfin/fluxer/hub/fluxer_twins.dart';

// El índice 0 es del servidor de la cuenta; el resto, del acompañante.
List<int> kept(List<Map<String, dynamic>?> details) => FluxerSameFile.keptAmong(
      details,
      isCompanion: (i) => i > 0,
      isDirect: (i, path) => path.startsWith('/red/'),
    );

Map<String, dynamic> movie(String path, [int? size, List<(String, int)> others = const []]) => {
      'Type': 'Movie',
      'Path': path,
      'MediaSources': [
        for (final (p, s) in others) {'Path': p, 'Size': s},
        if (size != null) {'Path': path, 'Size': size},
      ],
    };

void main() {
  const net = '/red/pelis/4k/2011/Uno/Uno.mkv';
  const local = '/disco/pelis/4k/2011/Uno/Uno.mkv';
  const other = '/disco/pelis/normal/2011/Uno/Uno.mkv';
  const companion = '/media/pelis/4k/2011/Uno/Uno.mkv';

  test('el mismo archivo se queda una vez', () {
    expect(kept([movie(net), movie(companion)]), [1]);
    expect(kept([movie(local, 20000000), movie(companion, 20000000)]), [1]);
    expect(kept([movie(local), movie(companion)]), [1]);
  });

  test('aunque la primera versión sea otra', () {
    expect(kept([movie(net, 20000000, [(other, 5000000)]), movie(companion, 20000000)]), [1]);
  });

  test('otra calidad con el mismo nombre se queda', () {
    expect(kept([movie(other, 5000000), movie(companion, 20000000)]), [0, 1]);
    expect(kept([movie(other), movie(companion)]), [0, 1]);
    expect(kept([movie(local, 5000000), movie(companion, 20000000)]), [0, 1]);
  });

  test('sin acompañante o sin datos no se quita nada', () {
    expect(kept([movie(net)]), [0]);
    expect(kept([null, movie(companion)]), [0, 1]);
    expect(kept([movie(net), null]), [0, 1]);
  });

  test('la serie y su episodio suelto', () {
    expect(
      kept([
        {'Type': 'Series', 'Path': '/red/series/2020/Dos'},
        {'Type': 'Episode', 'Path': '/media/series/2020/Dos/T1/Dos 1x01.mkv'},
      ]),
      [1],
    );
  });

  test('el mismo archivo en dos acompañantes, una vez', () {
    // Con la copia del servidor de la cuenta y sin ella.
    expect(kept([movie(net), movie(companion), movie(companion)]), [1]);
    expect(kept([null, movie(companion, 20000000), movie('/otro/4k/2011/Uno/Uno.mkv', 20000000)]), [0, 1]);
    Map<String, dynamic> series(String path) => {'Type': 'Series', 'Path': path};
    expect(
      kept([series('/red/series/1974/Heidi'), series('/media/series/1974/Heidi'), series('/media/series/1974/Heidi')]),
      [1],
    );
    expect(kept([null, series('/media/series/1974/Heidi'), series('/media/series/1976/Marco')]), [0, 1, 2]);
  });

  test('otra calidad en otro acompañante se queda', () {
    expect(kept([null, movie(companion, 20000000), movie(other, 5000000)]), [0, 1, 2]);
  });

  test('las copias distintas de un título, en una tarjeta', () {
    AggregatedItem card(String id, String server, String tmdb) => AggregatedItem(
          id: id,
          serverId: server,
          rawData: {'Id': id, 'Type': 'Series', 'Path': '/$server/$id', 'ProviderIds': {'Tmdb': tmdb}},
        );
    final folded = FluxerSameFile.fold([
      card('a', 'uno', '1'),
      card('b', 'dos', '1'),
      card('c', 'uno', '1'), // la misma serie en otro idioma: aparte
      card('d', 'dos', '2'),
    ]);
    expect(folded.map((item) => item.id), ['a', 'c', 'd']);
    expect(serverCountOf(folded.first), 2);
  });

  test('la copia que se reproduce', () {
    expect(FluxerSameFile.matches(movie(local, 20000000), movie(companion, 20000000)), isTrue);
    expect(FluxerSameFile.matches(movie(other, 5000000), movie(companion, 20000000)), isFalse);
    expect(FluxerSameFile.titleOf('/a/Uno - Dos (2011) [imdb=tt1].mkv'), 'Uno - Dos');
  });

  test('la misma pista en la otra copia', () {
    Map<String, dynamic> raw(List<(String, int)> streams) => {
          'MediaStreams': [
            for (final (type, index) in streams) {'Type': type, 'Index': index},
          ],
        };
    final a = raw([('Video', 0), ('Audio', 1), ('Audio', 2), ('Subtitle', 3)]);
    final b = raw([('Video', 1), ('Audio', 2), ('Audio', 3), ('Subtitle', 4)]);
    expect(FluxerTwins.twinStream(a, b, 'Audio', 2), 3);
    expect(FluxerTwins.twinStream(a, b, 'Subtitle', -1), -1);
    expect(FluxerTwins.twinStream(a, raw([('Audio', 1)]), 'Audio', 2), isNull);
  });
}
