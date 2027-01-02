// FluxerPlayer: elegir qué ver en una sala: lo último añadido o buscando.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart';

import '../../auth/repositories/session_repository.dart';
import '../../data/models/aggregated_item.dart';
import '../../data/repositories/search_repository.dart';
import '../../ui/widgets/bounded_network_image.dart';
import '../fluxer_strings.dart';
import '../gaming/fluxer_gaming_page.dart';
import '../gaming/quiz/fluxer_quiz_widgets.dart';
import '../hub/fluxer_trouble.dart';
import '../platforms/fluxer_platform_dialogs.dart';
import 'fluxer_group.dart';
import 'fluxer_group_widgets.dart';

/// Una película o un episodio (de una serie, el que toca). Null si se vuelve.
Future<AggregatedItem?> pickGroupTitle(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute<AggregatedItem>(builder: (_) => const _PickScreen()));

class _PickScreen extends StatefulWidget {
  const _PickScreen();

  @override
  State<_PickScreen> createState() => _PickScreenState();
}

class _PickScreenState extends State<_PickScreen> {
  List<AggregatedItem>? _items;
  String _query = '';
  bool _failed = false;
  bool _opening = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load(''));
  }

  Future<void> _load(String query) async {
    setState(() {
      _query = query;
      _items = null;
      _failed = false;
    });
    try {
      final List<AggregatedItem> items;
      if (query.isEmpty) {
        final server = GetIt.instance<SessionRepository>().activeServerId ?? '';
        final data = await GetIt.instance<MediaServerClient>().itemsApi.getItems(
              includeItemTypes: const ['Movie', 'Series'],
              recursive: true,
              sortBy: 'DateCreated',
              sortOrder: 'Descending',
              limit: 36,
              fields: 'ProductionYear',
            );
        items = [
          for (final raw in data['Items'] as List? ?? const [])
            if (raw is Map<String, dynamic> && raw['Id'] is String) AggregatedItem(id: raw['Id'] as String, serverId: server, rawData: raw),
        ];
      } else {
        items = [...(await GetIt.instance<SearchRepository>().search(query, includeItemTypes: const ['Movie', 'Series'], limit: 36)).where((i) => i.type == 'Movie' || i.type == 'Series')];
      }
      if (mounted && query == _query) setState(() => _items = items);
    } catch (_) {
      if (mounted && query == _query) setState(() => _failed = true);
    }
  }

  Future<void> _search(FluxerStrings s) async {
    final query = await showFluxerTextSearch(context, title: s.groupSearchHint, text: _query);
    if (query != null && query != _query && mounted) unawaited(_load(query));
  }

  Future<void> _choose(AggregatedItem item) async {
    if (_opening) return;
    _opening = true;
    final server = item.serverId.isEmpty ? GetIt.instance<SessionRepository>().activeServerId ?? '' : item.serverId;
    final playable = await FluxerGroup.playable(AggregatedItem(id: item.id, serverId: server, rawData: item.rawData));
    _opening = false;
    if (!mounted) return;
    playable == null ? groupFailed(context, const GroupError('no_episode')) : Navigator.of(context).pop(playable);
  }

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    return FluxerGamingPage(
      title: s.groupPick,
      home: true,
      builder: (context, size) {
        final items = _items;
        return CustomScrollView(
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(size.side, size.pick(20, 12), size.side, size.pick(16, 12)),
              sliver: SliverList.list(
                children: [
                  GroupBox(size: size, autofocus: true, icon: Icons.search_rounded, title: _query.isEmpty ? s.groupSearchHint : _query, onPressed: () => unawaited(_search(s))),
                  if (_query.isEmpty)
                    Padding(
                      padding: EdgeInsets.only(top: size.pick(22, 16)),
                      child: Text(s.groupLatest, style: groupText(size.pick(21, 17), bold: true)),
                    ),
                ],
              ),
            ),
            if (items == null)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(40),
                  child: _failed ? FluxerTroubleView(other: s.groupError(null), onRetry: () => unawaited(_load(_query)), color: Colors.white) : const Center(child: CircularProgressIndicator()),
                ),
              )
            else if (items.isEmpty)
              SliverPadding(
                padding: EdgeInsets.symmetric(horizontal: size.side),
                sliver: SliverToBoxAdapter(child: Text(s.groupNothingFound, style: groupText(size.pick(17, 15), alpha: 0.75))),
              )
            else
              SliverPadding(
                padding: EdgeInsets.fromLTRB(size.side, 0, size.side, 24),
                sliver: SliverGrid.builder(
                  gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: size.pick(170, 125),
                    mainAxisSpacing: size.pick(14, 10),
                    crossAxisSpacing: size.pick(14, 10),
                    childAspectRatio: 0.56,
                  ),
                  itemCount: items.length,
                  itemBuilder: (_, i) => _poster(items[i], size),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _poster(AggregatedItem item, FluxerPageSize size) {
    final tag = (item.rawData['ImageTags'] as Map?)?['Primary'];
    final api = GetIt.instance<MediaServerClient>().imageApi;
    final empty = ColoredBox(
      color: AppColorScheme.onBackground.withValues(alpha: 0.08),
      child: Center(child: Icon(Icons.movie_outlined, color: AppColorScheme.onBackground.withValues(alpha: 0.3))),
    );
    return QuizPressable(
      key: ValueKey(item.id),
      onPressed: () => unawaited(_choose(item)),
      builder: (focused, hovered) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 5,
        children: [
          Expanded(
            child: Container(
              foregroundDecoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: focused ? AppColorScheme.onBackground : AppColorScheme.onBackground.withValues(alpha: hovered ? 0.5 : 0), width: 3),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: tag == null ? empty : BoundedNetworkImage(imageUrl: api.getPrimaryImageUrl(item.id, maxWidth: 400, tag: '$tag'), errorBuilder: (_, _, _) => empty),
              ),
            ),
          ),
          Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: groupText(size.pick(14, 12.5), alpha: focused ? 1 : 0.85)),
        ],
      ),
    );
  }
}
