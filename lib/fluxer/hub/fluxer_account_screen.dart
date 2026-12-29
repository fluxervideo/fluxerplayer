// FluxerPlayer: Ajustes → «Mi cuenta Fluxer».

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/services/log_service.dart';
import '../../preference/user_preferences.dart';
import '../../ui/screens/settings/settings_app_bar.dart';
import '../../ui/widgets/settings/settings_panel.dart';
import '../../ui/widgets/settings/settings_section_header.dart';
import '../../ui/widgets/sign_in_qr_code.dart';
import '../../util/platform_detection.dart';
import '../fluxer_routes.dart';
import '../fluxer_strings.dart';
import 'fluxer_hub_client.dart';
import '../widgets/fluxer_tile.dart';
import 'fluxer_recharge_screen.dart';
import '../performance/fluxer_performance.dart';
import '../performance/fluxer_performance_screen.dart';
import 'fluxer_speed_test_screen.dart';
import 'fluxer_subscription_card.dart';
import '../sound/fluxer_sounds.dart';

class FluxerAccountScreen extends StatefulWidget {
  const FluxerAccountScreen({super.key});

  @override
  State<FluxerAccountScreen> createState() => _FluxerAccountScreenState();
}

class _FluxerAccountScreenState extends State<FluxerAccountScreen> {
  final _client = FluxerHubClient.instance;
  final _prefs = GetIt.instance<UserPreferences>();

  bool _loading = true;
  bool _linked = false;
  Map<String, dynamic>? _me;
  bool _sendingDiagnostic = false;
  bool _openingYear = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final me = await _client.isLinked ? await _client.me() : null;
    // me() borra el token si el Hub dice que ya no está vinculada; sin
    // conexión lo deja (sigue vinculada, solo que sin datos ahora mismo).
    final linked = await _client.isLinked;
    if (!mounted) return;
    setState(() {
      _linked = linked;
      _me = me;
      _loading = false;
    });
  }

  Map<String, dynamic>? _map(String key) => (_me?[key] as Map?)?.cast<String, dynamic>();

  /// QR para abrir [url] en el móvil (desde la tele).
  Future<void> _open(String url, String title) async {
    final s = FluxerStrings.of(context);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(s.scanWithPhone, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            SignInQrCode(data: url, size: 220),
            const SizedBox(height: 12),
            SelectableText(
              Uri.parse(url).host + Uri.parse(url).path,
              style: TextStyle(color: AppColorScheme.accent, fontWeight: FontWeight.w600),
            ),
          ],
        ),
        actions: [
          FilledButton(autofocus: true, onPressed: () => Navigator.pop(ctx), child: Text(s.gotIt)),
        ],
      ),
    );
  }

  Future<void> _openYear() async {
    final s = FluxerStrings.of(context);
    setState(() => _openingYear = true);
    final url = await _client.yearInFluxer();
    if (!mounted) return;
    setState(() => _openingYear = false);

    if (url != null && PlatformDetection.isTV) return _open(url, s.yearInFluxer);
    var opened = false;
    try {
      opened = url != null && await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!opened && mounted) {
      FluxerSounds.play(FluxerSound.error);
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(s.yearInFluxerFailed)));
    }
  }

  Future<void> _sendDiagnostic() async {
    final s = FluxerStrings.of(context);
    final send = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.sendDiagnostic),
        content: SizedBox(width: 480, child: Text(s.sendDiagnosticHelp)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(s.back)),
          FilledButton(autofocus: true, onPressed: () => Navigator.pop(ctx, true), child: Text(s.send)),
        ],
      ),
    );
    if (send != true || !mounted) return;

    setState(() => _sendingDiagnostic = true);
    String message;
    try {
      final id = await _client.diagnostics(
        GetIt.instance<LogService>().exportText(maxEntries: 5000),
      );
      message = id == null ? s.reportNeedsFluxerLogin : s.reportSent;
    } catch (_) {
      message = s.reportFailed;
      FluxerSounds.play(FluxerSound.error);
    }
    if (!mounted) return;
    setState(() => _sendingDiagnostic = false);
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    return Scaffold(
      appBar: buildSettingsAppBar(context, Text(s.fluxerAccount)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _linked
              ? _linkedBody(s)
              : ListView(padding: EdgeInsets.only(top: 8, bottom: _bottomPad(context)), children: _unlinkedTiles(s)),
    );
  }

  // Como Moonfin: deja sitio a la barra de botones del móvil.
  double _bottomPad(BuildContext context) =>
      (PlatformDetection.isTV ? 96.0 : 24.0) + MediaQuery.paddingOf(context).bottom;

  List<Widget> _unlinkedTiles(FluxerStrings s) => [
    Padding(
      padding: const EdgeInsets.all(16),
      child: Text(s.fluxerAccountUnlinked),
    ),
    FluxerTile(
      autofocus: true,
      leading: const Icon(Icons.qr_code_2),
      title: Text(s.signInWithFluxer),
      subtitle: Text(s.signInWithFluxerSubtitle),
      onTap: () => context.go('$fluxerLoginPath?add=1'),
    ),
    ..._diagnosticTiles(s, linked: false),
  ];

  // Como las demás categorías de Ajustes: los botones en la columna. En tele
  // y ordenador la suscripción va en el panel de la derecha
  // (FluxerSettingsPane); en el móvil, arriba de los botones.
  Widget _linkedBody(FluxerStrings s) {
    final phone = PlatformDetection.useMobileUi;
    return ListView(
      padding: EdgeInsets.only(bottom: _bottomPad(context)),
      children: [
        if (phone) const Padding(
          padding: EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: FluxerSubscriptionCard(fill: true, autofocus: true),
        ),
        ..._optionTiles(s, autofocus: !phone),
      ],
    );
  }

  List<Widget> _optionTiles(FluxerStrings s, {bool autofocus = false}) {
    final referral = _map('referral');
    return [
      // Sin `enabled`: en la tele perdería el foco mientras se prepara.
      FluxerTile(
        autofocus: autofocus,
        leading: _openingYear
            ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(Icons.auto_awesome),
        title: Text(s.yearInFluxer),
        subtitle: Text(s.yearInFluxerSubtitle),
        onTap: () {
          if (!_openingYear) _openYear();
        },
      ),
      if (!fluxerManagedAccount(_me)) ...[
        _header(s.paymentsSection),
        FluxerTile(
          leading: const Icon(Icons.account_balance_wallet_outlined),
          title: Text(s.recharge),
          subtitle: Text(s.rechargeSubtitle),
          onTap: () => openFluxerRecharge(context),
        ),
      ],
      _header(s.speedTestSection),
      FluxerTile(
        leading: const Icon(Icons.speed),
        title: Text(s.speedTest),
        subtitle: Text(s.speedTestSubtitle),
        onTap: () => context.pushSettingsScreen(const FluxerSpeedTestScreen()),
      ),
      if (FluxerPerformance.offered)
        FluxerTile(
          leading: const Icon(Icons.bolt_rounded),
          title: Text(s.performanceTest),
          subtitle: Text(s.performanceSubtitle),
          onTap: () => context.pushSettingsScreen(const FluxerPerformanceScreen()),
        ),
      if (referral != null) ...[
        _header(s.inviteSection),
        // Solo el código; al pulsar se copia el enlace (en la tele, donde
        // copiar no sirve, se enseña su QR).
        FluxerTile(
          leading: const Icon(Icons.card_giftcard),
          title: Text(s.inviteCode(_inviteCode(referral['share_url'] as String))),
          subtitle: Text(
            '${s.inviteHelp(referral['reward_amount'] as num?)} '
            '${PlatformDetection.isTV ? s.inviteTapForQr : s.inviteTapToCopy}',
          ),
          trailing: Icon(PlatformDetection.isTV ? Icons.qr_code_2 : Icons.copy_rounded),
          onTap: () async {
            final url = referral['share_url'] as String;
            if (PlatformDetection.isTV) {
              await _open(url, s.inviteTitle);
              return;
            }
            await Clipboard.setData(ClipboardData(text: url));
            if (mounted) {
              ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(s.inviteCopied)));
            }
          },
        ),
      ],
      ..._diagnosticTiles(s, linked: true),
      // «Cerrar sesión» está en el menú del usuario (la foto) y ya desvincula
      // la app de FluxerHub: aquí no hace falta un botón igual.
    ];
  }

  List<Widget> _diagnosticTiles(FluxerStrings s, {required bool linked}) => [
    _header(s.diagnosticSection),
    ListenableBuilder(
      listenable: _prefs,
      builder: (context, _) {
        final on = _prefs.get(UserPreferences.diagnosticLoggingEnabled);
        return FluxerTile(
          leading: const Icon(Icons.troubleshoot),
          title: Text(s.recordDiagnostic),
          subtitle: Text(s.recordDiagnosticHelp),
          trailing: ExcludeFocus(child: IgnorePointer(child: Switch(value: on, onChanged: (_) {}))),
          onTap: () => _prefs.set(UserPreferences.diagnosticLoggingEnabled, !on),
        );
      },
    ),
    if (linked)
      FluxerTile(
        enabled: !_sendingDiagnostic,
        leading: _sendingDiagnostic
            ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(Icons.upload_file),
        title: Text(s.sendDiagnostic),
        subtitle: Text(s.sendDiagnosticSubtitle),
        onTap: _sendDiagnostic,
      ),
  ];

  /// «https://www.fluxer.video/r/RMDSDWYR» → «RMDSDWYR».
  static String _inviteCode(String url) {
    final segments = Uri.tryParse(url)?.pathSegments.where((p) => p.isNotEmpty).toList() ?? const [];
    return segments.isEmpty ? url : segments.last;
  }

  Widget _header(String text) => SettingsSectionHeader(text);
}
