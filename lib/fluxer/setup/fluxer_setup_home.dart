// FluxerPlayer: el Inicio en el asistente. Primero, cómo es: la vista previa y
// las filas que hay, para dejarlo así con un solo botón. Ordenarlas y darles
// estilo va aparte, para quien quiera.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../preference/user_preferences.dart';
import '../../ui/screens/home/home_view_model.dart';
import '../../util/platform_detection.dart';
import '../fluxer_strings.dart';
import '../home_new/fluxer_home_arrange.dart';
import '../home_new/fluxer_home_demo.dart';
import '../home_new/fluxer_home_order_list.dart';
import '../home_new/fluxer_home_small.dart';
import '../home_new/fluxer_new_home_rows.dart';
import 'fluxer_setup_phone.dart';
import 'fluxer_setup_welcome.dart';

class FluxerSetupHome extends StatefulWidget {
  const FluxerSetupHome({super.key, required this.timeline, required this.draft, required this.busy, required this.onBack, required this.onSkip, required this.onSave});

  final Widget timeline;
  final FluxerHomeDraft draft;
  final bool busy;
  final VoidCallback onBack;

  /// Seguir sin guardar nada.
  final VoidCallback onSkip;
  final VoidCallback onSave;

  @override
  State<FluxerSetupHome> createState() => FluxerSetupHomeState();
}

class FluxerSetupHomeState extends State<FluxerSetupHome> {
  final _list = GlobalKey<FluxerHomeOrderListState>();
  final _listFocus = FocusNode(debugLabel: 'fluxer_setup_order');
  final _doneFocus = FocusNode(debugLabel: 'fluxer_setup_order_done');
  final _saveFocus = FocusNode(debugLabel: 'fluxer_setup_home_save');

  /// El Inicio de verdad; en las pruebas no lo hay.
  late final HomeViewModel? _source = GetIt.instance.isRegistered<HomeViewModel>() ? GetIt.instance<HomeViewModel>() : null;
  late final _model = _source == null ? null : FluxerNewHomeModel(_source);

  bool _ordering = false;
  bool _styling = false;

  FluxerHomeDraft get _draft => widget.draft;
  bool get _phone => PlatformDetection.useMobileUi;

  @override
  void initState() {
    super.initState();
    if (_source case final source? when source.rows.isEmpty) unawaited(source.load());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _model?.draft = _draft;
    });
  }

  @override
  void didUpdateWidget(FluxerSetupHome old) {
    super.didUpdateWidget(old);
    if (old.draft == widget.draft) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _model?.draft = _draft;
    });
  }

  @override
  void dispose() {
    _model?.dispose();
    _listFocus.dispose();
    _doneFocus.dispose();
    _saveFocus.dispose();
    super.dispose();
  }

  /// Atrás dentro del paso. Falso si toca volver al anterior.
  bool back() {
    if (!_ordering) return false;
    if (!(_list.currentState?.back() ?? false)) _finish();
    return true;
  }

  void _order() {
    setState(() => _ordering = true);
    if (!_phone) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _listFocus.requestFocus() : null);
  }

  void _finish() {
    setState(() => _ordering = _styling = false);
    if (!_phone) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _saveFocus.requestFocus() : null);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: _draft,
        builder: (context, _) {
          final s = FluxerStrings.of(context);
          return _phone ? _phonePage(s) : _page(s);
        },
      );

  Widget _preview({double zoom = 1}) => _model == null
      ? const FluxerHomeDemo()
      : Container(
          foregroundDecoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFF3A4A75), width: 2)),
          child: FluxerHomeSmall(draft: _draft, model: _model, bar: _source!.mediaBarViewModel, prefs: GetIt.instance<UserPreferences>(), zoom: zoom),
        );

  /// Con los colores del tema, sobre su fondo: en uno claro también se lee.
  Widget _orderList() => Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(color: AppColorScheme.background, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFF3A4A75), width: 2)),
        child: FluxerHomeOrderList(
          key: _list,
          draft: _draft,
          focusNode: _listFocus,
          onDown: _doneFocus.requestFocus,
          onRight: _doneFocus.requestFocus,
          onStyling: (on) => setState(() => _styling = on),
        ),
      );

  Widget _hint(String text, double scale) => Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(fontFamily: fluxerSetupFont, color: FluxerSetupBrand.text, fontSize: (_phone ? 13 : 17) * scale, height: 1.25, fontWeight: FontWeight.w500),
      );

  String _orderHint(FluxerStrings s) => _styling
      ? s.setupStyleHint
      : PlatformDetection.isTV
          ? s.setupOrderTv
          : _phone
              ? s.arrangeTouch
              : s.arrangeMouse;

  /// Las filas, numeradas; las que no caben, contadas.
  Widget _names(FluxerStrings s, double scale) {
    final shown = _draft.shown;
    final hidden = _draft.rows.length - shown.length;
    TextStyle style(double size, Color color, FontWeight weight) => TextStyle(fontFamily: fluxerSetupFont, color: color, fontSize: size * scale, height: 1.3, fontWeight: weight);
    return Container(
      padding: EdgeInsets.all(16 * scale),
      decoration: BoxDecoration(color: const Color(0xCC050D24), borderRadius: BorderRadius.circular(16 * scale), border: Border.all(color: const Color(0xFF3A4A75), width: 2)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8 * scale,
        children: [
          Text(s.setupHomeRows(shown.length, hidden), style: style(_phone ? 15 : 18, Colors.white, FontWeight.w800)),
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) {
                final line = MediaQuery.textScalerOf(context).scale((_phone ? 14 : 16) * scale) * 1.3 + 6 * scale;
                final fits = (box.maxHeight / line).floor();
                final count = shown.length <= fits ? shown.length : (fits - 1).clamp(0, shown.length);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final (i, unit) in shown.take(count).indexed)
                      SizedBox(
                        height: line,
                        child: Text(
                          '${i + 1}. ${unit.isHero ? s.arrangeFeatured : unit.name}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: style(_phone ? 14 : 16, FluxerSetupBrand.text, FontWeight.w500),
                        ),
                      ),
                    if (count < shown.length && fits > 0)
                      SizedBox(
                        height: line,
                        child: Text(s.setupHomeMore(shown.length - count), maxLines: 1, style: style(_phone ? 14 : 16, FluxerSetupBrand.accent, FontWeight.w700)),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _page(FluxerStrings s) => FluxerSetupBrandPage(
        timeline: widget.timeline,
        builder: (context, scale, pad) => Column(
          children: [
            SizedBox(height: 14 * scale),
            Padding(padding: EdgeInsets.symmetric(horizontal: pad), child: FluxerSetupTitle(_ordering ? s.setupHomeOrder : s.setupHome)),
            SizedBox(height: 6 * scale),
            _hint(_ordering ? _orderHint(s) : (_draft.changed ? s.setupHomeYours : s.setupHomeHint), scale),
            SizedBox(height: 12 * scale),
            Expanded(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: pad * 0.85),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 24 * scale,
                  // La lista cambia de lado con el paso: al ordenar se empieza por ella.
                  children: _ordering
                      ? [Expanded(flex: 40, child: _orderList()), Expanded(flex: 60, child: _preview())]
                      : [Expanded(flex: 64, child: _preview()), Expanded(flex: 36, child: _names(s, scale))],
                ),
              ),
            ),
            FluxerSetupFooter(
              key: ValueKey(_ordering),
              buttons: _ordering
                  ? [
                      if (_draft.changed && !_styling) FluxerSetupTextButton(label: s.setupHomeUndo, onPressed: _draft.revert),
                      FluxerSetupTextButton(label: s.setupHomeReady, filled: true, focusNode: _doneFocus, onPressed: _finish),
                    ]
                  : [
                      FluxerSetupTextButton(label: s.back, onPressed: widget.busy ? null : widget.onBack),
                      FluxerSetupTextButton(label: s.setupHomeCustomize, onPressed: widget.busy ? null : _order),
                      FluxerSetupTextButton(
                        label: _draft.changed ? s.setupHomeSave : s.setupHomeKeep,
                        filled: true,
                        autofocus: true,
                        focusNode: _saveFocus,
                        onPressed: widget.busy ? null : (_draft.changed ? widget.onSave : widget.onSkip),
                      ),
                    ],
            ),
          ],
        ),
      );

  Widget _phonePage(FluxerStrings s) => FluxerSetupPhoneStep(
        timeline: widget.timeline,
        title: _ordering ? s.setupHomeOrder : s.setupHome,
        body: LayoutBuilder(
          builder: (context, box) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              _hint(_ordering ? _orderHint(s) : (_draft.changed ? s.setupHomeYours : s.setupHomeHint), 1),
              SizedBox(height: (box.maxHeight * 0.42).clamp(120.0, 340.0), child: _preview(zoom: 0.75)),
              Expanded(child: _ordering ? _orderList() : _names(s, 1)),
              if (!_ordering)
                OutlinedButton.icon(
                  onPressed: widget.busy ? null : _order,
                  icon: const Icon(Icons.swap_vert_rounded, size: 20),
                  label: Text(s.setupHomeCustomize),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(46),
                    side: const BorderSide(color: Color(0xFF3A4A75), width: 2),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    textStyle: const TextStyle(fontFamily: fluxerSetupFont, fontSize: 15, fontWeight: FontWeight.w600),
                  ),
                )
              else if (_draft.changed && !_styling)
                TextButton(
                  onPressed: _draft.revert,
                  child: Text(s.setupHomeUndo, style: const TextStyle(fontFamily: fluxerSetupFont, color: FluxerSetupBrand.text, fontSize: 14, fontWeight: FontWeight.w600)),
                ),
            ],
          ),
        ),
        useLabel: _ordering ? s.setupHomeReady : (_draft.changed ? s.setupHomeSave : s.setupHomeKeep),
        onUse: widget.busy ? null : (_ordering ? _finish : (_draft.changed ? widget.onSave : widget.onSkip)),
        onSkip: null,
        skippable: false,
        onBack: widget.busy ? null : () => back() ? null : widget.onBack(),
      );
}
