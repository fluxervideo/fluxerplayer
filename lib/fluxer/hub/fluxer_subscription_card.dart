// FluxerPlayer: Tarjeta con los datos de la suscripción.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../auth/repositories/session_repository.dart';
import '../fluxer_strings.dart';
import 'fluxer_hub_client.dart';
import 'fluxer_portal.dart';
import 'fluxer_recharge_screen.dart';

/// Barra lateral: el usuario y la suscripción juntos en una tarjeta; el
/// fondo solo se ve con la barra abierta.
/// Fondo de la cabecera y del pie de la barra lateral abierta: el del centro
/// con el doble de opacidad, de borde a borde, para que se distingan del menú.
Color fluxerSidebarBand(Color backing) => backing.withValues(alpha: (backing.a * 2).clamp(0.0, 1.0));

/// Línea entre la cabecera o el pie y el menú.
BorderSide fluxerSidebarBandEdge(bool expanded) =>
    BorderSide(color: expanded ? Colors.white.withValues(alpha: 0.08) : Colors.transparent);

Widget fluxerSidebarAccountBox({required bool expanded, required Color band, required Widget child}) => AnimatedContainer(
  duration: const Duration(milliseconds: 150),
  // De borde a borde, sin márgenes: la cabecera de la barra.
  decoration: BoxDecoration(
    color: expanded ? band : Colors.transparent,
    border: Border(bottom: fluxerSidebarBandEdge(expanded)),
  ),
  child: child,
);

/// Fecha de fin que tiene sentido enseñar: los planes indefinidos llevan una
/// muy lejana.
DateTime? _visibleEnd(DateTime? endsAt) =>
    endsAt != null && endsAt.difference(DateTime.now()).inDays < 3650 ? endsAt : null;

class FluxerSubscriptionCard extends StatefulWidget {
  const FluxerSubscriptionCard({
    super.key,
    this.compact = false,
    this.sidebar = false,
    this.fill = false,
    this.autofocus = false,
    this.serverId,
    this.userId,
    this.onTap,
    this.accountLabel,
  });

  /// Móvil: líneas bajo el nombre, sin caja ni botones grandes.
  final bool compact;

  /// Barra lateral (tele/ordenador): bloque pequeño bajo el usuario, sin botones.
  final bool sidebar;

  /// Ocupa todo el ancho que le den (Ajustes → Mi cuenta Fluxer).
  final bool fill;

  /// «Recargar saldo» con el foco al abrir (mando de la tele).
  final bool autofocus;

  /// La suscripción de este usuario en vez de la del activo
  /// («Cambiar de usuario»).
  final String? serverId;
  final String? userId;

  /// Barra lateral: al pulsar el bloque del plan (abre Mi cuenta Fluxer).
  final VoidCallback? onTap;

  /// Móvil: etiqueta verde de la cuenta («Activo») junto a la del grupo.
  final String? accountLabel;

  @override
  State<FluxerSubscriptionCard> createState() => _FluxerSubscriptionCardState();
}

class _FluxerSubscriptionCardState extends State<FluxerSubscriptionCard> {
  Map<String, dynamic>? _me;

  int _load = 0;
  StreamSubscription<Object?>? _sessionChanges;
  String? _owner;

  static String? get _activeOwner {
    if (!GetIt.instance.isRegistered<SessionRepository>()) return null;
    final session = GetIt.instance<SessionRepository>();
    return '${session.activeServerId}:${session.activeUserId}';
  }

  @override
  void initState() {
    super.initState();
    _owner = _activeOwner;
    _fetch();
    // Sin usuario fijo sigue al activo: la barra lateral no se vuelve a
    // crear al cambiar de usuario.
    if (GetIt.instance.isRegistered<SessionRepository>()) {
      _sessionChanges = GetIt.instance<SessionRepository>().stateStream.listen((_) {
        final owner = _activeOwner;
        if (widget.userId != null || owner == _owner) return;
        _owner = owner;
        if (mounted) setState(() => _me = null);
        _fetch();
      });
    }
  }

  @override
  void dispose() {
    unawaited(_sessionChanges?.cancel());
    super.dispose();
  }

  @override
  void didUpdateWidget(FluxerSubscriptionCard old) {
    super.didUpdateWidget(old);
    if (old.serverId != widget.serverId || old.userId != widget.userId) {
      setState(() => _me = null);
      _fetch();
    }
  }

  void _fetch() {
    final load = ++_load;
    FluxerHubClient.instance.me(serverId: widget.serverId, userId: widget.userId).then((me) {
      if (mounted && load == _load && me != null) setState(() => _me = me);
    });
  }

  Map<String, dynamic>? _map(String key) => (_me?[key] as Map?)?.cast<String, dynamic>();

  @override
  Widget build(BuildContext context) {
    final me = _me;
    if (me == null) return const SizedBox.shrink();
    final s = FluxerStrings.of(context);
    final plan = _map('plan');
    final customer = _map('customer');
    final server = _map('server');

    final status = plan?['status'] as String? ?? '';
    final endsAt = _visibleEnd(DateTime.tryParse(plan?['ends_at'] as String? ?? '')?.toLocal());
    final days = endsAt == null ? null : (endsAt.difference(DateTime.now()).inHours / 24).ceil();
    final renewsAlone = (plan?['auto_renew'] as bool? ?? false) &&
        (plan?['balance_covers_next_renewal'] as bool? ?? false);
    final email = customer?['email'] as String?;
    final balance = (customer?['balance'] as num?)?.toDouble();
    final price = (plan?['next_renewal_price'] as num?)?.toDouble();
    // Renueva sola en ≤7 días y el saldo no llega: aviso en rojo con lo que falta.
    final topUpWarning = status == 'active' &&
            plan?['auto_renew'] == true &&
            plan?['balance_covers_next_renewal'] != true &&
            endsAt != null &&
            days != null &&
            days < 9 && // aviso con menos de 9 días (definitivo)
            price != null &&
            price > 0
        ? s.topUpBefore(endsAt, price - (balance ?? 0))
        : null;

    // Verde activo; ámbar si caduca en ≤7 días sin renovarse solo; rojo si no está activo.
    final Color tone;
    final String label;
    if (status != 'active') {
      tone = AppColorScheme.statusRequested;
      label = plan?['status_label'] as String? ?? s.noPlan;
    } else if (days != null && days <= 7 && !renewsAlone) {
      tone = const Color(0xFFF5A623);
      label = s.subscriptionEndsInDays(days);
    } else {
      tone = AppColorScheme.statusAvailable;
      label = s.subscriptionActive;
    }

    final rows = <(IconData, String)>[
      if (endsAt != null)
        (Icons.event, renewsAlone || plan?['auto_renew'] == true ? s.renewsOn(endsAt) : s.endsOn(endsAt)),
      (Icons.autorenew, plan?['auto_renew'] == true ? s.autoRenewYes : s.autoRenewNo),
      if (price != null && price > 0) (Icons.sell_outlined, s.renewalPrice(price)),
      if (balance != null) (Icons.account_balance_wallet_outlined, s.balance(balance)),
      if (email != null && email.isNotEmpty) (Icons.mail_outline, email),
      if (server?['name'] != null) (Icons.dns_outlined, '${server!['name']} · ${server['status_label'] ?? ''}'),
    ];

    if (widget.sidebar) {
      return _sidebar(s, plan, tone, label, endsAt, renewsAlone || plan?['auto_renew'] == true, balance, email, topUpWarning);
    }

    // Con la prueba, sin plan o caducado: hay que recargar y elegir plan.
    final trial = plan?['is_trial'] == true;
    final notice = trial ? s.trialNotice : (status != 'active' ? s.noPlanNotice : null);
    return widget.compact
        ? _compact(
            s,
            plan,
            tone,
            label,
            notice,
            topUpWarning,
            autoRenew: plan?['auto_renew'] == true,
            endsAt: endsAt,
            renews: renewsAlone || plan?['auto_renew'] == true,
            balance: balance,
            email: email,
            server: server,
          )
        : _wide(s, plan, tone, label, rows, notice, topUpWarning);
  }

  void _openPlans(String title) => openFluxerPortal(context, 'plans', title: title, serverId: widget.serverId, userId: widget.userId);

  Widget _sidebar(
    FluxerStrings s,
    Map<String, dynamic>? plan,
    Color tone,
    String label,
    DateTime? endsAt,
    bool renews,
    double? balance,
    String? email,
    String? topUpWarning,
  ) {
    final muted = Colors.white.withValues(alpha: 0.6);
    final trial = plan?['is_trial'] == true;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        // El email bajo el nombre (avatar de 40 + márgenes de la fila del usuario).
        if (email != null && email.isNotEmpty)
          Transform.translate(
            offset: const Offset(0, -12),
            child: Padding(
              padding: const EdgeInsets.only(left: 66, right: 12),
              child: Text(email, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: muted, fontSize: 12)),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
          child: Material(
            color: Colors.white.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(14),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: widget.onTap,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Icon(
                          trial ? Icons.hourglass_bottom_rounded : Icons.workspace_premium_outlined,
                          size: 18,
                          color: const Color(0xFFF5C451),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            plan?['name'] as String? ?? s.noPlan,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w700),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: tone.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(label, style: TextStyle(color: tone, fontSize: 11, fontWeight: FontWeight.w700)),
                        ),
                      ],
                    ),
                    // Sus grupos con ventajas («Usuario de lanzamiento»).
                    if (_groups.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Padding(
                        padding: const EdgeInsets.only(left: 26),
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [for (final g in _groups) _groupChip(g, small: true)],
                        ),
                      ),
                    ],
                    if (endsAt != null) ...[
                      const SizedBox(height: 4),
                      Padding(
                        padding: const EdgeInsets.only(left: 26),
                        child: Text(
                          renews ? s.renewsOn(endsAt) : s.endsOn(endsAt),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: tone == AppColorScheme.statusAvailable ? muted : tone, fontSize: 12),
                        ),
                      ),
                    ],
                    if (balance != null) ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Divider(height: 1, thickness: 1, color: Colors.white.withValues(alpha: 0.08)),
                      ),
                      Row(
                        children: [
                          Expanded(child: Text(s.availableBalance, style: TextStyle(color: muted, fontSize: 12))),
                          Text(
                            s.money(balance),
                            style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ],
                    // FLUXER: aquí es donde más se ve el aviso de recargar.
                    if (topUpWarning != null) ...[
                      const SizedBox(height: 10),
                      _topUpWarning(topUpWarning, 12),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Grupos del cliente con ventajas («Usuario de lanzamiento»), del Hub.
  List<String> get _groups => ((_map('customer')?['groups'] as List?) ?? const []).whereType<String>().toList();

  /// Etiqueta de un grupo: verde, en mayúsculas, como en la web.
  Widget _groupChip(String name, {bool small = false}) => Container(
    padding: EdgeInsets.symmetric(horizontal: small ? 8 : 10, vertical: small ? 2 : 4),
    decoration: BoxDecoration(
      color: AppColorScheme.statusAvailable.withValues(alpha: 0.16),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      name.toUpperCase(),
      style: TextStyle(
        color: AppColorScheme.statusAvailable,
        fontWeight: FontWeight.w700,
        fontSize: small ? 10 : 12,
        letterSpacing: 0.4,
      ),
    ),
  );

  Widget _chip(Color tone, String label) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: tone.withValues(alpha: 0.16),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: tone.withValues(alpha: 0.6)),
    ),
    child: Text(label, style: TextStyle(color: tone, fontWeight: FontWeight.w600, fontSize: 13)),
  );

  // «Recargar saldo» con el color principal: es lo que más importa.
  ButtonStyle _rechargeStyle() => FilledButton.styleFrom(
    backgroundColor: AppColorScheme.accent,
    foregroundColor: AppColorScheme.onAccent,
  );

  static final _smallButtonStyle = OutlinedButton.styleFrom(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
  );

  Widget _topUpWarning(String text, double fontSize) {
    const red = Color(0xFFFF5252);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: red.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: red.withValues(alpha: 0.6)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.warning_amber_rounded, size: fontSize + 4, color: red),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: fontSize, height: 1.3, color: red, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  Widget _wide(
    FluxerStrings s,
    Map<String, dynamic>? plan,
    Color tone,
    String label,
    List<(IconData, String)> rows,
    String? notice,
    String? topUpWarning,
  ) {
    final accent = AppColorScheme.accent;
    const bigText = TextStyle(fontSize: 16, fontWeight: FontWeight.bold);
    final muted = AppColorScheme.onSurface.withValues(alpha: 0.75);
    return Container(
      width: widget.fill ? null : 380,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppColorScheme.surface.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColorScheme.onSurface.withValues(alpha: 0.12)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Image.asset('assets/icons/app_icon.png', width: 28, height: 28),
              const SizedBox(width: 10),
              Text(
                s.yourSubscription,
                style: TextStyle(fontSize: 13, letterSpacing: 0.6, color: muted, fontWeight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            plan?['name'] as String? ?? s.noPlan,
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: AppColorScheme.onSurface),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [_chip(tone, label), for (final g in _groups) _groupChip(g)],
          ),
          const SizedBox(height: 18),
          for (final (icon, text) in rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  Icon(icon, size: 18, color: muted),
                  const SizedBox(width: 10),
                  Expanded(child: Text(text, style: TextStyle(fontSize: 15, color: muted))),
                ],
              ),
            ),
          if (topUpWarning != null) ...[
            const SizedBox(height: 4),
            _topUpWarning(topUpWarning, 14),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 8),
          if (notice != null) ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: accent.withValues(alpha: 0.45)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline, size: 20, color: accent),
                  const SizedBox(width: 10),
                  Expanded(child: Text(notice, style: TextStyle(fontSize: 14, height: 1.35, color: AppColorScheme.onSurface))),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],
          // Recargar saldo dentro de la app (fluxer_recharge_screen.dart);
          // planes y cuenta, en el portal.
          FilledButton.icon(
            autofocus: widget.autofocus,
            style: _rechargeStyle(),
            onPressed: () => openFluxerRecharge(context, serverId: widget.serverId, userId: widget.userId),
            icon: const Icon(Icons.account_balance_wallet_outlined, size: 22),
            label: Padding(padding: const EdgeInsets.symmetric(vertical: 14), child: Text(s.recharge, style: bigText)),
          ),
          const SizedBox(height: 10),
          if (notice != null) ...[
            FilledButton.tonalIcon(
              onPressed: () => _openPlans(s.choosePlan),
              icon: const Icon(Icons.playlist_add_check, size: 22),
              label: Padding(padding: const EdgeInsets.symmetric(vertical: 14), child: Text(s.choosePlan, style: bigText)),
            ),
            const SizedBox(height: 10),
          ],
          Row(
            children: [
              if (notice == null) ...[
                Expanded(
                  child: OutlinedButton.icon(
                    style: _smallButtonStyle,
                    onPressed: () => _openPlans(s.changePlan),
                    icon: const Icon(Icons.swap_horiz, size: 18),
                    label: Text(s.changePlan, maxLines: 1, softWrap: false, overflow: TextOverflow.fade),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: OutlinedButton.icon(
                  style: _smallButtonStyle,
                  onPressed: () => openFluxerPortal(context, 'account', title: s.fluxerAccount, serverId: widget.serverId, userId: widget.userId),
                  icon: const Icon(Icons.person_outline, size: 18),
                  label: Text(s.myAccount, maxLines: 1, softWrap: false, overflow: TextOverflow.fade),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _compact(
    FluxerStrings s,
    Map<String, dynamic>? plan,
    Color tone,
    String label,
    String? notice,
    String? topUpWarning, {
    required bool autoRenew,
    required DateTime? endsAt,
    required bool renews,
    required double? balance,
    required String? email,
    required Map<String, dynamic>? server,
  }) {
    final onSurface = AppColorScheme.onSurface;
    final muted = onSurface.withValues(alpha: 0.7);
    final accent = AppColorScheme.accent;
    const green = Color(0xFF34C759);
    final accountLabel = widget.accountLabel;

    Widget info(IconData icon, String text, {Color? iconColor, bool strong = false}) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: iconColor ?? muted),
        const SizedBox(width: 7),
        Flexible(
          child: Text(
            text,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 13.5, color: strong ? onSurface : muted, fontWeight: strong ? FontWeight.w600 : FontWeight.w400),
          ),
        ),
      ],
    );

    final chips = <Widget>[
      if (accountLabel != null) _filledChip(accountLabel, green),
      // El estado del plan solo si no está bien (caduca pronto o caducado).
      if (tone != AppColorScheme.statusAvailable) _chip(tone, label),
      for (final g in _groups) _goldChip(g),
    ];
    final serverName = server?['name'] as String?;
    final serverStatus = server?['status_label'] as String?;

    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (chips.isNotEmpty) ...[
            Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 6, children: chips),
            const SizedBox(height: 12),
          ],
          // Plan, renovación y saldo en una caja.
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.28),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: onSurface.withValues(alpha: 0.14)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                IntrinsicHeight(
                  child: Row(
                    children: [
                      Expanded(
                        child: Center(
                          child: info(Icons.workspace_premium_outlined, plan?['name'] as String? ?? s.noPlan, iconColor: accent, strong: true),
                        ),
                      ),
                      VerticalDivider(width: 12, thickness: 1, color: onSurface.withValues(alpha: 0.18)),
                      Expanded(
                        child: Center(
                          child: info(Icons.autorenew, autoRenew ? s.autoRenewYes : s.autoRenewNo, iconColor: accent),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 16,
                  runSpacing: 6,
                  children: [
                    if (balance != null) info(Icons.account_balance_wallet_outlined, s.balanceShort(balance), strong: true),
                    if (endsAt != null) info(Icons.event, renews ? s.renewsOn(endsAt) : s.endsOn(endsAt)),
                  ],
                ),
              ],
            ),
          ),
          if ((email != null && email.isNotEmpty) || serverName != null) ...[
            const SizedBox(height: 10),
            if (email != null && email.isNotEmpty) info(Icons.mail_outline, email),
            if (serverName != null) ...[
              const SizedBox(height: 4),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.dns_outlined, size: 18, color: muted),
                  const SizedBox(width: 7),
                  Text(serverName, style: TextStyle(fontSize: 13.5, color: muted)),
                  if (serverStatus != null && serverStatus.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    Container(width: 7, height: 7, decoration: const BoxDecoration(color: green, shape: BoxShape.circle)),
                    const SizedBox(width: 5),
                    Text(serverStatus, style: TextStyle(fontSize: 13.5, color: onSurface, fontWeight: FontWeight.w600)),
                  ],
                ],
              ),
            ],
          ],
          if (topUpWarning != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: _topUpWarning(topUpWarning, 12),
            ),
          if (notice != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(notice, textAlign: TextAlign.center, style: TextStyle(fontSize: 12, height: 1.3, color: accent)),
            ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 46,
                  child: FilledButton.icon(
                    style: _rechargeStyle().copyWith(
                      shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                    ),
                    onPressed: () => openFluxerRecharge(context, serverId: widget.serverId, userId: widget.userId),
                    icon: const Icon(Icons.account_balance_wallet_outlined, size: 20),
                    label: Text(s.recharge, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SizedBox(
                  height: 46,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: onSurface,
                      backgroundColor: Colors.white.withValues(alpha: 0.04),
                      side: BorderSide(color: onSurface.withValues(alpha: 0.25)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: () => _openPlans(notice != null ? s.choosePlan : s.changePlan),
                    icon: Icon(notice != null ? Icons.playlist_add_check : Icons.swap_horiz, size: 20),
                    label: Text(
                      notice != null ? s.choosePlan : s.changePlan,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _filledChip(String text, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.28),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: color.withValues(alpha: 0.8)),
    ),
    child: Text(text, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13)),
  );

  /// Grupo del cliente en el móvil: dorado, con estrella.
  Widget _goldChip(String name) {
    const gold = Color(0xFFFFC83C);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: gold.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: gold.withValues(alpha: 0.55)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.star_rounded, size: 13, color: gold),
          const SizedBox(width: 4),
          Text(
            name.toUpperCase(),
            style: const TextStyle(color: gold, fontWeight: FontWeight.w700, fontSize: 11, letterSpacing: 0.5),
          ),
        ],
      ),
    );
  }
}
