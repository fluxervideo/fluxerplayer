// FluxerPlayer: «Ordenar Inicio»: la lista de filas y, al lado (en el móvil,
// encima, y se puede cambiar), el Inicio de verdad, que cambia al momento.

import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../util/focus/dpad_keys.dart';
import '../../util/platform_detection.dart';
import '../fluxer_strings.dart';
import 'fluxer_home_arrange.dart';
import 'fluxer_home_order_list.dart';
import 'fluxer_new_home_page.dart';
import 'fluxer_new_home_rows.dart';
import '../sound/fluxer_sounds.dart';

Future<void> openFluxerHomeArrange(
  BuildContext context, {
  required FluxerNewHomeModel model,
  required FluxerNewHomePage page,
  String? touched,
}) async {
  final data = FluxerHomeArrange.data;
  if (data == null) return;
  final draft = FluxerHomeDraft(data, FluxerHomeArrange.order(data))..touched = touched;
  model.draft = draft;
  try {
    await Navigator.of(context, rootNavigator: true).push(
      PageRouteBuilder<void>(
        settings: const RouteSettings(name: 'fluxer-home-arrange'),
        transitionDuration: const Duration(milliseconds: 180),
        reverseTransitionDuration: const Duration(milliseconds: 140),
        pageBuilder: (_, _, _) => FluxerHomeArrangeScreen(draft: draft, model: model, page: page),
        transitionsBuilder: (_, animation, _, child) => FadeTransition(opacity: animation, child: child),
      ),
    );
  } finally {
    model.draft = null;
  }
}

class FluxerHomeArrangeScreen extends StatefulWidget {
  const FluxerHomeArrangeScreen({super.key, required this.draft, required this.model, required this.page});

  final FluxerHomeDraft draft;
  final FluxerNewHomeModel model;
  final FluxerNewHomePage page;

  @override
  State<FluxerHomeArrangeScreen> createState() => _FluxerHomeArrangeScreenState();
}

class _FluxerHomeArrangeScreenState extends State<FluxerHomeArrangeScreen> {
  final _list = GlobalKey<FluxerHomeOrderListState>();
  final _listFocus = FocusNode(debugLabel: 'FluxerHomeOrder');
  final _saveFocus = FocusNode(debugLabel: 'FluxerHomeOrder guardar');
  final _page = GlobalKey<FluxerNewHomePageState>();
  final _scroll = ScrollController();
  bool _busy = false;
  String? _shown;

  /// En el móvil, la vista previa al lado de la lista en vez de encima.
  static final _besidePreference = Preference<bool>(key: 'fluxer_arrange_beside', defaultValue: false);
  late bool _beside = widget.page.prefs.get(_besidePreference);

  void _turn() {
    setState(() => _beside = !_beside);
    unawaited(widget.page.prefs.set(_besidePreference, _beside));
    // Con otro tamaño, la fila que se estaba viendo está en otro sitio.
    _shown = null;
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _onDraft() : null);
  }

  FluxerHomeDraft get _draft => widget.draft;

  @override
  void initState() {
    super.initState();
    _draft.addListener(_onDraft);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!PlatformDetection.useMobileUi) _listFocus.requestFocus();
      _onDraft();
    });
  }

  @override
  void dispose() {
    _draft.removeListener(_onDraft);
    _listFocus.dispose();
    _saveFocus.dispose();
    _scroll.dispose();
    // Aquí y no al cerrar: mientras se va, aún se ve.
    _draft.dispose();
    super.dispose();
  }

  /// La miniatura sigue a lo último que se ha tocado.
  void _onDraft() {
    final key = _draft.touched;
    final now = '$key ${_draft.shown.indexWhere((unit) => unit.key == key)}';
    if (key == null || now == _shown) return;
    _shown = now;
    WidgetsBinding.instance.addPostFrameCallback((_) => _page.currentState?.showSection(key));
  }

  Future<void> _save() async {
    if (_busy) return;
    if (!_draft.changed) return Navigator.of(context).pop();
    setState(() => _busy = true);
    final ok = await FluxerHomeArrange.save(_draft);
    if (!mounted) return;
    setState(() => _busy = false);
    ok ? Navigator.of(context).pop() : _failed();
  }

  void _failed() {
    FluxerSounds.play(FluxerSound.error);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(FluxerStrings.of(context).arrangeFailed)));
  }

  Future<void> _restore() async {
    final s = FluxerStrings.of(context);
    final sure = await _ask(s.arrangeRestoreAsk, [(s.arrangeCancel, false), (s.arrangeRestore, true)]);
    if (sure != true || !mounted) return;
    setState(() => _busy = true);
    final ok = await FluxerHomeArrange.restore();
    if (!mounted) return;
    setState(() => _busy = false);
    ok ? Navigator.of(context).pop() : _failed();
  }

  Future<void> _leave() async {
    if (_busy || (_list.currentState?.cancelHeld() ?? false)) return;
    if (!_draft.changed) return Navigator.of(context).pop();
    final s = FluxerStrings.of(context);
    final save = await _ask(s.arrangeLeaveAsk, [(s.arrangeDiscard, false), (s.arrangeDone, true)]);
    if (save == null || !mounted) return;
    save ? await _save() : Navigator.of(context).pop();
  }

  Future<bool?> _ask(String text, List<(String, bool)> options) => showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          content: Text(text),
          actions: [
            for (final (i, (label, value)) in options.indexed)
              TextButton(autofocus: i == options.length - 1, onPressed: () => Navigator.of(dialog).pop(value), child: Text(label)),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    final size = MediaQuery.sizeOf(context);
    final wide = size.width >= 700;
    final above = !wide && !_beside;
    final ink = AppColorScheme.onBackground;
    Widget action(IconData icon, String label, VoidCallback? onTap) => wide
        ? TextButton.icon(onPressed: onTap, icon: Icon(icon, size: 20), label: Text(label))
        : IconButton(onPressed: onTap, icon: Icon(icon), tooltip: label);
    final head = Padding(
      padding: EdgeInsets.fromLTRB(wide ? 24 : 4, 8, wide ? 24 : 12, 8),
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: (_, event) {
          if (!event.logicalKey.isDownKey || !event.isActionable) return KeyEventResult.ignored;
          _listFocus.requestFocus();
          return KeyEventResult.handled;
        },
        child: ListenableBuilder(
          listenable: _draft,
          builder: (context, _) => Row(
            children: [
              if (!PlatformDetection.isTV) IconButton(onPressed: () => unawaited(_leave()), icon: const Icon(Icons.close_rounded), tooltip: s.arrangeCancel),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  s.arrangeHome,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: wide ? 24 : 18, fontWeight: FontWeight.w800, color: ink),
                ),
              ),
              action(Icons.undo_rounded, s.arrangeUndo, _busy || !_draft.canUndo ? null : _draft.undo),
              action(Icons.restart_alt_rounded, s.arrangeRestore, _busy ? null : () => unawaited(_restore())),
              const SizedBox(width: 6),
              FilledButton(
                focusNode: _saveFocus,
                style: FilledButton.styleFrom(backgroundColor: const Color(0xFFD9263D), foregroundColor: Colors.white),
                onPressed: _busy ? null : () => unawaited(_save()),
                child: _busy ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)) : Text(s.arrangeDone),
              ),
            ],
          ),
        ),
      ),
    );
    final list = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  PlatformDetection.isTV
                      ? s.arrangeTv
                      : PlatformDetection.useMobileUi
                          ? s.arrangeTouch
                          : s.arrangeMouse,
                  style: TextStyle(fontSize: 12.5, height: 1.25, color: ink.withValues(alpha: 0.75)),
                ),
              ),
              if (!wide)
                IconButton(
                  onPressed: _turn,
                  icon: Icon(above ? Icons.vertical_split_outlined : Icons.horizontal_split_outlined),
                  tooltip: above ? s.arrangeBeside : s.arrangeAbove,
                ),
            ],
          ),
        ),
        Expanded(child: FluxerHomeOrderList(key: _list, draft: _draft, focusNode: _listFocus, onUp: _saveFocus.requestFocus)),
      ],
    );
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_leave());
      },
      child: Scaffold(
        backgroundColor: AppColorScheme.background,
        body: SafeArea(
          child: Column(
            children: [
              head,
              Expanded(
                child: AbsorbPointer(
                  absorbing: _busy,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(wide ? 24 : 8, 0, wide ? 24 : 8, 8),
                    child: Flex(
                      direction: above ? Axis.vertical : Axis.horizontal,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: wide ? 24 : 8,
                      children: above
                          ? [Expanded(flex: 46, child: _preview(size, zoom: 0.75)), Expanded(flex: 54, child: list)]
                          : [
                              Expanded(flex: wide ? 40 : 60, child: list),
                              Expanded(flex: wide ? 60 : 40, child: _preview(size)),
                            ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// La página de verdad, a su tamaño, y encogida entera. Con [zoom], como en
  /// una pantalla algo más ancha, para que quepan más filas.
  Widget _preview(Size screen, {double zoom = 1}) {
    final width = screen.width / zoom;
    final page = widget.page;
    void drag(double dy, double scale) {
      if (!_scroll.hasClients) return;
      final position = _scroll.position;
      position.jumpTo((position.pixels + dy / scale).clamp(0.0, position.maxScrollExtent));
    }

    return ExcludeSemantics(
      child: LayoutBuilder(
        builder: (context, box) {
          final scale = box.maxWidth / width;
          return Listener(
            onPointerSignal: (event) {
              if (event is PointerScrollEvent) drag(event.scrollDelta.dy, scale);
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onVerticalDragUpdate: (d) => drag(-d.delta.dy, scale),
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
                            source: page.source,
                            bar: page.bar,
                            prefs: page.prefs,
                            onItemSelected: (_) {},
                            isScrolledToTop: page.isScrolledToTop,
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
