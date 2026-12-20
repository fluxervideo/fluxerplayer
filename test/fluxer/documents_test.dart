import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/data/models/aggregated_item.dart';
import 'package:moonfin/fluxer/documents/fluxer_documents.dart';
import 'package:moonfin/l10n/app_localizations_en.dart';
import 'package:moonfin/l10n/app_localizations_es.dart';
import 'package:moonfin/ui/screens/detail/detail_extras.dart';

FluxerDocument doc(int id, {String type = 'series', int? season, int? episode, int? spoiler, String category = 'books', String? language}) =>
    FluxerDocument(
      id: id,
      title: 'Doc $id',
      category: category,
      url: 'https://servidor.example/documentos/$id.pdf',
      type: type,
      tmdbId: '1399',
      season: season,
      episode: episode,
      spoilerUntilSeason: spoiler,
      language: language,
      coverUrl: 'https://hub.example/c/$id.jpg',
    );

AggregatedItem item(String type, {int? index, int? parentIndex}) => AggregatedItem(
      id: 'x',
      serverId: 's',
      rawData: {'Id': 'x', 'Type': type, 'IndexNumber': ?index, 'ParentIndexNumber': ?parentIndex},
    );

List<int> ids(List<FluxerDocument> docs) => [for (final d in docs) d.id];

void main() {
  final series = [
    doc(1),
    doc(2, season: 2),
    doc(3, season: 2, episode: 4),
    doc(4, season: 3),
  ];

  test('cada ficha enseña los suyos', () {
    expect(ids(FluxerDocuments.forPage([doc(9, type: 'movie')], item('Movie'))), [9]);
    expect(ids(FluxerDocuments.forPage(series, item('Movie'))), isEmpty);
    expect(ids(FluxerDocuments.forPage(series, item('Series'))), [1]);
    expect(ids(FluxerDocuments.forPage(series, item('Series'), pickedSeason: 2)), [1, 2]);
    expect(ids(FluxerDocuments.forPage(series, item('Season', index: 3))), [4]);
    expect(ids(FluxerDocuments.forPage(series, item('Episode', index: 4, parentIndex: 2))), [3]);
    expect(ids(FluxerDocuments.forPage(series, item('Episode', index: 5, parentIndex: 2))), isEmpty);
  });

  test('los que destripan esperan a la temporada vista entera', () {
    final docs = [doc(1), doc(2, spoiler: 3)];
    expect(ids(FluxerDocuments.visibleWithWatched(docs, {1, 2})), [1]);
    expect(ids(FluxerDocuments.visibleWithWatched(docs, {1, 2, 3})), [1, 2]);
    // Sin saber qué ha visto, mejor no enseñarlo.
    expect(ids(FluxerDocuments.visibleWithWatched(docs, null)), [1]);
  });

  test('lee la respuesta del Hub', () {
    final d = FluxerDocument.fromJson({
      'id': 7,
      'title': ' Mapa ',
      'category': 'raro',
      'url': 'https://a/b.pdf?e=1&s=x',
      'season': 2,
      'spoiler_until_season': 3,
      'expires_at': 1797727302,
    }, type: 'series', tmdbId: '1399')!;
    expect(d.title, 'Mapa');
    expect(d.category, 'other');
    expect(d.season, 2);
    expect(d.spoilerUntilSeason, 3);
    expect(d.expiresAt, DateTime.fromMillisecondsSinceEpoch(1797727302 * 1000));
    expect(FluxerDocument.fromJson({'id': 1, 'title': 'x'}, type: 'movie', tmdbId: '1'), isNull);
  });

  test('un extra por documento, agrupado por categoría', () {
    final books = FluxerDocuments.toItem(doc(1), 's');
    final art = FluxerDocuments.toItem(doc(2, category: 'art', language: 'en'), 's');
    expect(books.id, 'fluxerdoc-1');
    expect(identical(books, FluxerDocuments.toItem(doc(1), 's')), isFalse, reason: 'otro documento, otro extra');
    final same = doc(3);
    expect(identical(FluxerDocuments.toItem(same, 's'), FluxerDocuments.toItem(same, 's')), isTrue);
    expect(books.primaryImageTag, isNotNull);
    expect(books.subtitle, 'PDF');
    expect(art.subtitle, 'PDF · EN');
    expect(FluxerDocuments.isDocument(books), isTrue);

    final groups = groupExtras([art, books], AppLocalizationsEs());
    expect([for (final g in groups) g.label], ['Libros', 'Arte']);
    expect(groupExtras([books], AppLocalizationsEn()).single.label, 'Books');
  });

  test('la ruta del extra lleva a la pantalla del documento', () {
    expect(FluxerDocuments.redirect('/item/fluxerdoc-12'), '/fluxer/document/12');
    expect(FluxerDocuments.redirect('/item/abc'), isNull);
    expect(FluxerDocuments.redirect('/item/fluxerdoc-12/list'), isNull);
  });
}
