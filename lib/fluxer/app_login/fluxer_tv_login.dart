// FluxerPlayer: Pantalla de entrar en la tele: QR y código para entrar desde el
// móvil o el ordenador; el correo y contraseña, más escondido, en una
// pantalla aparte (con el teclado de la tele).

import 'package:flutter/material.dart';

import '../../ui/widgets/login_scaffold.dart';
import '../../ui/widgets/sign_in_qr_code.dart';
import '../fluxer_strings.dart';
import 'fluxer_login_service.dart';
import 'fluxer_password_form.dart';

class FluxerTvLogin extends StatefulWidget {
  const FluxerTvLogin({
    super.key,
    required this.service,
    required this.code,
    required this.requesting,
    required this.failed,
    required this.connecting,
    required this.error,
    required this.title,
    required this.subtitle,
    required this.primaryFocus,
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

  /// El foco al abrir: «Usar correo y contraseña» (lo único que se pulsa).
  final FocusNode primaryFocus;
  final VoidCallback onNewCode;
  final VoidCallback onApproved;
  final ValueChanged<DateTime> onExtend;
  final VoidCallback onExpired;
  final VoidCallback? onHubUnreachable;
  final VoidCallback? onBack;
  final Widget? footer;

  @override
  State<FluxerTvLogin> createState() => _FluxerTvLoginState();
}

class _FluxerTvLoginState extends State<FluxerTvLogin> {
  bool _password = false;
  FluxerPasswordStage _stage = FluxerPasswordStage.form;
  final _emailFocus = FocusNode();

  @override
  void dispose() {
    _emailFocus.dispose();
    super.dispose();
  }

  void _openPassword() {
    setState(() {
      _password = true;
      _stage = FluxerPasswordStage.form;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _emailFocus.context != null) _emailFocus.requestFocus();
    });
  }

  void _closePassword() {
    setState(() => _password = false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.primaryFocus.context != null) widget.primaryFocus.requestFocus();
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    return LoginBackdrop(
      child: LayoutBuilder(
        builder: (context, box) {
          // Medidas pensadas para 1920 de ancho.
          final k = (box.maxWidth / 1920).clamp(0.45, 1.5).toDouble();
          if (widget.connecting) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircularProgressIndicator(),
                  SizedBox(height: 20 * k),
                  Text(s.connecting, style: TextStyle(fontSize: 30 * k, color: Colors.white)),
                ],
              ),
            );
          }
          final page = _password ? _passwordPage(s, k) : _mainPage(s, k);
          final back = _password ? _closePassword : widget.onBack;
          return Stack(
            children: [
              Positioned.fill(child: page),
              if (widget.error != null)
                Positioned(
                  left: 60 * k,
                  right: 60 * k,
                  bottom: 40 * k,
                  child: FluxerLoginBanner(message: widget.error!, k: k * 1.7, maxWidth: 1100 * k),
                ),
              if (back != null)
                Positioned(
                  top: 40 * k,
                  left: 56 * k,
                  child: FluxerTvButton(k: k * 1.25, icon: Icons.arrow_back, label: s.back, onPressed: back),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _mainPage(FluxerStrings s, double k) {
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(60 * k, 70 * k, 60 * k, 50 * k),
      child: Column(
        children: [
          Image.asset('assets/images/logo_and_text.png', height: 72 * k),
          SizedBox(height: 26 * k),
          Text(widget.title, textAlign: TextAlign.center, style: TextStyle(fontSize: 46 * k, fontWeight: FontWeight.bold, color: Colors.white)),
          if (widget.subtitle != null) ...[
            SizedBox(height: 10 * k),
            Text(widget.subtitle!, textAlign: TextAlign.center, style: TextStyle(fontSize: 26 * k, color: Colors.white70)),
          ],
          SizedBox(height: 40 * k),
          Container(
            constraints: BoxConstraints(maxWidth: 1500 * k),
            padding: EdgeInsets.symmetric(horizontal: 70 * k, vertical: 56 * k),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.white.withValues(alpha: 0.05), Colors.white.withValues(alpha: 0.025)],
              ),
              borderRadius: BorderRadius.circular(28 * k),
              border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
            ),
            child: _codePanel(s, k),
          ),
          SizedBox(height: 40 * k),
          FluxerTvButton(
            k: k * 1.3,
            icon: Icons.lock,
            label: s.usePasswordLink,
            focusNode: widget.primaryFocus,
            onPressed: widget.code == null ? null : _openPassword,
          ),
          if (widget.footer != null) ...[SizedBox(height: 24 * k), widget.footer!],
        ],
      ),
    );
  }

  Widget _codePanel(FluxerStrings s, double k) {
    final code = widget.code;
    if (code == null || widget.failed) {
      if (widget.requesting) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            SizedBox(height: 16 * k),
            Text(s.gettingCode, style: TextStyle(fontSize: 26 * k, color: Colors.white70)),
          ],
        );
      }
      // Un fallo (sin conexión con Fluxer): aquí sí hace falta pedir otro.
      return Center(child: FluxerTvButton(k: k * 1.3, icon: Icons.refresh, label: s.newCode, onPressed: widget.onNewCode));
    }
    final pretty = code.code.length == 6 ? '${code.code.substring(0, 3)} ${code.code.substring(3)}' : code.code;
    final uri = Uri.tryParse(code.approveUrl);
    final shortUrl = uri == null ? code.approveUrl : '${uri.host}${uri.path}';
    final muted = Colors.white.withValues(alpha: 0.85);
    final qr = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SignInQrCode(data: code.approveUrl, size: 300 * k),
        SizedBox(height: 26 * k),
        Text(s.scanQrWithPhone, textAlign: TextAlign.center, style: TextStyle(fontSize: 32 * k, fontWeight: FontWeight.bold, color: Colors.white)),
        SizedBox(height: 8 * k),
        Text(s.tvScanHelp, textAlign: TextAlign.center, style: TextStyle(fontSize: 26 * k, color: muted)),
      ],
    );
    final typed = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(s.tvStep, textAlign: TextAlign.center, style: TextStyle(fontSize: 28 * k, color: muted)),
        SizedBox(height: 12 * k),
        Text(shortUrl, textAlign: TextAlign.center, style: TextStyle(fontSize: 36 * k, fontWeight: FontWeight.bold, color: fluxerLink)),
        SizedBox(height: 30 * k),
        Text(s.typeThisCode, textAlign: TextAlign.center, style: TextStyle(fontSize: 28 * k, color: muted)),
        SizedBox(height: 16 * k),
        Container(
          padding: EdgeInsets.symmetric(horizontal: 40 * k, vertical: 14 * k),
          decoration: BoxDecoration(color: const Color(0xFFCFE5FF), borderRadius: BorderRadius.circular(20 * k)),
          child: Text(
            pretty,
            style: TextStyle(
              fontSize: 76 * k,
              fontWeight: FontWeight.w800,
              letterSpacing: 12 * k,
              color: const Color(0xFF0B1430),
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
        SizedBox(height: 18 * k),
        Text(s.giveCode, textAlign: TextAlign.center, style: TextStyle(fontSize: 24 * k, height: 1.3, color: muted)),
        SizedBox(height: 26 * k),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(width: 22 * k, height: 22 * k, child: const CircularProgressIndicator(strokeWidth: 3, color: fluxerLink)),
            SizedBox(width: 14 * k),
            Text(s.waiting, style: TextStyle(fontSize: 24 * k, color: Colors.white60)),
          ],
        ),
      ],
    );
    final line = Container(width: 2, height: 150 * k, color: Colors.white.withValues(alpha: 0.15));
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Expanded(child: qr),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 30 * k),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              line,
              Padding(
                padding: EdgeInsets.symmetric(vertical: 16 * k),
                child: Text(s.or, style: TextStyle(fontSize: 26 * k, fontWeight: FontWeight.w600, color: Colors.white60)),
              ),
              line,
            ],
          ),
        ),
        Expanded(child: typed),
      ],
    );
  }

  Widget _passwordPage(FluxerStrings s, double k) {
    final title = switch (_stage) {
      FluxerPasswordStage.twoFactor => s.cardTwoFactor,
      FluxerPasswordStage.account => s.chooseAccountTitle,
      _ => s.cardPassword,
    };
    // La tele pone su teclado encima: lo enfocado sube con el scroll.
    return SignInBackScope(
      onBack: _closePassword,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(60 * k, 36 * k, 60 * k, 420 * k),
        child: Column(
          children: [
            Image.asset('assets/images/logo_and_text.png', height: 54 * k),
            SizedBox(height: 18 * k),
            Container(
              constraints: BoxConstraints(maxWidth: 900 * k),
              padding: EdgeInsets.symmetric(horizontal: 50 * k, vertical: 30 * k),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.white.withValues(alpha: 0.05), Colors.white.withValues(alpha: 0.025)],
                ),
                borderRadius: BorderRadius.circular(28 * k),
                border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 64 * k,
                    height: 64 * k,
                    decoration: BoxDecoration(color: fluxerBlue, borderRadius: BorderRadius.circular(18 * k)),
                    child: Icon(Icons.lock, color: Colors.white, size: 36 * k),
                  ),
                  SizedBox(height: 12 * k),
                  Text(title, textAlign: TextAlign.center, style: TextStyle(fontSize: 32 * k, fontWeight: FontWeight.bold, color: Colors.white)),
                  if (_stage == FluxerPasswordStage.form) ...[
                    SizedBox(height: 8 * k),
                    Text(s.tvPasswordHint, textAlign: TextAlign.center, style: TextStyle(fontSize: 24 * k, color: Colors.white60)),
                  ],
                  SizedBox(height: 18 * k),
                  FluxerPasswordForm(
                    k: k * 1.8,
                    tv: true,
                    showHelp: false,
                    service: widget.service,
                    secret: () => widget.code?.secret,
                    emailFocus: _emailFocus,
                    onStage: (stage) {
                      if (mounted && stage != _stage) setState(() => _stage = stage);
                    },
                    onApproved: widget.onApproved,
                    onExtend: widget.onExtend,
                    onExpired: widget.onExpired,
                    onHubUnreachable: widget.onHubUnreachable,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
