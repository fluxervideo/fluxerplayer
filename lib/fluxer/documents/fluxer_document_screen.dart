// FluxerPlayer: Un documento (PDF) de los extras de una ficha. Se lee por
// partes del servidor con su enlace firmado, así las primeras páginas salen
// antes de tenerlo entero. Si el enlace ha caducado, pide otro al Hub.

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:pdfrx/pdfrx.dart';

import '../fluxer_strings.dart';
import 'fluxer_documents.dart';

class FluxerDocumentScreen extends StatefulWidget {
  const FluxerDocumentScreen({super.key, required this.id});

  final int id;

  @override
  State<FluxerDocumentScreen> createState() => _FluxerDocumentScreenState();
}

class _FluxerDocumentScreenState extends State<FluxerDocumentScreen> {
  final _controller = PdfViewerController();
  FluxerDocument? _doc;
  bool _loading = true;
  int _page = 1;
  int _pages = 0;

  /// Cambia en cada reintento, para un visor nuevo.
  int _attempt = 0;

  @override
  void initState() {
    super.initState();
    _resolve(fresh: false);
  }

  Future<void> _resolve({required bool fresh}) async {
    var doc = FluxerDocuments.byId(widget.id);
    if (doc != null && (fresh || doc.expired)) {
      await FluxerDocuments.fetch(doc.type, doc.tmdbId, fresh: true);
      doc = FluxerDocuments.byId(widget.id);
    }
    if (!mounted) return;
    setState(() {
      _doc = doc;
      _loading = false;
      _attempt++;
    });
  }

  void _retry() {
    setState(() => _loading = true);
    _resolve(fresh: true);
  }

  void _close() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/');
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    final doc = _doc;
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: [
            _TopBar(
              title: doc?.title ?? '',
              page: _pages > 0 ? s.documentPage(_page, _pages) : null,
              onClose: _close,
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : doc == null
                      ? _Message(text: s.documentNotFound, action: null, onClose: _close)
                      : _viewer(doc, s),
            ),
          ],
        ),
      ),
    );
  }

  Widget _viewer(FluxerDocument doc, FluxerStrings s) => PdfViewer.uri(
        Uri.parse(doc.url),
        key: ValueKey(_attempt),
        controller: _controller,
        preferRangeAccess: true,
        params: PdfViewerParams(
          backgroundColor: Colors.black,
          keyHandlerParams: const PdfViewerKeyHandlerParams(autofocus: true),
          loadingBannerBuilder: (context, downloaded, total) => Center(
            child: CircularProgressIndicator(value: total == null || total == 0 ? null : downloaded / total),
          ),
          errorBannerBuilder: (context, error, stack, ref) =>
              _Message(text: s.documentLoadFailed, action: (s.documentRetry, _retry), onClose: _close),
          onViewerReady: (document, controller) {
            if (mounted) setState(() => _pages = controller.pageCount);
          },
          onPageChanged: (page) {
            if (mounted && page != null) setState(() => _page = page);
          },
          viewerOverlayBuilder: (context, size, handleLinkTap) => [
            PdfViewerScrollThumb(controller: _controller, orientation: ScrollbarOrientation.right),
          ],
        ),
      );
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.title, required this.page, required this.onClose});

  final String title;
  final String? page;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 16, 4),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back, color: Colors.white),
            tooltip: MaterialLocalizations.of(context).backButtonTooltip,
            onPressed: onClose,
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium?.copyWith(color: Colors.white),
            ),
          ),
          if (page != null)
            Text(page!, style: theme.textTheme.bodyMedium?.copyWith(color: Colors.white70)),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.text, required this.action, required this.onClose});

  final String text;
  final (String, VoidCallback)? action;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final action = this.action;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(text, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 16)),
            const SizedBox(height: 16),
            if (action != null)
              FilledButton(autofocus: true, onPressed: action.$2, child: Text(action.$1))
            else
              FilledButton(
                autofocus: true,
                onPressed: onClose,
                child: Text(MaterialLocalizations.of(context).backButtonTooltip),
              ),
          ],
        ),
      ),
    );
  }
}
