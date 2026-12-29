// FluxerPlayer: Pantalla de entrar en el ordenador: cuenta de Fluxer (web),
// correo y contraseña (con verificación en dos pasos) y código/QR.

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../ui/widgets/login_scaffold.dart';
import '../../ui/widgets/sign_in_qr_code.dart';
import '../fluxer_strings.dart';
import 'fluxer_login_service.dart';
import 'fluxer_password_form.dart';


class FluxerDesktopLogin extends StatelessWidget {
  const FluxerDesktopLogin({
    super.key,
    required this.service,
    required this.code,
    required this.requesting,
    required this.failed,
    required this.connecting,
    required this.error,
    required this.title,
    required this.subtitle,
    required this.emailFocus,
    required this.onOpenBrowser,
    required this.onCopyCode,
    required this.onNewCode,
    required this.onApproved,
    required this.onExtend,
    required this.onExpired,
    this.onHubUnreachable,
    this.onBack,
    this.footer,
  });

  final FluxerLoginService service;
  final FluxerLoginCode? code;
  final bool requesting;
  final bool failed;
  final bool connecting;
  final String? error;
  final String title;
  final String? subtitle;
  final FocusNode emailFocus;
  final VoidCallback onOpenBrowser;
  final VoidCallback onCopyCode;
  final VoidCallback onNewCode;

  /// El Hub ya la ha aceptado: recoger la sesión sin esperar al siguiente turno.
  final VoidCallback onApproved;

  /// Mientras escribe el código, la petición dura más (el Hub la ha alargado).
  final ValueChanged<DateTime> onExtend;

  /// La petición ya no vale: pedir otra.
  final VoidCallback onExpired;

  /// Sin conexión con Fluxer al entrar con la contraseña: aviso y código nuevo.
  final VoidCallback? onHubUnreachable;
  final VoidCallback? onBack;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    return LoginBackdrop(
      child: LayoutBuilder(
        builder: (context, box) {
          // Todo crece o encoge con la ventana, sin pasarse.
          final wide = box.maxWidth >= 900;
          // En fila tiene que caber también a lo alto, sin desplazarse.
          final fit = wide ? min(box.maxWidth / 1280, box.maxHeight / 850) : box.maxWidth / 1280;
          final k = fit.clamp(wide ? 0.62 : 0.85, 1.15).toDouble();
          final cards = connecting ? _connecting(s, k) : _cards(context, s, k, wide);
          return Stack(
            children: [
              SingleChildScrollView(
                padding: EdgeInsets.symmetric(horizontal: 24 * k, vertical: 28 * k),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: box.maxHeight - 56 * k),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: wide ? 1320 : 520),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Image.asset('assets/images/logo_and_text.png', height: 60 * k),
                          SizedBox(height: 18 * k),
                          Text(
                            title,
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 30 * k, fontWeight: FontWeight.bold, color: Colors.white),
                          ),
                          if (subtitle != null) ...[
                            SizedBox(height: 6 * k),
                            Text(
                              subtitle!,
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 16 * k, color: Colors.white70),
                            ),
                          ],
                          SizedBox(height: 30 * k),
                          cards,
                          if (footer != null) ...[SizedBox(height: 18 * k), footer!],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (error != null)
                Positioned(left: 24 * k, right: 24 * k, bottom: 20 * k, child: FluxerLoginBanner(message: error!, k: k)),
              if (onBack != null && !connecting)
                Positioned(
                  top: 18 * k,
                  left: 22 * k,
                  child: OutlinedButton.icon(
                    onPressed: onBack,
                    icon: const Icon(Icons.arrow_back, size: 20),
                    label: Text(
                      s.back,
                      style: TextStyle(fontSize: 15 * k, fontWeight: FontWeight.w600),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      backgroundColor: Colors.white.withValues(alpha: 0.04),
                      side: BorderSide(color: Colors.white.withValues(alpha: 0.16)),
                      shape: const StadiumBorder(),
                      padding: EdgeInsets.fromLTRB(12 * k, 12 * k, 16 * k, 12 * k),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _connecting(FluxerStrings s, double k) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 60 * k),
      child: Column(
        children: [
          const CircularProgressIndicator(),
          SizedBox(height: 14 * k),
          Text(
            s.connecting,
            style: TextStyle(fontSize: 17 * k, color: Colors.white),
          ),
        ],
      ),
    );
  }

  Widget _cards(BuildContext context, FluxerStrings s, double k, bool wide) {
    final web = _Card(
      k: k,
      icon: Icons.person,
      title: s.cardFluxerAccount,
      child: Column(
        children: [
          Expanded(child: Center(child: fluxerLoginBody(s.cardFluxerAccountHelp, k))),
          SizedBox(height: 18 * k),
          FluxerBigButton(
            k: k,
            label: s.openFluxerAccount,
            icon: Icons.open_in_new,
            green: true,
            onPressed: code == null ? null : onOpenBrowser,
          ),
        ],
      ),
    );
    final password = _Card(
      k: k,
      fill: wide,
      icon: Icons.lock,
      titleBuilder: (step) => switch (step) {
        FluxerPasswordStage.twoFactor => s.cardTwoFactor,
        FluxerPasswordStage.account => s.chooseAccountTitle,
        _ => s.cardPassword,
      },
      passwordCard: (onStage) => FluxerPasswordForm(
        k: k,
        service: service,
        secret: () => code?.secret,
        emailFocus: emailFocus,
        onStage: onStage,
        onApproved: onApproved,
        onExtend: onExtend,
        onExpired: onExpired,
        onHubUnreachable: onHubUnreachable,
      ),
    );
    final other = _Card(
      k: k,
      fill: wide,
      icon: Icons.devices,
      title: s.cardOtherDevice,
      child: Center(child: _codeBlock(context, s, k)),
    );

    if (!wide) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(height: 360 * k, child: web),
          SizedBox(height: 14 * k),
          password,
          SizedBox(height: 14 * k),
          other,
        ],
      );
    }
    final gap = 20 * k;
    return IntrinsicHeight(
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: 450 * k),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: web),
            SizedBox(width: gap),
            Expanded(child: password),
            SizedBox(width: gap),
            Expanded(child: other),
          ],
        ),
      ),
    );
  }

  Widget _codeBlock(BuildContext context, FluxerStrings s, double k) {
    final code = this.code;
    if (code == null || failed) {
      if (requesting) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            SizedBox(height: 12 * k),
            Text(
              s.gettingCode,
              style: TextStyle(fontSize: 15 * k, color: Colors.white70),
            ),
          ],
        );
      }
      return OutlinedButton.icon(
        onPressed: onNewCode,
        icon: const Icon(Icons.refresh, size: 18),
        label: Text(s.newCode),
        style: OutlinedButton.styleFrom(
          foregroundColor: Colors.white,
          side: const BorderSide(color: Colors.white38),
        ),
      );
    }
    final pretty = code.code.length == 6 ? '${code.code.substring(0, 3)} ${code.code.substring(3)}' : code.code;
    final uri = Uri.tryParse(code.approveUrl);
    final shortUrl = uri == null ? code.approveUrl : '${uri.host}${uri.path}';
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Tamaño fijo: el QR por dentro usa LayoutBuilder y no da su altura a
        // IntrinsicHeight (las tarjetas se quedaban cortas y se salía).
        SizedBox(
          width: 180 * k + 20,
          height: 180 * k + 20,
          child: SignInQrCode(data: code.approveUrl, size: 180 * k),
        ),
        SizedBox(height: 14 * k),
        Text(
          s.scanQrWithPhone,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 17 * k, fontWeight: FontWeight.bold, color: Colors.white),
        ),
        SizedBox(height: 4 * k),
        Text(
          s.orTypeCodeOnWeb,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 15 * k, color: Colors.white.withValues(alpha: 0.78)),
        ),
        SizedBox(height: 10 * k),
        Tooltip(
          message: s.clickToCopy,
          child: Material(
            color: const Color(0xFFCFE5FF),
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              onTap: onCopyCode,
              mouseCursor: SystemMouseCursors.click,
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 20 * k, vertical: 6 * k),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      pretty,
                      style: TextStyle(
                        fontSize: 28 * k,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 4,
                        color: const Color(0xFF0B1430),
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    SizedBox(width: 10 * k),
                    Icon(Icons.copy_rounded, size: 20 * k, color: const Color(0xB30B1430)),
                  ],
                ),
              ),
            ),
          ),
        ),
        SizedBox(height: 10 * k),
        Tooltip(
          message: s.openInBrowser,
          child: InkWell(
            onTap: onOpenBrowser,
            mouseCursor: SystemMouseCursors.click,
            borderRadius: BorderRadius.circular(6),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              child: Text(
                shortUrl,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15 * k,
                  fontWeight: FontWeight.w600,
                  color: fluxerLink,
                  decoration: TextDecoration.underline,
                  decorationColor: fluxerLink,
                ),
              ),
            ),
          ),
        ),
        SizedBox(height: 10 * k),
        Text(
          s.giveCode,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 14 * k, height: 1.3, color: Colors.white.withValues(alpha: 0.78)),
        ),
        SizedBox(height: 10 * k),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 2, color: fluxerLink)),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                s.waiting,
                style: TextStyle(fontSize: 13 * k, color: Colors.white60),
              ),
            ),
          ],
        ),
      ],
    );
  }
}


/// Tarjeta: icono en un cuadrado azul, título y contenido centrado.
class _Card extends StatefulWidget {
  const _Card({required this.k, required this.icon, this.title, this.titleBuilder, this.child, this.passwordCard, this.fill = true});

  final double k;

  /// En fila (altura igual para las tres): el contenido ocupa lo que sobra.
  final bool fill;
  final IconData icon;
  final String? title;
  final String Function(FluxerPasswordStage stage)? titleBuilder;
  final Widget? child;
  final Widget Function(ValueChanged<FluxerPasswordStage> onStage)? passwordCard;

  @override
  State<_Card> createState() => _CardState();
}

class _CardState extends State<_Card> {
  FluxerPasswordStage _stage = FluxerPasswordStage.form;

  void _onStage(FluxerPasswordStage stage) {
    if (mounted && stage != _stage) setState(() => _stage = stage);
  }

  @override
  Widget build(BuildContext context) {
    final k = widget.k;
    final title = widget.titleBuilder?.call(_stage) ?? widget.title ?? '';
    return Container(
      padding: EdgeInsets.fromLTRB(24 * k, 28 * k, 24 * k, 26 * k),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.white.withValues(alpha: 0.05), Colors.white.withValues(alpha: 0.025)],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: Column(
        children: [
          Container(
            width: 56 * k,
            height: 56 * k,
            decoration: BoxDecoration(
              color: fluxerBlue,
              borderRadius: BorderRadius.circular(14),
              boxShadow: [BoxShadow(color: fluxerBlue.withValues(alpha: 0.35), blurRadius: 18, offset: const Offset(0, 6))],
            ),
            child: Icon(widget.icon, color: Colors.white, size: 30 * k),
          ),
          SizedBox(height: 14 * k),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 24 * k, fontWeight: FontWeight.bold, color: Colors.white),
          ),
          SizedBox(height: 14 * k),
          if (widget.fill)
            Expanded(child: widget.passwordCard?.call(_onStage) ?? widget.child ?? const SizedBox.shrink())
          else
            widget.passwordCard?.call(_onStage) ?? widget.child ?? const SizedBox.shrink(),
        ],
      ),
    );
  }
}

