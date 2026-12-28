// FluxerPlayer: en la pantalla de carga, Inicio se carga antes de abrirse
// (filas y destacados), para que al entrar no aparezca nada de golpe. Lo que
// va pasando sale como texto en FluxerStartupLog.

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:get_it/get_it.dart';

import '../../data/models/media_bar_state.dart';
import '../../data/viewmodels/media_bar_view_model.dart';
import '../../preference/user_preferences.dart';
import '../../ui/screens/home/home_view_model.dart';
import '../fluxer_strings.dart';
import '../home_new/fluxer_home_arrange.dart';
import '../hub/fluxer_server_health.dart';
import '../theme/fluxer_themes.dart';
import 'fluxer_home_layout.dart';
import 'fluxer_startup_artwork.dart';
import 'fluxer_startup_times.dart';

typedef FluxerStartupLine = String Function(FluxerStrings s);

/// En qué va la pantalla de carga, para el texto de arriba.
enum FluxerStartupStage { connecting, loading, opening }

/// Las líneas de la pantalla de carga, de la más antigua a la última.
abstract final class FluxerStartupLog {
  static final lines = ValueNotifier<List<FluxerStartupLine>>(const []);
  static final _servers = <String, FluxerServerState>{};

  /// Conectando, cargando Inicio o, justo antes de abrirlo, abriéndolo (para
  /// que no se quede la pantalla sin nada nuevo mientras se monta).
  static final stage = ValueNotifier<FluxerStartupStage>(FluxerStartupStage.connecting);

  /// Añade una línea y dice en qué posición ha quedado, para [update].
  static int add(FluxerStartupLine line) {
    lines.value = [...lines.value, line];
    return lines.value.length - 1;
  }

  /// Cambia una línea ya puesta (un contador), sin que suba otra.
  static void update(int index, FluxerStartupLine line) {
    final list = [...lines.value];
    if (index < 0 || index >= list.length) return;
    list[index] = line;
    lines.value = list;
  }

  /// Al abrir la pantalla de carga: empieza de cero y sigue a los servidores.
  static void begin() {
    lines.value = const [];
    stage.value = FluxerStartupStage.connecting;
    FluxerStartupPreload.countdown.value = null;
    _servers.clear();
    FluxerServerHealth.startup.value = const [];
    unawaited(FluxerHubHealth.checkAtStartup());
    FluxerServerHealth.startup.addListener(_onServers);
  }

  static void end() => FluxerServerHealth.startup.removeListener(_onServers);

  // Con un solo servidor no se comprueba nada, así que no sale.
  static void _onServers() {
    final servers = FluxerServerHealth.startup.value;
    if (servers.length < 2) return;
    for (final server in servers) {
      if (_servers[server.id] == server.state) continue;
      _servers[server.id] = server.state;
      final name = server.name;
      add(switch (server.state) {
        FluxerServerState.checking => (s) => '$name: ${s.serverConnecting}',
        FluxerServerState.ready => (s) => '$name: ${s.serverReady}',
        FluxerServerState.down => (s) => '$name: ${s.serverUnavailable}',
      });
    }
  }
}

abstract final class FluxerStartupPreload {
  static DateTime? _doneAt;
  static bool _running = false;

  /// Lo que puede esperar la pantalla de carga a las primeras filas; el
  /// resto, y lo que no llegue, sigue cargando al abrirse Inicio.
  static const budget = Duration(seconds: 8);

  /// Lo que pueden esperar las imágenes de lo que se ve al entrar, después
  /// de tener las filas; lo que no llegue lo pinta Inicio como siempre.
  static const artworkBudget = Duration(seconds: 3);

  /// Para la barra de la pantalla de carga: en qué parte va (0, las filas,
  /// con [budget]; 1, las imágenes, con [artworkBudget]), desde cuándo y si ya
  /// ha terminado. La parte que acaba antes deja de contar lo que le sobraba.
  static final countdown = ValueNotifier<({int part, DateTime since, bool done})?>(null);
  static final maxWait = budget + artworkBudget;

  /// Las imágenes de lo que haya, si las filas no han llegado a tiempo.
  static const _lateArtworkBudget = Duration(seconds: 2);

  static Future<void>? _layout;
  static Future<void>? _themeReady;

  // El modo infantil tiene su propio inicio.
  static bool get _applies {
    final getIt = GetIt.instance;
    return getIt.isRegistered<HomeViewModel>() &&
        getIt.isRegistered<MediaBarViewModel>() &&
        !getIt<UserPreferences>().get(UserPreferences.kidsModeEnabled);
  }

  /// Lo que se pide al Hub (el diseño de Inicio y el tema de hoy), que no
  /// depende de los servidores: se puede pedir mientras se comprueban. [run]
  /// espera a lo que aquí haya empezado.
  static void prepare() {
    if (!_applies) return;
    _layout ??= _refreshLayout();
    _themeReady ??= _theme();
  }

  static Future<void> _refreshLayout() async {
    try {
      await FluxerHomeLayout.refresh().timeout(const Duration(seconds: 3));
    } catch (_) {}
  }

  /// Para Inicio al abrirse: true si ya está cargado (o cargándose) desde la
  /// pantalla de carga y no hace falta pedirlo otra vez. Solo vale una vez.
  static bool takeHandled() {
    final done = _doneAt;
    _doneAt = null;
    if (_running) return true;
    return done != null && DateTime.now().difference(done) < const Duration(minutes: 1);
  }

  static Future<void> run(BuildContext context) async {
    if (!_applies) return;
    final getIt = GetIt.instance;
    prepare();
    final layout = _layout!;
    // El tema de hoy, ya puesto al entrar (si cambia, no salta luego).
    final theme = _themeReady!;
    _layout = _themeReady = null;
    _running = true;
    // Recién actualizada, las filas del Hub se esperan aquí: el asistente y el
    // Inicio se abren ya con ellas.
    if (FluxerHomeArrange.missing) {
      FluxerStartupLog.add((s) => s.startupHubRows);
      await FluxerHomeArrange.waitForRows();
    }
    countdown.value = (part: 0, since: DateTime.now(), done: false);
    FluxerStartupLog.stage.value = FluxerStartupStage.loading;
    HomeViewModel? home;
    final seen = <String>{};
    void onRows() {
      for (final row in home!.rows) {
        if (row.isLoading || row.items.isEmpty || !seen.add(row.id)) continue;
        final title = row.title;
        FluxerStartupLog.add((s) => s.startupRowReady(title));
      }
    }

    MediaBarViewModel? bar;
    try {
      final deadline = DateTime.now().add(budget);
      FluxerStartupLog.add((s) => s.startupHomeRows);
      await layout;
      home = getIt<HomeViewModel>();
      bar = getIt<MediaBarViewModel>();
      FluxerStartupLog.add((s) => s.startupHome);
      home.addListener(onRows);
      // Solo se espera a las primeras filas; las demás, por detrás.
      unawaited(home.load().catchError((_) {}));
      final rows = home.firstRowsReady;
      final featured = _featured(bar);
      final left = deadline.difference(DateTime.now());
      await Future.wait([rows, featured, theme]).timeout(left.isNegative ? Duration.zero : left);
      _doneAt = DateTime.now();
      FluxerStartupTimes.mark(FluxerStartupPart.rows);
      if (context.mounted) await _artwork(context, home, bar, artworkBudget);
      FluxerStartupTimes.mark(FluxerStartupPart.covers);
      FluxerStartupLog.add((s) => s.startupHomeReady);
    } on TimeoutException {
      // Sin tiempo: Inicio termina de cargar al abrirse, pero con las imágenes
      // de las filas que sí están (las de ahora o las guardadas).
      FluxerStartupTimes.timedOut = true;
      FluxerStartupTimes.mark(FluxerStartupPart.rows);
      if (context.mounted && home != null && bar != null) await _artwork(context, home, bar, _lateArtworkBudget);
      FluxerStartupTimes.mark(FluxerStartupPart.covers);
    } catch (_) {
      // Si algo falla, Inicio lo carga al abrirse, como siempre.
    } finally {
      final started = countdown.value;
      if (started != null) countdown.value = (part: started.part, since: started.since, done: true);
      home?.removeListener(onRows);
      // Inicio no lo pide otra vez mientras siga cargando.
      if (home != null && home.isLoading) {
        unawaited(_whenIdle(home));
      } else {
        _running = false;
      }
    }
  }

  /// Carátulas de las primeras filas y fondo y logo de los destacados, con
  /// un contador en una sola línea.
  static Future<void> _artwork(BuildContext context, HomeViewModel home, MediaBarViewModel bar, Duration wait) async {
    try {
      final jobs = FluxerStartupArtwork.plan(context, home, bar);
      if (jobs.isEmpty) return;
      countdown.value = (part: 1, since: DateTime.now(), done: false);
      final total = jobs.length;
      final line = FluxerStartupLog.add((s) => s.startupCovers(0, total));
      await FluxerStartupArtwork.run(context, jobs, (done) {
        FluxerStartupLog.update(line, (s) => done >= total ? s.startupCoversReady : s.startupCovers(done, total));
      }).timeout(wait);
    } catch (_) {
      // Sin tiempo o con algún fallo: lo que falte lo pinta Inicio al abrirse.
    }
  }

  static Future<void> _whenIdle(HomeViewModel home) async {
    final idle = Completer<void>();
    void check() {
      if (!home.isLoading && !idle.isCompleted) idle.complete();
    }

    home.addListener(check);
    check();
    await idle.future;
    home.removeListener(check);
    _running = false;
  }

  /// Pregunta al Hub qué tema toca (máx. 3 s; si no contesta, el guardado) y
  /// se baja lo que lleva (otros 3 s).
  static Future<void> _theme() async {
    try {
      await FluxerThemes.refresh().timeout(const Duration(seconds: 3));
      // Sus imágenes, para que salgan ya con el inicio.
      await FluxerThemes.filesReady.timeout(const Duration(seconds: 3));
    } catch (_) {}
    final name = FluxerThemes.active?.name;
    if (name != null && name.isNotEmpty) FluxerStartupLog.add((s) => s.startupThemeReady(name));
  }

  /// Los destacados de arriba: listos, apagados o con error, pero no cargando.
  static Future<void> _featured(MediaBarViewModel bar) async {
    if (bar.state is! MediaBarLoading) return;
    final ready = Completer<void>();
    void check() {
      if (bar.state is! MediaBarLoading && !ready.isCompleted) ready.complete();
    }

    bar.addListener(check);
    try {
      await ready.future;
    } finally {
      bar.removeListener(check);
    }
    if (bar.state is MediaBarReady && bar.items.isNotEmpty) FluxerStartupLog.add((s) => s.startupFeaturedReady);
  }
}
