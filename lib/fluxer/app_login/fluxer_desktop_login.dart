// FluxerPlayer: Pantalla de entrar en el ordenador: cuenta de Fluxer (web),
// correo y contraseña (con verificación en dos pasos) y código/QR.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../ui/widgets/login_scaffold.dart';
import '../../ui/widgets/sign_in_qr_code.dart';
import '../fluxer_config.dart';
import '../fluxer_strings.dart';
import 'fluxer_login_service.dart';

const _blue = Color(0xFF1677F2);
const _link = Color(0xFF5AA9FF);
const _focusBlue = Color(0xFF3B8DFF);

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
  final VoidCallback? onBack;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final s = FluxerStrings.of(context);
    return LoginBackdrop(
      child: LayoutBuilder(
        builder: (context, box) {
          // Todo crece o encoge con la ventana, sin pasarse.
          final k = (box.maxWidth / 1280).clamp(0.85, 1.25).toDouble();
          final wide = box.maxWidth >= 900;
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
                          if (error != null) ...[
                            SizedBox(height: 18 * k),
                            Text(
                              error!,
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 15 * k, color: const Color(0xFFFF8A80)),
                            ),
                          ],
                          if (footer != null) ...[SizedBox(height: 18 * k), footer!],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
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
          Expanded(child: Center(child: _body(s.cardFluxerAccountHelp, k))),
          SizedBox(height: 18 * k),
          _BigButton(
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
        _PasswordStage.twoFactor => s.cardTwoFactor,
        _PasswordStage.account => s.chooseAccountTitle,
        _ => s.cardPassword,
      },
      passwordCard: (onStage) => _PasswordCard(
        k: k,
        service: service,
        secret: () => code?.secret,
        emailFocus: emailFocus,
        onStage: onStage,
        onApproved: onApproved,
        onExtend: onExtend,
        onExpired: onExpired,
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
        SignInQrCode(data: code.approveUrl, size: 180 * k),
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
                  color: _link,
                  decoration: TextDecoration.underline,
                  decorationColor: _link,
                ),
              ),
            ),
          ),
        ),
        SizedBox(height: 10 * k),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 2, color: _link)),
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

Widget _body(String text, double k) => Text(
  text,
  textAlign: TextAlign.center,
  style: TextStyle(fontSize: 16.5 * k, height: 1.45, color: Colors.white.withValues(alpha: 0.85)),
);

enum _PasswordStage { form, twoFactor, account }

/// Tarjeta: icono en un cuadrado azul, título y contenido centrado.
class _Card extends StatefulWidget {
  const _Card({required this.k, required this.icon, this.title, this.titleBuilder, this.child, this.passwordCard, this.fill = true});

  final double k;

  /// En fila (altura igual para las tres): el contenido ocupa lo que sobra.
  final bool fill;
  final IconData icon;
  final String? title;
  final String Function(_PasswordStage stage)? titleBuilder;
  final Widget? child;
  final Widget Function(ValueChanged<_PasswordStage> onStage)? passwordCard;

  @override
  State<_Card> createState() => _CardState();
}

class _CardState extends State<_Card> {
  _PasswordStage _stage = _PasswordStage.form;

  void _onStage(_PasswordStage stage) {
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
              color: _blue,
              borderRadius: BorderRadius.circular(14),
              boxShadow: [BoxShadow(color: _blue.withValues(alpha: 0.35), blurRadius: 18, offset: const Offset(0, 6))],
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

class _BigButton extends StatelessWidget {
  const _BigButton({required this.k, required this.label, required this.onPressed, this.icon, this.green = false, this.busy = false});

  final double k;
  final String label;
  final IconData? icon;
  final bool green;
  final bool busy;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final color = green ? const Color(0xFF1FB457) : _blue;
    final enabled = onPressed != null && !busy;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        gradient: green
            ? const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF22C55E), Color(0xFF16A34A)])
            : null,
        color: green ? null : color,
        boxShadow: enabled ? [BoxShadow(color: color.withValues(alpha: 0.28), blurRadius: 20, offset: const Offset(0, 6))] : null,
      ),
      child: Opacity(
        opacity: onPressed == null ? 0.55 : 1,
        child: TextButton(
          onPressed: enabled ? onPressed : (busy ? () {} : null),
          style: ButtonStyle(
            minimumSize: WidgetStatePropertyAll(Size.fromHeight(56 * k)),
            padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 16 * k, vertical: 8 * k)),
            foregroundColor: const WidgetStatePropertyAll(Colors.white),
            overlayColor: WidgetStatePropertyAll(Colors.white.withValues(alpha: 0.10)),
            mouseCursor: WidgetStatePropertyAll(enabled ? SystemMouseCursors.click : SystemMouseCursors.basic),
            shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
            side: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.focused) ? const BorderSide(color: Colors.white, width: 2) : BorderSide.none,
            ),
          ),
          child: busy
              ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
              : Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (icon != null) ...[Icon(icon, size: 24 * k), SizedBox(width: 12 * k)],
                    Flexible(
                      child: Text(
                        label,
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 17.5 * k, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _TextLink extends StatelessWidget {
  const _TextLink({required this.k, required this.label, required this.onTap, this.muted = false});

  final double k;
  final String label;
  final VoidCallback? onTap;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      mouseCursor: onTap == null ? SystemMouseCursors.basic : SystemMouseCursors.click,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 14.5 * k, fontWeight: FontWeight.w600, color: muted ? Colors.white70 : _link),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------------

class _PasswordCard extends StatefulWidget {
  const _PasswordCard({
    required this.k,
    required this.service,
    required this.secret,
    required this.emailFocus,
    required this.onStage,
    required this.onApproved,
    required this.onExtend,
    required this.onExpired,
  });

  final double k;
  final FluxerLoginService service;
  final String? Function() secret;
  final FocusNode emailFocus;
  final ValueChanged<_PasswordStage> onStage;
  final VoidCallback onApproved;
  final ValueChanged<DateTime> onExtend;
  final VoidCallback onExpired;

  @override
  State<_PasswordCard> createState() => _PasswordCardState();
}

class _PasswordCardState extends State<_PasswordCard> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _code = TextEditingController();
  final _passwordFocus = FocusNode();
  final _codeFocus = FocusNode();

  _PasswordStage _stage = _PasswordStage.form;
  bool _obscure = true;
  bool _busy = false;
  bool _approved = false;
  String? _error;
  String? _info;

  // Verificación en dos pasos.
  List<String> _methods = const [];
  String _method = 'email';
  String? _maskedEmail;
  bool _emailSent = false;

  List<FluxerLoginAccount> _accounts = const [];

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _code.dispose();
    _passwordFocus.dispose();
    _codeFocus.dispose();
    super.dispose();
  }

  FluxerStrings get _s => FluxerStrings.of(context);

  void _go(_PasswordStage stage) {
    setState(() => _stage = stage);
    widget.onStage(stage);
  }

  Future<void> _run(Future<FluxerPasswordStep> Function(String secret) call) async {
    final secret = widget.secret();
    if (secret == null) {
      setState(() => _error = _s.hubUnreachable);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    try {
      final step = await call(secret);
      if (!mounted) return;
      _handle(step);
    } on FluxerPasswordError catch (e) {
      if (!mounted) return;
      _fail(e);
    } catch (_) {
      if (mounted) setState(() => _error = _s.signInFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _handle(FluxerPasswordStep step) {
    // El Hub ha alargado la petición: que la app no pida otro código mientras.
    widget.onExtend(DateTime.now().add(const Duration(minutes: 14)));
    switch (step.status) {
      case FluxerPasswordStatus.approved:
        _approved = true;
        widget.onApproved();
      case FluxerPasswordStatus.twoFactor:
        _methods = step.methods;
        // Como la web: primero la app de autenticación, si la tiene.
        _method = step.methods.contains('totp') ? 'totp' : 'email';
        _maskedEmail = step.maskedEmail;
        _emailSent = step.emailSent;
        _info = step.notice;
        _code.clear();
        _go(_PasswordStage.twoFactor);
        WidgetsBinding.instance.addPostFrameCallback((_) => _codeFocus.requestFocus());
      case FluxerPasswordStatus.chooseAccount:
        _accounts = step.accounts;
        _go(_PasswordStage.account);
    }
  }

  void _fail(FluxerPasswordError e) {
    final s = _s;
    switch (e.problem) {
      case FluxerPasswordProblem.expired:
        _backToForm(error: s.loginExpired);
        widget.onExpired();
        return;
      case FluxerPasswordProblem.passkeyOnly:
        _backToForm(error: s.passkeyOnly);
        return;
      case FluxerPasswordProblem.wrongCredentials:
        setState(() => _error = s.wrongCredentials);
        _password.clear();
        _passwordFocus.requestFocus();
        return;
      case FluxerPasswordProblem.tooManyAttempts:
        setState(() => _error = s.tooManyAttempts);
        return;
      case FluxerPasswordProblem.network:
        setState(() => _error = s.hubUnreachable);
        return;
      case FluxerPasswordProblem.codeExpired:
      case FluxerPasswordProblem.other:
        setState(() => _error = e.message ?? s.signInFailed);
        if (_stage == _PasswordStage.twoFactor) _code.clear();
    }
  }

  void _backToForm({String? error}) {
    setState(() {
      _error = error;
      _info = null;
      _code.clear();
    });
    _go(_PasswordStage.form);
  }

  void _submitPassword() {
    if (_busy || _approved) return;
    if (_email.text.trim().isEmpty || _password.text.isEmpty) {
      setState(() => _error = _s.fillEmailAndPassword);
      return;
    }
    _run((secret) => widget.service.passwordLogin(secret, _email.text, _password.text));
  }

  void _submitCode() {
    if (_busy || _approved || _code.text.length < 6) return;
    _run((secret) => widget.service.verifyTwoFactor(secret, _code.text, _method));
  }

  Future<void> _resend({bool switching = false}) async {
    final secret = widget.secret();
    if (secret == null || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    try {
      await widget.service.resendTwoFactor(secret);
      if (!mounted) return;
      setState(() {
        _emailSent = true;
        if (switching) _method = 'email';
        _info = switching ? null : _s.codeResent;
      });
      _code.clear();
      _codeFocus.requestFocus();
    } on FluxerPasswordError catch (e) {
      if (mounted) _fail(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _switchMethod() {
    if (_method == 'totp') {
      // Al cambiar al correo se manda el código si aún no se ha mandado.
      if (_emailSent) {
        setState(() {
          _method = 'email';
          _error = null;
          _code.clear();
        });
        _codeFocus.requestFocus();
      } else {
        _resend(switching: true);
      }
    } else {
      setState(() {
        _method = 'totp';
        _error = null;
        _info = null;
        _code.clear();
      });
      _codeFocus.requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final k = widget.k;
    final content = switch (_stage) {
      _PasswordStage.form => _form(k),
      _PasswordStage.twoFactor => _twoFactor(k),
      _PasswordStage.account => _chooseAccount(k),
    };
    return Center(child: content);
  }

  Widget _messages(double k) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_error != null) ...[
          SizedBox(height: 12 * k),
          Text(
            _error!,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14.5 * k, color: const Color(0xFFFF8A80)),
          ),
        ],
        if (_info != null) ...[
          SizedBox(height: 12 * k),
          Text(
            _info!,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14.5 * k, color: Colors.white70),
          ),
        ],
      ],
    );
  }

  Widget _form(double k) {
    final s = _s;
    return AutofillGroup(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _body(s.cardPasswordHelp, k),
          SizedBox(height: 18 * k),
          _Field(
            k: k,
            controller: _email,
            focusNode: widget.emailFocus,
            hint: s.emailField,
            icon: Icons.mail,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email, AutofillHints.username],
            textInputAction: TextInputAction.next,
            onSubmitted: (_) => _passwordFocus.requestFocus(),
          ),
          SizedBox(height: 12 * k),
          _Field(
            k: k,
            controller: _password,
            focusNode: _passwordFocus,
            hint: s.passwordField,
            icon: Icons.lock,
            obscure: _obscure,
            autofillHints: const [AutofillHints.password],
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submitPassword(),
            trailing: IconButton(
              tooltip: _obscure ? s.showPassword : s.hidePassword,
              onPressed: () => setState(() => _obscure = !_obscure),
              icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off, color: Colors.white60, size: 22 * k),
            ),
          ),
          SizedBox(height: 14 * k),
          _BigButton(k: k, label: s.signIn, busy: _busy || _approved, onPressed: _submitPassword),
          _messages(k),
          SizedBox(height: 10 * k),
          _TextLink(
            k: k,
            label: s.forgotPassword,
            onTap: () => launchUrl(Uri.parse('$fluxerHubUrl/login'), mode: LaunchMode.externalApplication),
          ),
        ],
      ),
    );
  }

  Widget _twoFactor(double k) {
    final s = _s;
    final hasTotp = _methods.contains('totp');
    final hasEmail = _methods.contains('email');
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _body(_method == 'totp' ? s.twoFactorTotpHelp : s.twoFactorEmailHelp(_maskedEmail), k),
        SizedBox(height: 18 * k),
        _CodeBoxes(k: k, controller: _code, focusNode: _codeFocus, onComplete: _submitCode),
        SizedBox(height: 18 * k),
        _BigButton(k: k, label: s.verify, busy: _busy || _approved, onPressed: _submitCode),
        _messages(k),
        SizedBox(height: 10 * k),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _TextLink(k: k, label: '← ${s.back}', muted: true, onTap: _busy ? null : () => _backToForm()),
            if (_method == 'email') _TextLink(k: k, label: s.resendCode, onTap: _busy ? null : _resend),
          ],
        ),
        if (hasTotp && hasEmail) ...[
          SizedBox(height: 4 * k),
          _TextLink(k: k, label: _method == 'totp' ? s.useEmailCode : s.useAuthenticatorApp, onTap: _busy ? null : _switchMethod),
        ],
      ],
    );
  }

  Widget _accountButton(FluxerLoginAccount a, double k) {
    final enabled = a.canLogin && !_busy && !_approved;
    return OutlinedButton(
      onPressed: enabled ? () => _run((secret) => widget.service.chooseAccount(secret, a.id)) : null,
      style: OutlinedButton.styleFrom(
        foregroundColor: Colors.white,
        minimumSize: Size.fromHeight(54 * k),
        side: BorderSide(color: Colors.white.withValues(alpha: 0.25)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        enabledMouseCursor: SystemMouseCursors.click,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            a.username,
            style: TextStyle(fontSize: 16.5 * k, fontWeight: FontWeight.bold),
          ),
          if (a.serverName.isNotEmpty)
            Text(
              a.serverName,
              style: TextStyle(fontSize: 13.5 * k, color: Colors.white70),
            ),
        ],
      ),
    );
  }

  Widget _chooseAccount(double k) {
    final s = _s;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _body(s.chooseAccountHelp, k),
        SizedBox(height: 16 * k),
        for (final a in _accounts) ...[
          if (a.canLogin) _accountButton(a, k) else Tooltip(message: s.accountNoPassword, child: _accountButton(a, k)),
          SizedBox(height: 10 * k),
        ],
        if (_busy || _approved) const Padding(padding: EdgeInsets.only(top: 4), child: CircularProgressIndicator()),
        _messages(k),
        SizedBox(height: 6 * k),
        _TextLink(k: k, label: '← ${s.back}', muted: true, onTap: _busy ? null : () => _backToForm()),
      ],
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.k,
    required this.controller,
    required this.focusNode,
    required this.hint,
    required this.icon,
    this.obscure = false,
    this.keyboardType,
    this.autofillHints,
    this.textInputAction,
    this.onSubmitted,
    this.trailing,
  });

  final double k;
  final TextEditingController controller;
  final FocusNode focusNode;
  final String hint;
  final IconData icon;
  final bool obscure;
  final TextInputType? keyboardType;
  final Iterable<String>? autofillHints;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder border(Color color, double width) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: color, width: width),
    );
    return TextField(
      controller: controller,
      focusNode: focusNode,
      obscureText: obscure,
      keyboardType: keyboardType,
      autofillHints: autofillHints,
      textInputAction: textInputAction,
      onSubmitted: onSubmitted,
      autocorrect: false,
      enableSuggestions: !obscure,
      style: TextStyle(fontSize: 16.5 * k, color: Colors.white),
      cursorColor: _focusBlue,
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.6)),
        prefixIcon: Icon(icon, color: Colors.white60, size: 22 * k),
        suffixIcon: trailing,
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.03),
        contentPadding: EdgeInsets.symmetric(horizontal: 16 * k, vertical: 16 * k),
        enabledBorder: border(Colors.white.withValues(alpha: 0.22), 1),
        focusedBorder: border(_focusBlue, 2),
        border: border(Colors.white.withValues(alpha: 0.22), 1),
      ),
    );
  }
}

/// Seis casillas para el código; por debajo hay un campo invisible que es el
/// que recibe el teclado (también pegar).
class _CodeBoxes extends StatelessWidget {
  const _CodeBoxes({required this.k, required this.controller, required this.focusNode, required this.onComplete});

  final double k;
  final TextEditingController controller;
  final FocusNode focusNode;
  final VoidCallback onComplete;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.text,
      child: Stack(
        children: [
          ListenableBuilder(
            listenable: Listenable.merge([controller, focusNode]),
            builder: (context, _) {
              final text = controller.text;
              return Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < 6; i++) ...[
                    if (i > 0) SizedBox(width: 8 * k),
                    Container(
                      width: 44 * k,
                      height: 54 * k,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.03),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: focusNode.hasFocus && i == text.length.clamp(0, 5) ? _focusBlue : Colors.white.withValues(alpha: 0.22),
                          width: focusNode.hasFocus && i == text.length.clamp(0, 5) ? 2 : 1,
                        ),
                      ),
                      child: Text(
                        i < text.length ? text[i] : '',
                        style: TextStyle(fontSize: 24 * k, fontWeight: FontWeight.bold, color: Colors.white),
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
          Positioned.fill(
            child: Opacity(
              opacity: 0,
              child: TextField(
                controller: controller,
                focusNode: focusNode,
                autofocus: true,
                keyboardType: TextInputType.number,
                autofillHints: const [AutofillHints.oneTimeCode],
                inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
                showCursor: false,
                enableInteractiveSelection: false,
                decoration: const InputDecoration(border: InputBorder.none, counterText: ''),
                onChanged: (value) {
                  if (value.length == 6) onComplete();
                },
                onSubmitted: (_) => onComplete(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
