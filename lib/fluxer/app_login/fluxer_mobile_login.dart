// FluxerPlayer: Pantalla de entrar en el móvil y la tablet: lo principal es
// «Entrar con mi cuenta de Fluxer» (navegador); el correo y contraseña y el
// código para otro dispositivo van en desplegables. Sin QR: el propio móvil
// no puede escanear su pantalla.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../ui/widgets/login_scaffold.dart';
import '../fluxer_strings.dart';
import 'fluxer_login_service.dart';
import 'fluxer_password_form.dart';

enum _Open { none, password, code }

class FluxerMobileLogin extends StatefulWidget {
  const FluxerMobileLogin({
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

  /// El foco al abrir: el botón principal (sin abrir el teclado).
  final FocusNode primaryFocus;
  final VoidCallback onOpenBrowser;
  final VoidCallback onCopyCode;
  final VoidCallback onNewCode;
  final VoidCallback onApproved;
  final ValueChanged<DateTime> onExtend;
  final VoidCallback onExpired;
  final VoidCallback? onHubUnreachable;
  final VoidCallback? onBack;
  final Widget? footer;

  @override
  State<FluxerMobileLogin> createState() => _FluxerMobileLoginState();
}

class _FluxerMobileLoginState extends State<FluxerMobileLogin> {
  // El formulario cambia de sitio al pasar al código de verificación: con la
  // clave conserva lo escrito y el paso en el que va.
  final _formKey = GlobalKey();
  final _emailFocus = FocusNode();

  _Open _open = _Open.none;
  FluxerPasswordStage _stage = FluxerPasswordStage.form;

  @override
  void dispose() {
    _emailFocus.dispose();
    super.dispose();
  }

  // Sin poner el foco en el correo: el teclado taparía la pantalla. Sale al
  // tocar un campo.
  void _toggle(_Open which) => setState(() => _open = _open == which ? _Open.none : which);

  Future<void> _copyLink(FluxerStrings s, String url) async {
    await Clipboard.setData(ClipboardData(text: url));
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(s.linkCopied), duration: const Duration(seconds: 2)));
  }

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    const k = 1.0;
    // A medias (código de verificación o elegir cuenta): solo esa tarjeta.
    final midway = _open == _Open.password && _stage != FluxerPasswordStage.form;
    return LoginBackdrop(
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) => Stack(
            children: [
              SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 56, 24, 28),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: box.maxHeight - 84),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 480),
                      child: Column(
                        mainAxisAlignment: _open == _Open.none ? MainAxisAlignment.center : MainAxisAlignment.start,
                        children: [
                          Image.asset('assets/images/logo_and_text.png', height: 44),
                          const SizedBox(height: 18),
                          Text(
                            widget.title,
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.white),
                          ),
                          if (widget.subtitle != null) ...[
                            const SizedBox(height: 6),
                            Text(widget.subtitle!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, color: Colors.white70)),
                          ],
                          const SizedBox(height: 26),
                          if (widget.connecting)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 40),
                              child: CircularProgressIndicator(),
                            )
                          else ...[
                            if (!midway) ...[
                              FluxerBigButton(
                                k: k,
                                radius: 999,
                                green: true,
                                icon: Icons.open_in_new,
                                label: s.openFluxerAccount,
                                focusNode: widget.primaryFocus,
                                onPressed: widget.code == null ? null : widget.onOpenBrowser,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                s.openBrowserHint,
                                textAlign: TextAlign.center,
                                style: TextStyle(fontSize: 14.5, height: 1.4, color: Colors.white.withValues(alpha: 0.7)),
                              ),
                              const SizedBox(height: 22),
                              _Toggle(label: s.usePasswordLink, open: _open == _Open.password, onTap: () => _toggle(_Open.password)),
                            ],
                            if (_open == _Open.password) ...[
                              const SizedBox(height: 12),
                              _panel(
                                Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (midway) ...[
                                      Text(
                                        _stage == FluxerPasswordStage.twoFactor ? s.cardTwoFactor : s.chooseAccountTitle,
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white),
                                      ),
                                      const SizedBox(height: 8),
                                    ],
                                    FluxerPasswordForm(
                                      key: _formKey,
                                      k: k,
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
                            if (!midway) ...[
                              const SizedBox(height: 16),
                              _Toggle(label: s.linkOtherDeviceLink, open: _open == _Open.code, onTap: () => _toggle(_Open.code)),
                              if (_open == _Open.code) ...[const SizedBox(height: 12), _panel(_codeBlock(s))],
                            ],
                          ],
                          if (widget.footer != null) ...[const SizedBox(height: 18), widget.footer!],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (widget.error != null)
                Positioned(left: 16, right: 16, bottom: 16, child: FluxerLoginBanner(message: widget.error!, k: 1)),
              if (widget.onBack != null && !widget.connecting)
                Positioned(
                  top: 4,
                  left: 4,
                  child: IconButton(
                    tooltip: s.back,
                    onPressed: widget.onBack,
                    icon: const Icon(Icons.arrow_back, color: Colors.white),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _panel(Widget child) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.white.withValues(alpha: 0.05), Colors.white.withValues(alpha: 0.025)],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: child,
    );
  }

  Widget _codeBlock(FluxerStrings s) {
    final code = widget.code;
    if (code == null || widget.failed) {
      if (widget.requesting) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 10),
            Text(s.gettingCode, style: const TextStyle(color: Colors.white70)),
          ],
        );
      }
      return Center(
        child: OutlinedButton.icon(
          onPressed: widget.onNewCode,
          icon: const Icon(Icons.refresh, size: 18),
          label: Text(s.newCode),
          style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white38)),
        ),
      );
    }
    final pretty = code.code.length == 6 ? '${code.code.substring(0, 3)} ${code.code.substring(3)}' : code.code;
    final uri = Uri.tryParse(code.approveUrl);
    // Se copia con el código ya puesto: al abrirlo en el otro aparato sale escrito.
    final link = code.approveUrl;
    final shortLink = uri == null ? code.approveUrl : '${uri.host}${uri.path}';
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(s.otherDeviceStep, textAlign: TextAlign.center, style: TextStyle(fontSize: 15, height: 1.4, color: Colors.white.withValues(alpha: 0.85))),
        const SizedBox(height: 6),
        InkWell(
          onTap: () => _copyLink(s, link),
          borderRadius: BorderRadius.circular(6),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    shortLink,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: fluxerLink,
                      decoration: TextDecoration.underline,
                      decorationColor: fluxerLink,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                const Icon(Icons.copy_rounded, size: 16, color: fluxerLink),
              ],
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(s.typeThisCode, textAlign: TextAlign.center, style: TextStyle(fontSize: 15, color: Colors.white.withValues(alpha: 0.85))),
        const SizedBox(height: 10),
        Material(
          color: const Color(0xFFCFE5FF),
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            onTap: widget.onCopyCode,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    pretty,
                    style: const TextStyle(
                      fontSize: 27,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 4,
                      color: Color(0xFF0B1430),
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Icon(Icons.copy_rounded, size: 18, color: Color(0xB30B1430)),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(s.giveCode, textAlign: TextAlign.center, style: TextStyle(fontSize: 14, height: 1.35, color: Colors.white.withValues(alpha: 0.85))),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const SizedBox(width: 11, height: 11, child: CircularProgressIndicator(strokeWidth: 2, color: fluxerLink)),
            const SizedBox(width: 8),
            Flexible(child: Text(s.waiting, style: const TextStyle(fontSize: 13, color: Colors.white60))),
          ],
        ),
      ],
    );
  }
}

/// Enlace subrayado con flecha que abre o cierra su parte.
class _Toggle extends StatelessWidget {
  const _Toggle({required this.label, required this.open, required this.onTap});

  final String label;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: fluxerLink,
                  decoration: TextDecoration.underline,
                  decorationColor: fluxerLink,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Icon(open ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down, size: 20, color: fluxerLink),
          ],
        ),
      ),
    );
  }
}
