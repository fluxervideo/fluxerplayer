// FluxerPlayer: el asistente del principio. Sale una vez a todos (también a
// quien ya usaba la app) y otra vez cuando sube [_version]. Cada paso es
// opcional, nada cambia si no se toca, y todo está después en Ajustes.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';

import '../../auth/repositories/session_repository.dart';
import '../../preference/preference_constants.dart';
import '../../preference/user_preferences.dart';
import '../../preview/preview_mode.dart';
import '../../ui/navigation/destinations.dart';
import '../../ui/screens/setup/setup_wizard_previews.dart';
import '../../util/app_distribution.dart';
import '../../util/focus/dpad_keys.dart';
import '../../util/platform_detection.dart';
import '../ads/fluxer_banners.dart';
import '../fluxer_strings.dart';
import '../home_new/fluxer_home_arrange.dart';
import '../home_new/fluxer_new_home.dart';
import '../home_new/fluxer_phone_menu.dart';
import '../hub/fluxer_servers.dart';
import '../kids/fluxer_kids.dart';
import '../screensaver/fluxer_screensaver_videos.dart';
import '../theme/fluxer_theme_picker.dart';
import '../theme/fluxer_themes.dart';
import '../update/fluxer_auto_install.dart';
import '../update/fluxer_background_update.dart';
import '../update/fluxer_beta_channel.dart';
import '../update/fluxer_update_gate.dart';
import '../widgets/fluxer_date_dialog.dart';
import '../widgets/fluxer_hover_focus.dart';
import 'fluxer_setup_home.dart';
import 'fluxer_setup_phone.dart';
import 'fluxer_setup_timeline.dart';
import 'fluxer_setup_welcome.dart';
import '../sound/fluxer_sounds.dart';

const String fluxerSetupPath = '/fluxer-setup';

/// Se sube solo cuando hay algo grande que preguntar: vuelve a salir a todos,
/// una vez. 1-3: elegir tema. 4: modo Gaming y los demás pasos. 5: temas Fluxer.
/// 6: diseño nuevo. 7: en el móvil, vista previa y botón para usarlo.
/// 8: el cumpleaños. 9 a 12: ordenar Inicio. 13: Temas 2.0 y pantallas nuevas.
/// Una versión más alta lo vuelve a enseñar entero a quien haya hecho cualquiera
/// anterior.
const _version = 13;
final _shownPref = Preference<int>(key: 'fluxer_theme_picker_version', defaultValue: 0);

/// Lo ha hecho sin que llegaran las filas del Inicio: solo le queda ordenarlo.
final _homePendingPref = Preference<bool>(key: 'fluxer_setup_home_pending', defaultValue: false);

/// Sin animación: sale en cuanto se pide, y lo que falte se carga ya dentro.
final GoRoute fluxerSetupRoute = GoRoute(
  path: fluxerSetupPath,
  pageBuilder: (context, state) => NoTransitionPage<void>(key: state.pageKey, name: fluxerSetupPath, child: const FluxerSetupScreen()),
);

void openFluxerSetup(BuildContext context) => context.navigateTopLevel(fluxerSetupPath);

/// Al ir al inicio por primera vez, el asistente.
String? fluxerSetupRedirect(String path) {
  if (path != Destinations.home || PreviewMode.active) return null;
  try {
    final prefs = GetIt.instance<UserPreferences>();
    final done = prefs.get(_shownPref) >= _version;
    if (done && !prefs.get(_homePendingPref)) return null;
    // Sin las filas sale igual, y las espera él: recién actualizada, llegan un
    // poco después.
    if (_rowsNeverCame) return null;
    if (done && !_canArrange && !_expectsRows) return null;
  } catch (_) {
    return null;
  }
  return fluxerSetupPath;
}

enum _Step { intro, theme, birthday, home, menu, updates }

/// Sin fecha de nacimiento, en una cuenta que no es infantil y con el Hub.
bool get _birthdayMissing =>
    !FluxerKids.isKidsAccount && FluxerServers.activeIsFluxer && FluxerThemes.hasAny && FluxerThemes.birthday == null;

bool get _hasThemes => FluxerThemes.today != null || FluxerThemes.selectable.isNotEmpty;

/// Con el inicio nuevo y sus filas ya recibidas del Hub.
bool get _canArrange => FluxerNewHome.enabled && FluxerHomeArrange.available;

/// Las tiene que mandar el Hub, hayan llegado o no.
bool get _expectsRows => FluxerNewHome.enabled && FluxerServers.activeIsFluxer;

/// Se han esperado y no han llegado: se vuelve a probar al abrir la app otra vez.
bool _rowsNeverCame = false;

/// Las preguntas de actualizar, que solo salen donde la app se instala sola.
@visibleForTesting
bool debugFluxerSetupUpdates = false;

@visibleForTesting
void resetFluxerSetupForTest() => _rowsNeverCame = false;

class FluxerSetupScreen extends StatefulWidget {
  const FluxerSetupScreen({super.key});

  @override
  State<FluxerSetupScreen> createState() => _FluxerSetupScreenState();
}

class _FluxerSetupScreenState extends State<FluxerSetupScreen> {
  final _prefs = GetIt.instance<UserPreferences>();
  final _home = GlobalKey<FluxerSetupHomeState>();

  /// Lo que se va ordenando; se guarda al seguir.
  FluxerHomeDraft? _order;
  FluxerHomeDraft? _makeOrder() {
    final data = FluxerHomeArrange.data;
    return data == null ? null : FluxerHomeDraft(data, FluxerHomeArrange.order(data));
  }

  late final List<_Step> _allSteps;

  /// Hay temas Fluxer que elegir. También se decide al empezar.
  bool _askTheme = _hasThemes;

  /// Se decide al empezar (o cuando llega lo del Hub, si aún no se ha pasado
  /// del tema): guardarla no quita el paso.
  bool _askBirthday = _birthdayMissing;
  late DateTime _birthday = DateTime(1990);
  bool _birthdayPicked = false;

  List<_Step> get _steps => [
        for (final step in _allSteps)
          if ((step != _Step.theme || _askTheme) &&
              (step != _Step.birthday || _askBirthday) &&
              (step != _Step.home || _order != null))
            step,
      ];
  int _index = 0;
  bool _busy = false;

  /// La primera pantalla espera a lo de las vistas previas, como mucho esto.
  static const _maxWait = Duration(seconds: 4);
  bool _ready = false;

  /// Sale solo por lo nuevo.
  late final bool _onlyNew;

  /// Ya hizo un asistente: conserva lo suyo.
  late final bool _returning = _prefs.get(_shownPref) > 0;

  late NavbarPosition _menu = _prefs.get(FluxerPhoneMenu.preference);
  late bool _autoInstall = FluxerAutoInstall.enabled;
  late bool _beta = FluxerBetaChannel.enabled;
  late bool _banners = FluxerBanners.enabled;

  _Step get _step => _steps[_index];

  @override
  void initState() {
    super.initState();
    // Entero, menos si solo quedaba ordenar Inicio.
    _onlyNew = _prefs.get(_shownPref) >= _version && _prefs.get(_homePendingPref) && (_canArrange || _expectsRows);
    if (_canArrange) _order = _makeOrder();
    // La bienvenida, solo mientras llegan las filas.
    _allSteps = _onlyNew ? [if (!_canArrange && _expectsRows) _Step.intro, _Step.home, if (FluxerPhoneMenu.offered) _Step.menu, _Step.birthday] : [
      _Step.intro,
      _Step.theme,
      _Step.birthday,
      _Step.home,
      if (FluxerPhoneMenu.offered) _Step.menu,
      _Step.updates,
    ];
    // Después de pintarse, para que cargar no retrase que aparezca.
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_load()));
  }

  Future<void> _load() async {
    if (!mounted) return;
    final loads = [
      SetupPreviewData.ensureLoaded(),
      // Los vídeos del salvapantallas, por si aún no han llegado del Hub.
      if (GetIt.instance.isRegistered<SessionRepository>()) FluxerScreensaverVideos.refresh().then((_) => FluxerThemes.refresh()),
    ];
    try {
      await Future.wait([Future.wait(loads).timeout(_maxWait).catchError((_) => const <void>[]), FluxerHomeArrange.waitForRows(wanted: () => mounted)]);
    } catch (_) {
      // Lo que no llegue a tiempo sale luego, en su paso.
    }
    if (!mounted) return;
    setState(() {
      _ready = true;
      if (_index == 0 || _steps.indexOf(_Step.theme) >= _index) {
        _askTheme = _hasThemes;
        _askBirthday = _birthdayMissing;
        if (_canArrange) _order ??= _makeOrder();
      }
    });
    // Solo por lo nuevo, la bienvenida era para esperar.
    if (_onlyNew && _step == _Step.intro) await _next();
  }

  @override
  void dispose() {
    _saveDate.dispose();
    _skipDate.dispose();
    // Lo de dentro aún lo usa al quitarse.
    final order = _order;
    if (order != null) scheduleMicrotask(order.dispose);
    super.dispose();
  }

  // ── Pasar de paso ─────────────────────────────────────────────────────────

  /// Guarda lo de este paso, y solo si ha cambiado: lo que no se toca sigue
  /// con el valor por defecto.
  Future<void> _save() async {
    Future<void> put<T>(Preference<T> pref, T value) async {
      if (_prefs.get(pref) != value) await _prefs.set(pref, value);
    }

    switch (_step) {
      case _Step.intro || _Step.theme || _Step.birthday || _Step.home:
        break;
      case _Step.menu:
        await put(FluxerPhoneMenu.preference, _menu);
      case _Step.updates:
        if (_autoInstall != FluxerAutoInstall.enabled) await FluxerAutoInstall.setEnabled(_autoInstall);
        if (_beta != FluxerBetaChannel.enabled) {
          await FluxerBetaChannel.setEnabled(_beta);
          fluxerForgetUpdate();
        }
        await put(FluxerBanners.preference, _banners);
    }
  }

  Future<void> _next() async {
    if (_busy) return;
    setState(() => _busy = true);
    await _save();
    if (!mounted) return;
    if (_index == _steps.length - 1) return _leave();
    setState(() {
      _busy = false;
      _index++;
    });
  }

  Future<void> _saveOrder() async {
    final order = _order;
    if (_busy || order == null) return;
    if (!order.changed) return _next();
    final messenger = ScaffoldMessenger.maybeOf(context);
    final s = FluxerStrings.of(context);
    setState(() => _busy = true);
    final ok = await FluxerHomeArrange.save(order);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) {
      FluxerSounds.play(FluxerSound.error);
      messenger?.showSnackBar(SnackBar(content: Text(s.arrangeFailed)));
      return;
    }
    // Si se vuelve atrás, parte de lo guardado.
    if (_makeOrder() case final fresh?) {
      _order = fresh;
      WidgetsBinding.instance.addPostFrameCallback((_) => order.dispose());
    }
    await _next();
  }

  Future<void> _saveBirthday() async {
    if (_busy) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final s = FluxerStrings.of(context);
    setState(() => _busy = true);
    final ok = await FluxerThemes.setBirthday(_birthday);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) {
      FluxerSounds.play(FluxerSound.error);
      messenger?.showSnackBar(SnackBar(content: Text(s.hubUnavailable)));
      return;
    }
    await _next();
  }

  /// Saltar este paso sin guardar nada de él.
  Future<void> _skip() async {
    if (_busy) return;
    if (_index == _steps.length - 1) return _leave();
    setState(() {
      _index++;
    });
  }

  void _back() {
    if (_busy || (_step == _Step.home && (_home.currentState?.back() ?? false))) return;
    if (_index == 0) {
      unawaited(_leave());
      return;
    }
    setState(() {
      _index--;
    });
  }

  Future<void> _leave() async {
    // Sin haber podido enseñar lo de ordenar Inicio, queda pendiente.
    final pending = (_prefs.get(_shownPref) < _version || _prefs.get(_homePendingPref)) && _order == null && _expectsRows;
    _rowsNeverCame = pending;
    await _prefs.set(_homePendingPref, pending);
    await _prefs.set(_shownPref, _version);
    if (mounted) context.go(Destinations.home);
  }

  // ── Dibujo ────────────────────────────────────────────────────────────────

  bool get _phone => PlatformDetection.useMobileUi;

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    if (_step == _Step.theme) {
      return FluxerThemePickerScreen(timeline: _timeline(s), onDone: () => unawaited(_next()), onBack: _back);
    }
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      // Cada paso empieza con su propio foco.
      child: FocusScope(
        key: ValueKey(_step),
        autofocus: true,
        child: switch (_step) {
          _Step.home => FluxerSetupHome(
              key: _home,
              timeline: _timeline(s),
              draft: _order!,
              busy: _busy,
              onBack: _back,
              onSkip: () => unawaited(_skip()),
              onSave: () => unawaited(_saveOrder()),
            ),
          // Solo sale en el móvil.
          _Step.menu => _phoneStep(
              s,
              title: s.setupMenu,
              preview: _framed(SetupPreview(child: navbarPreview(_menu))),
              name: _menu == NavbarPosition.left ? s.phoneMenuLeft : s.phoneMenuBottom,
              description: _menu == NavbarPosition.left ? s.phoneMenuLeftHint : s.phoneMenuBottomHint,
              picker: FluxerSetupSegments<NavbarPosition>(
                value: _menu,
                items: [
                  (NavbarPosition.bottom, s.phoneMenuBottom, const Icon(Icons.call_to_action_outlined)),
                  (NavbarPosition.left, s.phoneMenuLeft, const Icon(Icons.menu_rounded)),
                ],
                onChanged: (v) => setState(() => _menu = v),
              ),
            ),
          _Step.updates when _phone => FluxerSetupPhoneStep(
              timeline: _timeline(s),
              title: s.setupUpdates,
              body: Builder(builder: (context) => _updates(s, 1)),
              useLabel: s.setupFinish,
              onUse: _busy ? null : () => unawaited(_next()),
              onSkip: null,
              onBack: _busy ? null : _back,
              skippable: false,
            ),
          _Step.birthday when _phone => FluxerSetupPhoneStep(
              timeline: _timeline(s),
              title: s.birthdayAsk,
              body: _birthdayBody(s, 1),
              useLabel: s.save,
              onUse: _busy || !_birthdayPicked ? null : () => unawaited(_saveBirthday()),
              onSkip: _busy ? null : () => unawaited(_skip()),
              onBack: _busy ? null : _back,
              skipLabel: s.skipForLater,
            ),
          _Step.birthday => _birthdayPage(s),
          _Step.updates => _page(s, s.setupUpdates, (scale) => _updates(s, scale)),
          _Step.intro || _Step.theme => FluxerSetupWelcome(
              timeline: _timeline(s),
              ready: _ready,
              returning: _returning,
              onDefaults: _busy ? null : () => unawaited(_leave()),
              onCustomize: _busy ? null : () => unawaited(_next()),
            ),
        },
      ),
    );
  }

  /// Sin la bienvenida (solo el cumpleaños), empieza en el primero.
  Widget _timeline(FluxerStrings s) => FluxerSetupTimeline(
        current: _steps.first == _Step.intro ? _index - 1 : _index,
        steps: [
          for (final step in _steps.skip(_steps.first == _Step.intro ? 1 : 0))
            switch (step) {
              _Step.birthday => s.setupStepBirthday,
              _Step.home => s.setupStepHome,
              _Step.menu => s.setupStepMenu,
              _Step.theme || _Step.intro => s.setupStepTheme,
              _Step.updates => s.setupStepUpdates,
            },
        ],
      );

  Widget _page(FluxerStrings s, String title, Widget Function(double scale) child) => FluxerSetupBrandPage(
        timeline: _timeline(s),
        builder: (context, scale, pad) => Column(
          children: [
            SizedBox(height: 14 * scale),
            Padding(padding: EdgeInsets.symmetric(horizontal: pad), child: FluxerSetupTitle(title)),
            SizedBox(height: 12 * scale),
            Expanded(child: Padding(padding: EdgeInsets.symmetric(horizontal: pad * 0.85), child: child(scale))),
            FluxerSetupFooter(
              buttons: [
                FluxerSetupTextButton(label: s.back, onPressed: _busy ? null : _back),
                FluxerSetupTextButton(label: s.setupFinish, filled: true, autofocus: true, onPressed: _busy ? null : () => unawaited(_next())),
              ],
            ),
          ],
        ),
      );

  // ── Cumpleaños ────────────────────────────────────────────────────────────

  final _saveDate = FocusNode(debugLabel: 'fluxer_setup_birthday_save');
  final _skipDate = FocusNode(debugLabel: 'fluxer_setup_birthday_skip');

  /// Después del año: a guardar o, si no se ha tocado nada, a saltarlo.
  void _leaveDate() => (_birthdayPicked ? _saveDate : _skipDate).requestFocus();

  Widget _birthdayBody(FluxerStrings s, double scale) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            s.birthdayHint,
            textAlign: TextAlign.center,
            style: TextStyle(fontFamily: fluxerSetupFont, color: FluxerSetupBrand.text, fontSize: 15 * scale, height: 1.3, fontWeight: FontWeight.w500),
          ),
          SizedBox(height: 24 * scale),
          DefaultTextStyle.merge(
            style: const TextStyle(fontFamily: fluxerSetupFont),
            child: FluxerDatePicker(
              value: _birthday,
              first: DateTime(1901),
              last: DateTime.now(),
              color: Colors.white,
              accent: FluxerSetupBrand.accent,
              autofocus: !_phone,
              onDone: _leaveDate,
              onExitRight: _leaveDate,
              onChanged: (date) => setState(() {
                _birthday = date;
                _birthdayPicked = true;
              }),
            ),
          ),
        ],
      );

  Widget _birthdayPage(FluxerStrings s) => FluxerSetupBrandPage(
        timeline: _timeline(s),
        builder: (context, scale, pad) => Column(
          children: [
            SizedBox(height: 14 * scale),
            Padding(padding: EdgeInsets.symmetric(horizontal: pad), child: FluxerSetupTitle(s.birthdayAsk)),
            SizedBox(height: 12 * scale),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  child: ConstrainedBox(constraints: BoxConstraints(maxWidth: 560 * scale), child: _birthdayBody(s, scale)),
                ),
              ),
            ),
            FluxerSetupFooter(
              buttons: [
                FluxerSetupTextButton(label: s.back, onPressed: _busy ? null : _back),
                FluxerSetupTextButton(label: s.skipForLater, focusNode: _skipDate, onPressed: _busy ? null : () => unawaited(_skip())),
                FluxerSetupTextButton(label: s.save, filled: true, focusNode: _saveDate, onPressed: _busy || !_birthdayPicked ? null : () => unawaited(_saveBirthday())),
              ],
            ),
          ],
        ),
      );

  // ── Actualizaciones ───────────────────────────────────────────────────────

  Widget _updates(FluxerStrings s, double scale) {
    final lines = [
      if (FluxerBackgroundUpdate.supported || debugFluxerSetupUpdates)
        FluxerSetupLine(
          key: const ValueKey('auto_install'),
          label: s.updateModeTitle,
          hint: _autoInstall ? s.setupAutoHint : s.setupManualHint,
          options: [s.setupAuto, s.setupManual],
          selected: _autoInstall ? 0 : 1,
          onChanged: (i) => setState(() => _autoInstall = i == 0),
        ),
      if (AppDistribution.supportsInAppUpdates || debugFluxerSetupUpdates)
        FluxerSetupLine(
          key: const ValueKey('beta'),
          label: s.setupBeta,
          hint: s.betaUpdatesSubtitle,
          selected: _beta ? 1 : 0,
          onChanged: (i) => setState(() => _beta = i == 1),
        ),
      FluxerSetupLine(
        key: const ValueKey('banners'),
        label: s.setupBanners,
        hint: s.bannersHint,
        selected: _banners ? 1 : 0,
        onChanged: (i) => setState(() => _banners = i == 1),
      ),
    ];
    return Center(
      child: SingleChildScrollView(
        child: Container(
          constraints: BoxConstraints(maxWidth: 780 * scale),
          padding: EdgeInsets.all(8 * scale),
          decoration: BoxDecoration(
            color: const Color(0xCC050D24),
            borderRadius: BorderRadius.circular(18 * scale),
            border: Border.all(color: const Color(0xFF3A4A75), width: 2),
          ),
          child: Column(mainAxisSize: MainAxisSize.min, spacing: 4 * scale, children: lines),
        ),
      ),
    );
  }

  // ── En el móvil ───────────────────────────────────────────────────────────

  Widget _framed(Widget child) => ExcludeSemantics(
        child: IgnorePointer(
          child: AspectRatio(
            aspectRatio: setupPreviewSize().aspectRatio,
            child: Container(
              foregroundDecoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFF3A4A75), width: 2),
              ),
              child: ClipRRect(borderRadius: BorderRadius.circular(14), child: child),
            ),
          ),
        ),
      );

  Widget _phoneStep(FluxerStrings s, {required String title, required Widget preview, required String name, String? description, required Widget picker}) =>
      FluxerSetupPhoneStep(
        timeline: _timeline(s),
        title: title,
        preview: preview,
        name: name,
        description: description,
        picker: picker,
        useLabel: s.useOption(name),
        onUse: _busy ? null : () => unawaited(_next()),
        onSkip: _busy ? null : () => unawaited(_skip()),
        onBack: _busy ? null : _back,
      );

}

/// Una línea de la tarjeta: un nombre, qué hace y, al lado, un interruptor o
/// dos opciones. Con el mando, izquierda y derecha la cambian, y OK también.
class FluxerSetupLine extends StatefulWidget {
  const FluxerSetupLine({super.key, required this.label, required this.hint, this.options, required this.selected, required this.onChanged});

  final String label;
  final String hint;

  /// Los nombres de las dos opciones. Sin ellos, un interruptor.
  final List<String>? options;

  /// 0 o 1.
  final int selected;
  final ValueChanged<int> onChanged;

  @override
  State<FluxerSetupLine> createState() => _FluxerSetupLineState();
}

class _FluxerSetupLineState extends State<FluxerSetupLine> {
  bool _focused = false;

  void _set(int value) {
    if (value != widget.selected) widget.onChanged(value);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    if (key.isLeftKey || key.isRightKey) {
      if (event is KeyDownEvent) _set(key.isRightKey ? 1 : 0);
      return KeyEventResult.handled;
    }
    if (!isActivateKey(event)) return KeyEventResult.ignored;
    _set(1 - widget.selected);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final scale = FluxerSetupBrand.scaleOf(context);
    final phone = PlatformDetection.useMobileUi;
    TextStyle style(double size, Color color, FontWeight weight) => TextStyle(fontFamily: fluxerSetupFont, color: color, fontSize: size * scale, height: 1.25, fontWeight: weight);
    final options = widget.options;
    final control = options == null
        ? ExcludeFocus(
            child: IgnorePointer(
              child: Switch(
                value: widget.selected == 1,
                onChanged: (_) {},
                activeThumbColor: const Color(0xFF00020F),
                activeTrackColor: FluxerSetupBrand.accent,
                inactiveThumbColor: FluxerSetupBrand.text,
                inactiveTrackColor: const Color(0xFF0B1530),
                trackOutlineColor: WidgetStatePropertyAll(widget.selected == 1 ? FluxerSetupBrand.accent : FluxerSetupBrand.muted),
              ),
            ),
          )
        : Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(color: const Color(0xFF0B1530), borderRadius: BorderRadius.circular(999), border: Border.all(color: const Color(0xFF3A4A75), width: 1.5)),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (i, name) in options.indexed)
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _set(i),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      padding: EdgeInsets.symmetric(horizontal: 14 * scale, vertical: 7 * scale),
                      decoration: BoxDecoration(color: i == widget.selected ? FluxerSetupBrand.accent : null, borderRadius: BorderRadius.circular(999)),
                      child: Text(name, style: style(phone ? 14 : 15, i == widget.selected ? const Color(0xFF00020F) : FluxerSetupBrand.text, FontWeight.w700)),
                    ),
                  ),
              ],
            ),
          );
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(widget.label, style: style(phone ? 16 : 18, Colors.white, FontWeight.w800)),
        Text(widget.hint, style: style(phone ? 13 : 14, FluxerSetupBrand.text, FontWeight.w500)),
      ],
    );
    return MergeSemantics(
      child: Semantics(
        toggled: options == null ? widget.selected == 1 : null,
        value: options?[widget.selected],
        child: FluxerHoverFocus(
          child: Focus(
            onKeyEvent: _onKey,
            onFocusChange: (value) => setState(() => _focused = value),
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _set(1 - widget.selected),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 130),
                  padding: EdgeInsets.symmetric(horizontal: 14 * scale, vertical: 10 * scale),
                  decoration: BoxDecoration(
                    color: _focused ? const Color(0xFF0E1A38) : null,
                    borderRadius: BorderRadius.circular(12 * scale),
                    border: Border.all(color: _focused ? FluxerSetupBrand.accent : Colors.transparent, width: 2),
                  ),
                  child: phone && options != null
                      ? Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 10, children: [text, control])
                      : Row(spacing: 16 * scale, children: [Expanded(child: text), control]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
