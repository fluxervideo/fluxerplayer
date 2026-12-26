// FluxerPlayer: el asistente del principio. Sale una vez a todos (también a
// quien ya usaba la app) y otra vez cuando sube [_version]. Cada paso es
// opcional, nada cambia si no se toca, y todo está después en Ajustes.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';

import '../../auth/repositories/session_repository.dart';
import '../../l10n/app_localizations.dart';
import '../../preference/preference_constants.dart';
import '../../preference/user_preferences.dart';
import '../../preview/preview_mode.dart';
import '../../ui/navigation/destinations.dart';
import '../../ui/screens/setup/setup_wizard_previews.dart';
import '../../ui/screensaver/screensaver_controller.dart';
import '../../ui/widgets/seasonal/seasonal_effects.dart';
import '../../util/app_distribution.dart';
import '../../util/device_performance.dart';
import '../../util/platform_detection.dart';
import '../ads/fluxer_banners.dart';
import '../fluxer_locks.dart';
import '../fluxer_strings.dart';
import '../home_new/fluxer_home_arrange.dart';
import '../home_new/fluxer_home_demo.dart';
import '../home_new/fluxer_home_order_list.dart';
import '../home_new/fluxer_new_home.dart';
import '../home_new/fluxer_phone_menu.dart';
import '../hub/fluxer_servers.dart';
import '../kids/fluxer_kids.dart';
import '../screensaver/fluxer_screensaver.dart';
import '../screensaver/fluxer_screensaver_videos.dart';
import '../theme/fluxer_theme_picker.dart';
import '../theme/fluxer_themes.dart';
import '../update/fluxer_auto_install.dart';
import '../update/fluxer_background_update.dart';
import '../update/fluxer_beta_channel.dart';
import '../update/fluxer_update_gate.dart';
import '../widgets/fluxer_date_dialog.dart';
import '../widgets/fluxer_hover_focus.dart';
import 'fluxer_setup_phone.dart';
import 'fluxer_setup_timeline.dart';
import 'fluxer_setup_welcome.dart';
import '../sound/fluxer_sounds.dart';

const String fluxerSetupPath = '/fluxer-setup';

/// Se sube solo cuando hay algo grande que preguntar: vuelve a salir a todos,
/// una vez. 1-3: elegir tema. 4: modo Gaming y los demás pasos. 5: temas Fluxer.
/// 6: diseño nuevo. 7: en el móvil, vista previa y botón para usarlo.
/// 8: el cumpleaños. 9 a 11: ordenar Inicio. Una versión más alta lo vuelve a
/// enseñar entero a quien haya hecho cualquiera anterior.
const _version = 12;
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

enum _Step { intro, theme, birthday, home, menu, effects, screensaver, updates }

/// Sin fecha de nacimiento, en una cuenta que no es infantil y con el Hub.
bool get _birthdayMissing =>
    !FluxerKids.isKidsAccount && FluxerServers.activeIsFluxer && FluxerThemes.hasAny && FluxerThemes.birthday == null;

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

/// Los salvapantallas que se ofrecen aquí; en Ajustes están todos. Un vídeo
/// que ya no esté en el Hub no sale.
typedef _Saver = ({String image, FluxerScreensaver style, String? video});

const _savers = <_Saver>[
  (image: 'moonfin', style: FluxerScreensaver.moonfin, video: null),
  (image: 'digital_clock', style: FluxerScreensaver.digitalClock, video: null),
  (image: 'hoguera', style: FluxerScreensaver.videos, video: '54cSgCCPblM'),
  (image: 'gargantua', style: FluxerScreensaver.videos, video: '784dsKVrdjQ'),
  (image: 'lineas', style: FluxerScreensaver.videos, video: 'Cz5tfnCSZtc'),
  (image: 'natura', style: FluxerScreensaver.videos, video: 'HHi8qOtHnhE'),
  (image: 'carta', style: FluxerScreensaver.videos, video: 'ESanQKqE2WU'),
  (image: 'garden', style: FluxerScreensaver.videos, video: 'DS5fcM72f-o'),
];

String _asset(String name) => 'assets/fluxer/setup/$name.webp';

class FluxerSetupScreen extends StatefulWidget {
  const FluxerSetupScreen({super.key});

  @override
  State<FluxerSetupScreen> createState() => _FluxerSetupScreenState();
}

class _FluxerSetupScreenState extends State<FluxerSetupScreen> {
  final _prefs = GetIt.instance<UserPreferences>();
  final _orderFocus = FocusNode(debugLabel: 'fluxer_setup_order');
  final _orderSkip = FocusNode(debugLabel: 'fluxer_setup_order_skip');
  final _orderList = GlobalKey<FluxerHomeOrderListState>();

  /// Lo que se va ordenando; se guarda al seguir.
  FluxerHomeDraft? _order;
  FluxerHomeDraft? _makeOrder() {
    final data = FluxerHomeArrange.data;
    return data == null ? null : FluxerHomeDraft(data, FluxerHomeArrange.order(data));
  }

  late final List<_Step> _allSteps;

  /// Con un tema Fluxer tal como viene, lo que ya pone él no se pregunta.
  bool _themeAsIs = false;

  /// Se decide al empezar (o cuando llega lo del Hub, si aún no se ha pasado
  /// del tema): guardarla no quita el paso.
  bool _askBirthday = _birthdayMissing;
  late DateTime _birthday = DateTime(1990);
  bool _birthdayPicked = false;

  List<_Step> get _steps => [
        for (final step in _allSteps)
          if ((!_themeAsIs || !const {_Step.effects, _Step.screensaver}.contains(step)) &&
              (step != _Step.birthday || _askBirthday) &&
              (step != _Step.home || _order != null))
            step,
      ];
  int _index = 0;
  bool _busy = false;

  /// La primera pantalla espera a lo de las vistas previas, como mucho esto.
  static const _maxWait = Duration(seconds: 4);
  bool _ready = false;

  /// Nunca lo ha hecho. A quien ya lo hizo, cada paso le sale con lo que tiene.
  late final bool _firstTime = _prefs.get(_shownPref) == 0;

  /// Sale solo por lo nuevo.
  late final bool _onlyNew;

  late NavbarPosition _menu = _prefs.get(FluxerPhoneMenu.preference);
  late String _effect = UserPreferences.normalizeSeasonalSurprise(_prefs.get(UserPreferences.seasonalSurprise));
  late _Saver? _saver = _currentSaver();
  late bool _autoInstall = FluxerAutoInstall.enabled;
  late bool _beta = FluxerBetaChannel.enabled;
  late bool _banners = FluxerBanners.enabled;

  /// La opción enfocada con el mando: solo para la vista previa.
  String? _peek;

  _Step get _step => _steps[_index];

  @override
  void initState() {
    super.initState();
    // Lo que fija el Hub no se pregunta.
    bool free(Preference<dynamic> pref) => !fluxerIsLocked(pref.key);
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
      if (free(UserPreferences.seasonalSurprise)) _Step.effects,
      // En el móvil no hay salvapantallas.
      if (ScreensaverController.supported && free(FluxerScreensaver.preference)) _Step.screensaver,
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
        _askBirthday = _birthdayMissing;
        if (_canArrange) _order ??= _makeOrder();
      }
    });
    // Solo por lo nuevo, la bienvenida era para esperar.
    if (_onlyNew && _step == _Step.intro) await _next();
  }

  @override
  void dispose() {
    _orderFocus.dispose();
    _orderSkip.dispose();
    _order?.dispose();
    super.dispose();
  }

  // ── Salvapantallas ────────────────────────────────────────────────────────

  static FluxerScreensaverCategory? _categoryOf(String? video) =>
      FluxerScreensaverVideos.categories.where((c) => c.videos.any((v) => v.youtubeId == video)).firstOrNull;

  List<_Saver> get _offeredSavers => [
        for (final saver in _savers)
          if (FluxerScreensaver.available.contains(saver.style) && (saver.video == null || _categoryOf(saver.video) != null)) saver,
      ];

  /// El que tiene, si está encendido y es uno de los que se ofrecen.
  _Saver? _currentSaver() {
    if (!_prefs.get(UserPreferences.screensaverEnabled)) return null;
    final style = FluxerScreensaver.chosen(_prefs.get);
    final video = style == FluxerScreensaver.videos
        ? FluxerScreensaverVideos.video(_prefs.get(FluxerScreensaverVideos.categoryPreference), _prefs.get(FluxerScreensaverVideos.videoPreference))?.youtubeId
        : null;
    return _offeredSavers.where((o) => o.style == style && o.video == video).firstOrNull;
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
      case _Step.effects:
        await put(UserPreferences.seasonalSurprise, _effect);
      case _Step.screensaver:
        final saver = _saver;
        if (saver == null || saver == _currentSaver()) break;
        await put(UserPreferences.screensaverEnabled, true);
        if (saver.video case final video?) {
          await put(FluxerScreensaverVideos.categoryPreference, _categoryOf(video)!.id);
          await put(FluxerScreensaverVideos.videoPreference, video);
        }
        await put(FluxerScreensaver.preference, saver.style);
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
      _peek = null;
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
      _peek = null;
      _index++;
    });
  }

  /// Los pasos que siguen parten de lo que trae el tema.
  void _themeChosen(bool asIs) {
    setState(() {
      _themeAsIs = asIs;
      _effect = UserPreferences.normalizeSeasonalSurprise(_prefs.get(UserPreferences.seasonalSurprise));
      _saver = _currentSaver();
    });
    unawaited(_next());
  }

  void _back() {
    if (_busy || (_step == _Step.home && (_orderList.currentState?.cancelHeld() ?? false))) return;
    if (_index == 0) {
      unawaited(_leave());
      return;
    }
    setState(() {
      _peek = null;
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
    final l10n = AppLocalizations.of(context);
    if (_step == _Step.theme) {
      return FluxerThemePickerScreen(timeline: _timeline(s), propose: _firstTime, onDone: _themeChosen, onBack: _back);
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
          _Step.home when _phone => FluxerSetupPhoneStep(
              timeline: _timeline(s),
              title: s.setupHome,
              body: _homeBody(s, 1),
              useLabel: s.save,
              onUse: _busy ? null : () => unawaited(_saveOrder()),
              onSkip: _busy ? null : () => unawaited(_skip()),
              onBack: _busy ? null : _back,
            ),
          _Step.home => _homePage(s),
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
          _Step.effects when _phone => _phoneList(s, l10n.seasonalEffects, s.setupEffectsHint, _effectOptions(l10n), _effect, (v) => _effect = v, _effectPreview),
          _Step.screensaver when _phone => _phoneSaver(s),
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
          _Step.effects => _page(s, l10n.seasonalEffects, (scale) => _effects(s, l10n, scale)),
          _Step.screensaver => _page(s, s.setupScreensaver, (scale) => _screensaver(s, scale)),
          _Step.updates => _page(s, s.setupUpdates, (scale) => _updates(s, scale)),
          _Step.intro || _Step.theme => FluxerSetupWelcome(
              timeline: _timeline(s),
              ready: _ready,
              onStart: _busy ? null : () => unawaited(_next()),
              onSkip: _busy ? null : () => unawaited(_leave()),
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
              _Step.effects => s.setupStepEffects,
              _Step.screensaver => s.setupScreensaver,
              _Step.updates => s.setupStepUpdates,
            },
        ],
      );

  Widget _page(FluxerStrings s, String title, Widget Function(double scale) child) {
    final last = _index == _steps.length - 1;
    return FluxerSetupBrandPage(
      timeline: _timeline(s),
      builder: (context, scale, pad) => Column(
        children: [
          SizedBox(height: (_phone ? 12 : 14) * scale),
          Padding(padding: EdgeInsets.symmetric(horizontal: pad), child: FluxerSetupTitle(title, pick: _step != _Step.updates)),
          SizedBox(height: 12 * scale),
          Expanded(child: Padding(padding: EdgeInsets.symmetric(horizontal: _phone ? pad : pad * 0.85), child: child(scale))),
          FluxerSetupFooter(
            buttons: [
              FluxerSetupTextButton(label: s.back, onPressed: _busy ? null : _back),
              // Elegir ya pasa al siguiente: aquí solo se deja como está.
              FluxerSetupTextButton(label: last ? s.setupFinish : s.skipKeepDefault, filled: last, autofocus: last || (_step == _Step.screensaver && _saver == null), onPressed: _busy ? null : () => unawaited(_next())),
            ],
          ),
        ],
      ),
    );
  }

  // ── Cumpleaños ────────────────────────────────────────────────────────────

  Widget _birthdayBody(FluxerStrings s, double scale) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            s.birthdayHint,
            textAlign: TextAlign.center,
            style: TextStyle(fontFamily: fluxerSetupFont, color: FluxerSetupBrand.text, fontSize: 15 * scale, height: 1.3, fontWeight: FontWeight.w500),
          ),
          SizedBox(height: 24 * scale),
          FluxerDatePicker(
            value: _birthday,
            first: DateTime(1901),
            last: DateTime.now(),
            color: Colors.white,
            onChanged: (date) => setState(() {
              _birthday = date;
              _birthdayPicked = true;
            }),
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
                  child: ConstrainedBox(constraints: BoxConstraints(maxWidth: 480 * scale), child: _birthdayBody(s, scale)),
                ),
              ),
            ),
            FluxerSetupFooter(
              buttons: [
                FluxerSetupTextButton(label: s.back, onPressed: _busy ? null : _back),
                FluxerSetupTextButton(label: s.skipForLater, onPressed: _busy ? null : () => unawaited(_skip())),
                FluxerSetupTextButton(label: s.save, filled: true, onPressed: _busy || !_birthdayPicked ? null : () => unawaited(_saveBirthday())),
              ],
            ),
          ],
        ),
      );

  /// Elegir una opción la guarda y pasa al siguiente paso, después de verla
  /// marcada. En el móvil, sin foco ni ratón, la vista previa sale entonces.
  Future<void> _accept(VoidCallback change, {bool preview = false}) async {
    if (_busy) return;
    setState(() {
      change();
      _busy = true;
    });
    await Future<void>.delayed(Duration(milliseconds: preview && _phone ? 1200 : 250));
    if (!mounted) return;
    _busy = false;
    await _next();
  }

  // ── Ordenar Inicio ────────────────────────────────────────────────────────

  Widget _homeBody(FluxerStrings s, double scale) {
    final hint = Text(
      s.setupHomeHint,
      textAlign: TextAlign.center,
      style: TextStyle(fontFamily: fluxerSetupFont, color: FluxerSetupBrand.text, fontSize: (_phone ? 13 : 17) * scale, height: 1.25, fontWeight: FontWeight.w500),
    );
    final list = FluxerHomeOrderList(key: _orderList, draft: _order!, focusNode: _orderFocus, onDown: _orderSkip.requestFocus);
    if (_phone) {
      return LayoutBuilder(
        builder: (context, box) => Column(
          children: [
            hint,
            const SizedBox(height: 8),
            SizedBox(height: (box.maxHeight * 0.36).clamp(120.0, 230.0), child: const FluxerHomeDemo()),
            const SizedBox(height: 8),
            Expanded(child: list),
          ],
        ),
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 28 * scale,
      children: [
        Expanded(child: list),
        Expanded(child: Column(children: [hint, SizedBox(height: 12 * scale), const Expanded(child: FluxerHomeDemo())])),
      ],
    );
  }

  Widget _homePage(FluxerStrings s) {
    return FluxerSetupBrandPage(
      timeline: _timeline(s),
      builder: (context, scale, pad) => Column(
        children: [
          SizedBox(height: 14 * scale),
          Padding(padding: EdgeInsets.symmetric(horizontal: pad), child: FluxerSetupTitle(s.setupHome)),
          SizedBox(height: 12 * scale),
          Expanded(child: Padding(padding: EdgeInsets.symmetric(horizontal: pad * 0.85), child: _homeBody(s, scale))),
          FluxerSetupFooter(
            buttons: [
              FluxerSetupTextButton(label: s.back, onPressed: _busy ? null : _back),
              FluxerSetupTextButton(label: s.skipKeepDefault, autofocus: true, focusNode: _orderSkip, onPressed: _busy ? null : () => unawaited(_skip())),
              FluxerSetupTextButton(label: s.save, filled: true, onPressed: _busy ? null : () => unawaited(_saveOrder())),
            ],
          ),
        ],
      ),
    );
  }


  Map<String, String> _effectOptions(AppLocalizations l10n) => {
        UserPreferences.seasonalNone: l10n.none,
        UserPreferences.seasonalSnow: l10n.snow,
        UserPreferences.seasonalChristmas: l10n.seasonalChristmas,
        UserPreferences.seasonalFireworks: l10n.fireworks,
        UserPreferences.seasonalConfetti: l10n.confetti,
        UserPreferences.seasonalPetals: l10n.seasonalPetals,
        UserPreferences.seasonalSakura: 'Sakura',
        UserPreferences.seasonalFireflies: l10n.seasonalFireflies,
        UserPreferences.seasonalLeaves: l10n.fallingLeaves,
        UserPreferences.seasonalHalloween: l10n.seasonalHalloween,
        UserPreferences.seasonalValentines: l10n.holidayValentines,
        UserPreferences.seasonalEaster: l10n.holidayEaster,
        UserPreferences.seasonalPride: l10n.holidayPride,
        UserPreferences.seasonalLunar: l10n.holidayLunarNewYear,
        UserPreferences.seasonalDiwali: l10n.holidayDiwali,
      };

  Widget _effectPreview(String effect) => Stack(
        fit: StackFit.expand,
        children: [
          settingsHomePreview(),
          ClipRect(
            child: FittedBox(
              fit: BoxFit.fill,
              child: SizedBox.fromSize(
                size: setupPreviewSize(),
                child: SeasonalEffectsHost(
                  key: ValueKey(effect),
                  effect: effect,
                  density: _prefs.get(UserPreferences.seasonalDensity),
                  reducedFrameRate: _prefs.resolveDevicePerformanceTier() == DevicePerformanceTier.reduced,
                ),
              ),
            ),
          ),
        ],
      );

  Widget _effects(FluxerStrings s, AppLocalizations l10n, double scale) => _withPreview(
        scale: scale,
        hint: s.setupEffectsHint,
        options: _effectOptions(l10n),
        selected: _effect,
        onPick: (value) => _effect = value,
        preview: _effectPreview,
      );

  /// Las opciones en una lista y, al lado (en el móvil, encima), cómo queda la
  /// enfocada o la elegida.
  Widget _withPreview({
    required double scale,
    required String hint,
    required Map<String, String> options,
    required String selected,
    required ValueChanged<String> onPick,
    required Widget Function(String value) preview,
  }) {
    final value = _peek ?? selected;
    final list = FluxerSetupPanel(
      child: Column(
        spacing: 8 * scale,
        children: [
          for (final MapEntry(key: value, value: label) in options.entries)
            FluxerSetupOption(
              key: ValueKey(value),
              label: label,
              selected: value == selected,
              autofocus: value == selected,
              onFocus: () => setState(() => _peek = value),
              onTap: () => unawaited(_accept(preview: true, () {
                _peek = value;
                onPick(value);
              })),
            ),
        ],
      ),
    );
    final shown = ExcludeSemantics(
      child: ExcludeFocus(
        child: IgnorePointer(
          child: AspectRatio(
            aspectRatio: setupPreviewSize().aspectRatio,
            child: Container(
              foregroundDecoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFF3A4A75), width: 2),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: SetupPreview(child: preview(value)),
              ),
            ),
          ),
        ),
      ),
    );
    final detail = FluxerSetupDetail(name: options[value] ?? '', description: hint, preview: shown);
    if (_phone) {
      return Column(
        children: [
          SizedBox(height: (MediaQuery.sizeOf(context).height * 0.3).clamp(150.0, 280.0), child: detail),
          const SizedBox(height: 12),
          Expanded(child: list),
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 24 * scale,
      children: [Expanded(flex: 32, child: list), Expanded(flex: 68, child: detail)],
    );
  }

  Widget _screensaver(FluxerStrings s, double scale) {
    final savers = _offeredSavers;
    final grid = GridView.builder(
      shrinkWrap: true,
      padding: EdgeInsets.all(10 * scale),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: _phone ? 2 : 3,
        mainAxisSpacing: 16,
        crossAxisSpacing: 16,
        childAspectRatio: 1.38,
      ),
      itemCount: savers.length,
      itemBuilder: (context, i) {
        final saver = savers[i];
        return FluxerSetupCard(
          key: ValueKey(saver.image),
          image: _asset('screensaver_${saver.image}'),
          label: s.screensaverName(saver.image),
          selected: _saver == saver,
          autofocus: _saver == saver,
          onTap: () => unawaited(_accept(() => _saver = saver)),
        );
      },
    );
    return Column(
      children: [
        Text(
          s.setupScreensaverHint,
          textAlign: TextAlign.center,
          style: TextStyle(fontFamily: fluxerSetupFont, color: FluxerSetupBrand.text, fontSize: (_phone ? 14 : 18) * scale, fontWeight: FontWeight.w500),
        ),
        SizedBox(height: 4 * scale),
        Expanded(child: Align(alignment: _phone ? Alignment.topCenter : Alignment.center, child: grid)),
      ],
    );
  }

  Widget _updates(FluxerStrings s, double scale) {
    final example = AnimatedOpacity(
      opacity: _banners ? 1 : 0.35,
      duration: const Duration(milliseconds: 200),
      child: Container(
        foregroundDecoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFF3A4A75)),
        ),
        child: ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.asset(_asset('banners'), height: (_phone ? 84 : 112) * scale)),
      ),
    );
    List<Widget> rows({required bool picture}) => [
      if (FluxerBackgroundUpdate.supported || debugFluxerSetupUpdates) ...[
        _RadioRow(
          label: s.updateModeAlways,
          hint: s.updateModeAlwaysHint,
          selected: _autoInstall,
          onTap: () => setState(() => _autoInstall = true),
        ),
        _RadioRow(
          label: s.updateModeManual,
          hint: s.updateModeManualHint,
          selected: !_autoInstall,
          onTap: () => setState(() => _autoInstall = false),
        ),
      ],
      if (AppDistribution.supportsInAppUpdates || debugFluxerSetupUpdates)
        _SwitchRow(
          label: s.betaUpdates,
          hint: s.betaUpdatesSubtitle,
          value: _beta,
          onTap: () => setState(() => _beta = !_beta),
        ),
      _SwitchRow(
        label: s.banners,
        hint: s.bannersHint,
        value: _banners,
        picture: picture ? example : null,
        onTap: () => setState(() => _banners = !_banners),
      ),
    ];
    // Todo a la vista, sin desplazarse: con poco alto o letra grande, se encoge.
    return LayoutBuilder(
      builder: (context, box) => Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: SizedBox(
            width: math.min(box.maxWidth, 1014 * scale),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: _phone ? 0 : 10, vertical: (_phone ? 4 : 10) * scale),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                spacing: (_phone ? 8 : 14) * scale,
                // En un móvil pequeño, sin la imagen de ejemplo: que se lea bien.
                children: rows(picture: !_phone || box.maxHeight > MediaQuery.textScalerOf(context).scale(560)),
              ),
            ),
          ),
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

  Widget _phoneList(
    FluxerStrings s,
    String title,
    String hint,
    Map<String, String> options,
    String selected,
    ValueChanged<String> pick,
    Widget Function(String value) preview,
  ) =>
      _phoneStep(
        s,
        title: title,
        preview: _framed(SetupPreview(child: preview(selected))),
        name: options[selected] ?? selected,
        description: hint,
        picker: FluxerSetupDropdown<String>(
          label: title,
          value: options.containsKey(selected) ? selected : options.keys.first,
          items: [for (final e in options.entries) (e.key, e.value)],
          onChanged: (v) => setState(() => pick(v)),
        ),
      );

  Widget _phoneSaver(FluxerStrings s) {
    final savers = _offeredSavers;
    // El que tiene, si no es de estos (o está apagado): seguir lo deja igual.
    const own = (image: '', style: FluxerScreensaver.moonfin, video: null);
    final ownName = _prefs.get(UserPreferences.screensaverEnabled) ? s.screensaverOwn : s.screensaverOff;
    String nameOf(_Saver saver) => saver == own ? ownName : s.screensaverName(saver.image);
    final selected = _saver ?? own;
    return _phoneStep(
      s,
      title: s.setupScreensaver,
      preview: _framed(
        selected == own
            ? const ColoredBox(color: Colors.black, child: Icon(Icons.nightlight_outlined, color: FluxerSetupBrand.muted, size: 56))
            : Image.asset(_asset('screensaver_${selected.image}'), fit: BoxFit.cover),
      ),
      name: nameOf(selected),
      description: s.setupScreensaverHint,
      picker: FluxerSetupDropdown<_Saver>(
        label: s.setupScreensaver,
        value: selected,
        items: [for (final saver in [if (_currentSaver() == null) own, ...savers]) (saver, nameOf(saver))],
        onChanged: (v) => setState(() => _saver = v == own ? null : v),
      ),
    );
  }
}

/// Una de varias opciones, con explicación.
class _RadioRow extends StatelessWidget {
  const _RadioRow({required this.label, required this.hint, required this.selected, required this.onTap});

  final String label;
  final String hint;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scale = FluxerSetupBrand.scaleOf(context);
    return MergeSemantics(
      child: _Choice(
        selected: selected,
        autofocus: false,
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 8 * scale, vertical: 4 * scale),
          child: _OptionText(label: label, hint: hint, trailing: _Mark(selected)),
        ),
      ),
    );
  }
}

/// Una tarjeta de encender y apagar.
class _SwitchRow extends StatelessWidget {
  const _SwitchRow({required this.label, required this.hint, required this.value, this.picture, required this.onTap});

  final String label;
  final String hint;
  final bool value;

  /// Al lado del texto; en el móvil, debajo.
  final Widget? picture;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final phone = PlatformDetection.useMobileUi;
    final scale = FluxerSetupBrand.scaleOf(context);
    final picture = this.picture;
    final toggle = ExcludeFocus(
      child: IgnorePointer(
        child: Switch(
          value: value,
          onChanged: (_) {},
          activeThumbColor: const Color(0xFF00020F),
          activeTrackColor: FluxerSetupBrand.accent,
          inactiveThumbColor: FluxerSetupBrand.text,
          inactiveTrackColor: const Color(0xFF0B1530),
          trackOutlineColor: WidgetStatePropertyAll(value ? FluxerSetupBrand.accent : FluxerSetupBrand.muted),
        ),
      ),
    );
    final row = Row(
      children: [
        Expanded(child: _OptionText(label: label, hint: hint, trailing: picture != null && !phone ? null : toggle)),
        if (picture != null && !phone) ...[SizedBox(width: 16 * scale), picture, SizedBox(width: 24 * scale), toggle],
      ],
    );
    return MergeSemantics(
      child: _Choice(
        selected: value,
        autofocus: false,
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 8 * scale, vertical: 4 * scale),
          child: picture != null && phone
              ? Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 12, children: [row, picture])
              : row,
        ),
      ),
    );
  }
}

/// Una opción con imagen.
class FluxerSetupCard extends StatelessWidget {
  const FluxerSetupCard({
    super.key,
    required this.image,
    required this.label,
    this.hint,
    this.aspect,
    required this.selected,
    this.autofocus = false,
    required this.onTap,
  });

  final String image;
  final String label;
  final String? hint;

  /// Ancho entre alto de la imagen; sin él, llena lo que quede.
  final double? aspect;

  final bool selected;
  final bool autofocus;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final picture = ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Image.asset(image, fit: BoxFit.cover, width: double.infinity),
    );
    return _Choice(
      selected: selected,
      autofocus: autofocus,
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (aspect != null) AspectRatio(aspectRatio: aspect!, child: picture) else Expanded(child: picture),
          const SizedBox(height: 8),
          _OptionText(label: label, hint: hint, trailing: _Mark(selected)),
        ],
      ),
    );
  }
}

/// Una opción de texto.
class FluxerSetupOption extends StatelessWidget {
  const FluxerSetupOption({
    super.key,
    this.leading,
    required this.label,
    required this.selected,
    this.autofocus = false,
    this.focusNode,
    this.onFocus,
    required this.onTap,
  });

  final Widget? leading;
  final String label;
  final bool selected;
  final bool autofocus;
  final FocusNode? focusNode;

  /// También al pasar el ratón por encima.
  final VoidCallback? onFocus;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => _Choice(
        selected: selected,
        autofocus: autofocus,
        focusNode: focusNode,
        onFocus: onFocus,
        onTap: onTap,
        child: _OptionText(leading: leading, label: label, trailing: _Mark(selected)),
      );
}

class _Mark extends StatelessWidget {
  const _Mark(this.selected);

  final bool selected;

  @override
  Widget build(BuildContext context) => Icon(
        selected ? Icons.check_circle : Icons.circle_outlined,
        size: (PlatformDetection.useMobileUi ? 26 : 30) * FluxerSetupBrand.scaleOf(context),
        color: selected ? FluxerSetupBrand.accent : FluxerSetupBrand.text,
      );
}

class _OptionText extends StatelessWidget {
  const _OptionText({this.leading, required this.label, this.hint, required this.trailing});

  final Widget? leading;
  final String label;
  final String? hint;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final scale = FluxerSetupBrand.scaleOf(context);
    final phone = PlatformDetection.useMobileUi;
    TextStyle style(double size, Color color, FontWeight weight) =>
        TextStyle(fontFamily: fluxerSetupFont, color: color, fontSize: size * scale, fontWeight: weight);
    return Row(
      children: [
        if (leading case final leading?) ...[leading, const SizedBox(width: 14)],
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: style(hint == null ? (phone ? 15 : 18) : (phone ? 18 : 24), Colors.white, FontWeight.w800)),
              if (hint != null) Text(hint!, style: style(phone ? 13 : 16, FluxerSetupBrand.text, FontWeight.w500)),
            ],
          ),
        ),
        const SizedBox(width: 8),
        ?trailing,
      ],
    );
  }
}

class _Choice extends StatefulWidget {
  const _Choice({required this.selected, required this.autofocus, this.focusNode, this.onFocus, required this.onTap, required this.child});

  final bool selected;
  final bool autofocus;
  final FocusNode? focusNode;
  final VoidCallback? onFocus;
  final VoidCallback onTap;
  final Widget child;

  @override
  State<_Choice> createState() => _ChoiceState();
}

class _ChoiceState extends State<_Choice> {
  bool _focused = false;

  /// Con los colores de Fluxer: lo elegido, azul; el brillo, para lo enfocado
  /// (en el móvil, sin foco, para lo elegido).
  BoxDecoration _decoration() {
    final glow = _focused || (PlatformDetection.useMobileUi && widget.selected);
    return BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: widget.selected ? const [Color(0xFF04164A), Color(0xFF0A2E9C)] : const [Color(0xFF0B1530), Color(0xFF0E1A38)],
      ),
      borderRadius: BorderRadius.circular(16),
      border: Border.all(
        color: glow
            ? FluxerSetupBrand.accent
            : widget.selected
                ? FluxerSetupBrand.accent.withValues(alpha: 0.55)
                : const Color(0xFF3A4A75),
        width: glow ? 3 : 2,
      ),
      boxShadow: [BoxShadow(color: FluxerSetupBrand.accent.withValues(alpha: glow ? 0.45 : 0), blurRadius: 16)],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: widget.selected,
      child: FluxerHoverFocus(child: InkWell(
        autofocus: widget.autofocus,
        focusNode: widget.focusNode,
        borderRadius: BorderRadius.circular(14),
        onFocusChange: (f) {
          setState(() => _focused = f);
          if (!f) return;
          widget.onFocus?.call();
          if (FluxerHoverFocus.changing) return;
          unawaited(Scrollable.ensureVisible(context, alignment: 0.5, duration: const Duration(milliseconds: 150)));
        },
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.all(10),
          decoration: _decoration(),
          child: widget.child,
        ),
      )),
    );
  }
}
