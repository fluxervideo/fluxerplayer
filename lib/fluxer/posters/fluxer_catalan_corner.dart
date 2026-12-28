// FluxerPlayer: la etiqueta «CAT» sola, para las carátulas que no llevan la
// banda de abajo (algunas fichas, las partes de una saga y Kids).

import 'package:flutter/widgets.dart';

import 'fluxer_catalan_tag.dart';
import 'fluxer_poster_info.dart';

class FluxerCatalanMark extends StatefulWidget {
  const FluxerCatalanMark({super.key, required this.itemId, required this.itemType, this.height = 18});

  /// Null en lo que no está en un servidor (Seerr): no pinta nada.
  final String? itemId;
  final String? itemType;
  final double height;

  @override
  State<FluxerCatalanMark> createState() => _FluxerCatalanMarkState();
}

class _FluxerCatalanMarkState extends State<FluxerCatalanMark> {
  bool _catalan = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(FluxerCatalanMark oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.itemId == widget.itemId) return;
    _catalan = false;
    _load();
  }

  void _load() {
    final id = widget.itemId;
    if (id == null || !FluxerPosterInfo.showsFor(id: id, type: widget.itemType)) return;
    final repo = FluxerPosterInfoRepository.instance;
    if (repo.isDone(id)) {
      _catalan = repo.cached(id)?.catalan ?? false;
      return;
    }
    repo.get(id).then((info) {
      if (mounted && widget.itemId == id && info?.catalan == true) setState(() => _catalan = true);
    });
  }

  @override
  Widget build(BuildContext context) =>
      _catalan ? IgnorePointer(child: FluxerCatalanTag(height: widget.height)) : const SizedBox.shrink();
}
