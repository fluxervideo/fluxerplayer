// FluxerPlayer: la página de Inicio de verdad, en pequeño, para ver cómo queda
// mientras se ordena. Sigue a la última fila que se ha tocado.

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../data/viewmodels/media_bar_view_model.dart';
import '../../preference/user_preferences.dart';
import 'fluxer_home_arrange.dart';
import 'fluxer_new_home_page.dart';
import 'fluxer_new_home_rows.dart';

class FluxerHomeSmall extends StatefulWidget {
  const FluxerHomeSmall({super.key, required this.draft, required this.model, required this.bar, required this.prefs, this.zoom = 1});

  final FluxerHomeDraft draft;
  final FluxerNewHomeModel model;
  final MediaBarViewModel bar;
  final UserPreferences prefs;

  /// Como en una pantalla algo más ancha, para que quepan más filas.
  final double zoom;

  @override
  State<FluxerHomeSmall> createState() => FluxerHomeSmallState();
}

class FluxerHomeSmallState extends State<FluxerHomeSmall> {
  final _page = GlobalKey<FluxerNewHomePageState>();
  final _scroll = ScrollController();
  final _atTop = ValueNotifier(true);
  String? _shown;

  @override
  void initState() {
    super.initState();
    widget.draft.addListener(_follow);
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _follow() : null);
  }

  @override
  void didUpdateWidget(FluxerHomeSmall old) {
    super.didUpdateWidget(old);
    if (old.draft != widget.draft) {
      old.draft.removeListener(_follow);
      widget.draft.addListener(_follow);
    }
    // Con otro tamaño, la fila que se estaba viendo está en otro sitio.
    if (old.zoom != widget.zoom) {
      _shown = null;
      WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _follow() : null);
    }
  }

  @override
  void dispose() {
    widget.draft.removeListener(_follow);
    _scroll.dispose();
    _atTop.dispose();
    super.dispose();
  }

  void _follow() {
    final draft = widget.draft;
    final key = draft.touched;
    final now = '$key ${draft.shown.indexWhere((unit) => unit.key == key)} ${draft.unit(key ?? '')?.style}';
    if (key == null || now == _shown) return;
    _shown = now;
    WidgetsBinding.instance.addPostFrameCallback((_) => _page.currentState?.showSection(key));
  }

  void _drag(double dy, double scale) {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    position.jumpTo((position.pixels + dy / scale).clamp(0.0, position.maxScrollExtent));
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final width = screen.width / widget.zoom;
    return ExcludeSemantics(
      child: LayoutBuilder(
        builder: (context, box) {
          final scale = box.maxWidth / width;
          return Listener(
            onPointerSignal: (event) {
              if (event is PointerScrollEvent) _drag(event.scrollDelta.dy, scale);
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onVerticalDragUpdate: (d) => _drag(-d.delta.dy, scale),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: ExcludeFocus(
                  child: IgnorePointer(
                    child: FittedBox(
                      fit: BoxFit.fill,
                      child: SizedBox(
                        width: width,
                        height: box.maxHeight / scale,
                        child: MediaQuery(
                          data: MediaQuery.of(context).copyWith(padding: EdgeInsets.zero, viewPadding: EdgeInsets.zero),
                          child: FluxerNewHomePage(
                            key: _page,
                            source: widget.model.source,
                            bar: widget.bar,
                            prefs: widget.prefs,
                            onItemSelected: (_) {},
                            isScrolledToTop: _atTop,
                            model: widget.model,
                            screen: screen,
                            scroll: _scroll,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
