// FluxerPlayer: Rejilla de las películas de una saga (pestaña «Saga» de las
// fichas moderna y frost; en los demás estilos, el botón «Saga» abre
// [FluxerSagaPage]) y, debajo, las demás sagas de la película, una fila cada
// una ([FluxerOtherSagas]). Las que no puede ver salen en blanco y negro, con
// lo que les pasa, y abren su ventana (con «Pedir película» si falta).

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../ui/navigation/destinations.dart';
import '../../ui/widgets/offline_aware_image.dart';
import '../../ui/widgets/scroll_edge_arrows.dart';
import '../../ui/widgets/focus/context_menu_sheet.dart';
import '../../util/focus/key_event_utils.dart';
import '../fluxer_strings.dart';
import 'fluxer_sagas.dart';
import '../posters/fluxer_catalan_corner.dart';
import '../widgets/fluxer_browser_menu_off.dart';
import '../widgets/fluxer_hover_focus.dart';

class FluxerSagaGrid extends StatefulWidget {
  const FluxerSagaGrid({
    super.key,
    required this.saga,
    this.beforeOpen,
    this.firstFocusNode,
    this.onUpFromTop,
    this.onLeftEdge,
  });

  final FluxerSaga saga;

  /// El foco de la primera película (para bajar a ella desde la pestaña).
  final FocusNode? firstFocusNode;

  /// Con las flechas, al salir por arriba o por la izquierda.
  final VoidCallback? onUpFromTop;
  final VoidCallback? onLeftEdge;

  /// Antes de abrir una película (la página de la saga se cierra).
  final VoidCallback? beforeOpen;

  @override
  State<FluxerSagaGrid> createState() => _FluxerSagaGridState();
}

class _FluxerSagaGridState extends State<FluxerSagaGrid> {
  final _nodes = <String, FocusNode>{};

  @override
  void dispose() {
    for (final node in _nodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  FocusNode _named(String key) => _nodes.putIfAbsent(key, FocusNode.new);

  FocusNode _node(int index) => (index == 0 ? widget.firstFocusNode : null) ?? _named('part-$index');

  /// Flechas: por la rejilla y, desde la última fila, a las demás sagas.
  KeyEventResult _onKey(int index, int columns, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final count = widget.saga.parts.length;
    final column = index % columns;
    final others = widget.saga.others;
    VoidCallback? action;
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowLeft:
        action = column > 0 ? _node(index - 1).requestFocus : widget.onLeftEdge;
      case LogicalKeyboardKey.arrowRight:
        action = column < columns - 1 && index < count - 1 ? _node(index + 1).requestFocus : () {};
      case LogicalKeyboardKey.arrowUp:
        action = index >= columns ? _node(index - columns).requestFocus : widget.onUpFromTop;
      case LogicalKeyboardKey.arrowDown:
        if (index ~/ columns < (count - 1) ~/ columns) {
          action = _node((index + columns).clamp(0, count - 1)).requestFocus;
        } else if (others.isNotEmpty && others.first.parts.isNotEmpty) {
          action = _named(
            FluxerOtherSagas.nodeKey(others.first, column.clamp(0, others.first.parts.length - 1)),
          ).requestFocus;
        }
      default:
        return KeyEventResult.ignored;
    }
    if (action == null) return KeyEventResult.ignored;
    action();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 12.0;
        final columns = (constraints.maxWidth / 130).floor().clamp(3, 8);
        final width = ((constraints.maxWidth - gap * (columns - 1)) / columns).floorToDouble();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FluxerSagaTitle(saga: widget.saga),
            const SizedBox(height: 10),
            Wrap(
              spacing: gap,
              runSpacing: 16,
              children: [
                for (final (index, part) in widget.saga.parts.indexed)
                  Focus(
                    canRequestFocus: false,
                    skipTraversal: true,
                    onKeyEvent: (_, event) => _onKey(index, columns, event),
                    child: FluxerSagaPartCard(
                      saga: widget.saga,
                      part: part,
                      width: width,
                      focusNode: _node(index),
                      beforeOpen: widget.beforeOpen,
                      onChanged: () => setState(() {}),
                    ),
                  ),
              ],
            ),
            FluxerOtherSagas(
              saga: widget.saga,
              cardWidth: width,
              beforeOpen: widget.beforeOpen,
              nodeFor: _named,
              onUpFromTop: widget.saga.parts.isEmpty
                  ? widget.onUpFromTop
                  : () => _node((widget.saga.parts.length - 1) ~/ columns * columns).requestFocus(),
              onLeftEdge: widget.onLeftEdge,
            ),
          ],
        );
      },
    );
  }
}

/// Las demás sagas de la película, debajo de la principal: una fila cada
/// una, con desplazamiento lateral.
class FluxerOtherSagas extends StatefulWidget {
  const FluxerOtherSagas({
    super.key,
    required this.saga,
    this.cardWidth = 130,
    this.beforeOpen,
    this.nodeFor,
    this.onUpFromTop,
    this.onDownFromBottom,
    this.onLeftEdge,
    this.onFocused,
  });

  final FluxerSaga saga;
  final double cardWidth;
  final VoidCallback? beforeOpen;

  /// El foco de cada película ([key] de [FluxerOtherSagas.nodeKey]); si no,
  /// los suyos.
  final FocusNode Function(String key)? nodeFor;

  /// Con las flechas, al salir por arriba, por abajo o por la izquierda
  /// (sin ellos, el foco sigue solo).
  final VoidCallback? onUpFromTop;
  final VoidCallback? onDownFromBottom;
  final VoidCallback? onLeftEdge;

  /// Al ganar el foco una película.
  final ValueChanged<FocusNode>? onFocused;

  static String nodeKey(FluxerSaga saga, int index) => 'other-${saga.id}-$index';

  @override
  State<FluxerOtherSagas> createState() => _FluxerOtherSagasState();
}

class _FluxerOtherSagasState extends State<FluxerOtherSagas> {
  /// Una por saga, para las flechas del ordenador.
  final _scrolls = <int, ScrollController>{};

  /// Los focos propios (sin [FluxerOtherSagas.nodeFor]).
  final _nodes = <String, FocusNode>{};

  @override
  void dispose() {
    for (final controller in _scrolls.values) {
      controller.dispose();
    }
    for (final node in _nodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  FocusNode _node(FluxerSaga saga, int index) {
    final key = FluxerOtherSagas.nodeKey(saga, index);
    return widget.nodeFor?.call(key) ?? _nodes.putIfAbsent(key, FocusNode.new);
  }

  /// Flechas: por la fila, y arriba o abajo a la misma columna de la otra.
  KeyEventResult _onKey(int row, int index, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final others = widget.saga.others;
    void to(int r, int i) => _node(others[r], i.clamp(0, others[r].parts.length - 1)).requestFocus();
    VoidCallback? action;
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowLeft:
        action = index > 0 ? () => to(row, index - 1) : widget.onLeftEdge;
      case LogicalKeyboardKey.arrowRight:
        action = index < others[row].parts.length - 1 ? () => to(row, index + 1) : () {};
      case LogicalKeyboardKey.arrowUp:
        action = row > 0 ? () => to(row - 1, index) : widget.onUpFromTop;
      case LogicalKeyboardKey.arrowDown:
        action = row < others.length - 1 ? () => to(row + 1, index) : widget.onDownFromBottom;
      default:
        return KeyEventResult.ignored;
    }
    if (action == null) return KeyEventResult.ignored;
    action();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final others = widget.saga.others;
    if (others.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (row, saga) in others.indexed) ...[
          const SizedBox(height: 28),
          FluxerSagaTitle(saga: saga),
          const SizedBox(height: 10),
          // Con ratón, flechas a los lados (la rueda solo mueve arriba y abajo).
          ScrollEdgeArrows(
            controller: _scrolls.putIfAbsent(saga.id, ScrollController.new),
            child: SingleChildScrollView(
              controller: _scrolls[saga.id],
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 12,
                children: [
                  for (final (index, part) in saga.parts.indexed)
                    Focus(
                      canRequestFocus: false,
                      skipTraversal: true,
                      onKeyEvent: (_, event) => _onKey(row, index, event),
                      child: FluxerSagaPartCard(
                        saga: saga,
                        part: part,
                        width: widget.cardWidth,
                        focusNode: _node(saga, index),
                        onFocused: widget.onFocused,
                        beforeOpen: widget.beforeOpen,
                        onChanged: () => setState(() {}),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// El título de una saga sobre sus películas: «trilogía de Iron Man · 1 de 3».
class FluxerSagaTitle extends StatelessWidget {
  const FluxerSagaTitle({super.key, required this.saga});

  final FluxerSaga saga;

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    return Text(
      saga.position == null ? saga.name : s.sagaLine(saga.name, saga.position!, saga.total),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
    );
  }
}

/// Una película de una saga: póster (en blanco y negro si no la puede ver),
/// título y lo que le pasa.
class FluxerSagaPartCard extends StatefulWidget {
  const FluxerSagaPartCard({
    super.key,
    required this.saga,
    required this.part,
    required this.width,
    this.focusNode,
    this.onFocused,
    this.beforeOpen,
    this.onChanged,
  });

  final FluxerSaga saga;
  final FluxerSagaPart part;
  final double width;
  final VoidCallback? beforeOpen;

  /// Con foco propio, se marca al tenerlo (mando y teclado) y se ve entera.
  final FocusNode? focusNode;
  final ValueChanged<FocusNode>? onFocused;

  /// Tras pedirla (cambia lo que pone debajo).
  final VoidCallback? onChanged;

  @override
  State<FluxerSagaPartCard> createState() => _FluxerSagaPartCardState();
}

class _FluxerSagaPartCardState extends State<FluxerSagaPartCard> {
  final _longPress = LongPressSelectKeyHandler();

  FluxerSaga get saga => widget.saga;
  FluxerSagaPart get part => widget.part;
  FocusNode? get focusNode => widget.focusNode;

  @override
  void dispose() {
    _longPress.dispose();
    super.dispose();
  }

  /// Lo de siempre con una película; de las que no puede abrir, lo que les pasa.
  void _menu() => part.available ? showContextMenu(context, part.item!, onChanged: widget.onChanged) : _open(context);

  Future<void> _open(BuildContext context) async {
    final item = part.item;
    if (part.available && item != null) {
      if (part.current) return;
      final router = GoRouter.of(context);
      widget.beforeOpen?.call();
      router.push(Destinations.item(item.id, serverId: item.serverId));
      return;
    }
    if (await showFluxerSagaPartDialog(context, saga, part)) widget.onChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    final theme = Theme.of(context);
    final note = part.note(s);
    return SizedBox(
      width: widget.width,
      // Sin un Material encima, el InkWell no responde al ratón (ni pone la mano).
      child: Material(
        type: MaterialType.transparency,
        // OK del mando, también el «select» de las teles.
        child: Focus(
          canRequestFocus: false,
          skipTraversal: true,
          onKeyEvent: (_, event) => _longPress.handleKeyEvent(event, onTap: () => _open(context), onLongPress: _menu),
          child: FluxerBrowserMenuOff(child: FluxerHoverFocus(
          child: InkWell(
        borderRadius: BorderRadius.circular(12),
        mouseCursor: SystemMouseCursors.click,
        focusNode: focusNode,
        onFocusChange: (focused) {
          if (!focused || focusNode == null) return;
          widget.onFocused?.call(focusNode!);
          if (FluxerHoverFocus.changing) return;
          Scrollable.ensureVisible(context, alignment: 0.5, duration: const Duration(milliseconds: 200));
        },
        onTap: () => _open(context),
        onLongPress: _menu,
        onSecondaryTap: _menu,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _FocusFrame(
              node: focusNode,
              child: Opacity(
              opacity: note == null ? 1 : 0.6,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: AspectRatio(
                  aspectRatio: 2 / 3,
                  child: Stack(fit: StackFit.expand, children: [DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.06),
                      border: part.current ? Border.all(color: theme.colorScheme.primary, width: 2) : null,
                    ),
                    child: part.poster == null
                        ? const SizedBox.shrink()
                        : ColorFiltered(
                            // Las que no puede ver, en blanco y negro.
                            colorFilter: note == null ? _noFilter : _grayscale,
                            child: OfflineAwareImage(
                              imageUrl: part.poster!,
                              fit: BoxFit.cover,
                              errorWidget: (_, _, _) => const SizedBox.shrink(),
                            ),
                          ),
                  ),
                    Positioned(left: 6, bottom: 6, child: FluxerCatalanMark(itemId: part.item?.id, itemType: part.isSeries ? 'Series' : 'Movie')),
                  ]),
                ),
              ),
            ),
            ),
            const SizedBox(height: 6),
            Text(
              part.year == null ? part.title : '${part.title} (${part.year})',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600),
            ),
            if (note != null)
              Text(
                note,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(color: Colors.white60),
              ),
          ],
        ),
        ),
        )),
        ),
      ),
    );
  }
}

/// El póster, más grande y con borde blanco mientras tiene el foco.
class _FocusFrame extends StatelessWidget {
  const _FocusFrame({required this.node, required this.child});

  final FocusNode? node;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final node = this.node;
    if (node == null) return child;
    return ListenableBuilder(
      listenable: node,
      builder: (context, child) {
        final focused = node.hasFocus;
        return AnimatedScale(
          scale: focused ? 1.06 : 1,
          duration: const Duration(milliseconds: 150),
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: focused ? Border.all(color: Colors.white, width: 3) : null,
            ),
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}

/// La saga a pantalla completa, para los estilos de ficha sin pestaña «Saga».
class FluxerSagaPage extends StatelessWidget {
  const FluxerSagaPage({super.key, required this.saga});

  final FluxerSaga saga;

  static Future<void> open(BuildContext context, FluxerSaga saga) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => FluxerSagaPage(saga: saga)));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(saga.movieTitle == null ? saga.name : FluxerStrings.of(context).sagasOf(saga.movieTitle!))),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (saga.overview case final overview? when overview.isNotEmpty) ...[
                Text(overview, style: theme.textTheme.bodyMedium?.copyWith(color: Colors.white70)),
                const SizedBox(height: 20),
              ],
              FluxerSagaGrid(saga: saga, beforeOpen: () => Navigator.of(context).pop()),
            ],
          ),
        ),
      ),
    );
  }
}

const _noFilter = ColorFilter.mode(Colors.transparent, BlendMode.dst);

const _grayscale = ColorFilter.matrix(<double>[
  0.2126, 0.7152, 0.0722, 0, 0,
  0.2126, 0.7152, 0.0722, 0, 0,
  0.2126, 0.7152, 0.0722, 0, 0,
  0, 0, 0, 1, 0,
]);
