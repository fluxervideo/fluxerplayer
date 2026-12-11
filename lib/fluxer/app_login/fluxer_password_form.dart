// FluxerPlayer: Lo común de las pantallas de entrar (ordenador, móvil y tele):
// correo y contraseña con verificación en dos pasos, botones y enlaces.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../fluxer_config.dart';
import '../fluxer_strings.dart';
import 'fluxer_login_service.dart';

const fluxerBlue = Color(0xFF1677F2);
const fluxerLink = Color(0xFF5AA9FF);
const fluxerFocusBlue = Color(0xFF3B8DFF);

Widget fluxerLoginBody(String text, double k) => Text(
  text,
  textAlign: TextAlign.center,
  style: TextStyle(fontSize: 16.5 * k, height: 1.45, color: Colors.white.withValues(alpha: 0.85)),
);


enum FluxerPasswordStage { form, twoFactor, account }

class FluxerBigButton extends StatelessWidget {
  const FluxerBigButton({
    super.key,
    required this.k,
    required this.label,
    required this.onPressed,
    this.icon,
    this.green = false,
    this.busy = false,
    this.radius = 12,
    this.focusNode,
    this.autofocus = false,
  });

  final double k;
  final String label;
  final IconData? icon;
  final bool green;
  final bool busy;
  final VoidCallback? onPressed;

  /// 999: redondo del todo (móvil).
  final double radius;
  final FocusNode? focusNode;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final color = green ? const Color(0xFF1FB457) : fluxerBlue;
    final enabled = onPressed != null && !busy;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: green
            ? const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF22C55E), Color(0xFF16A34A)])
            : null,
        color: green ? null : color,
        boxShadow: enabled ? [BoxShadow(color: color.withValues(alpha: 0.28), blurRadius: 20, offset: const Offset(0, 6))] : null,
      ),
      child: Opacity(
        opacity: onPressed == null ? 0.55 : 1,
        child: TextButton(
          focusNode: focusNode,
          autofocus: autofocus,
          onPressed: enabled ? onPressed : (busy ? () {} : null),
          style: ButtonStyle(
            minimumSize: WidgetStatePropertyAll(Size.fromHeight(56 * k)),
            padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 16 * k, vertical: 8 * k)),
            foregroundColor: const WidgetStatePropertyAll(Colors.white),
            overlayColor: WidgetStatePropertyAll(Colors.white.withValues(alpha: 0.10)),
            mouseCursor: WidgetStatePropertyAll(enabled ? SystemMouseCursors.click : SystemMouseCursors.basic),
            shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius))),
            side: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.focused) ? const BorderSide(color: Colors.white, width: 3) : BorderSide.none,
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

class FluxerTextLink extends StatelessWidget {
  const FluxerTextLink({super.key, required this.k, required this.label, required this.onTap, this.muted = false, this.tv = false});

  final double k;
  final String label;
  final VoidCallback? onTap;
  final bool muted;

  /// En la tele, un botón que se elige con el mando (borde blanco con el foco).
  final bool tv;

  @override
  Widget build(BuildContext context) {
    if (tv) return FluxerTvButton(k: k, label: label, onPressed: onTap);
    return InkWell(
      onTap: onTap,
      mouseCursor: onTap == null ? SystemMouseCursors.basic : SystemMouseCursors.click,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 14.5 * k, fontWeight: FontWeight.w600, color: muted ? Colors.white70 : fluxerLink),
        ),
      ),
    );
  }
}

/// Aviso de la pantalla de entrar: flota abajo, encima del fondo, sin ocupar
/// sitio (las tarjetas no se mueven al salir o quitarse).
class FluxerLoginBanner extends StatelessWidget {
  const FluxerLoginBanner({super.key, required this.message, required this.k, this.maxWidth = 640});

  final String message;
  final double k;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Material(
          color: const Color(0xFF3A1D24),
          elevation: 6,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: 18 * k, vertical: 12 * k),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFFF8A80).withValues(alpha: 0.45)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.wifi_off_rounded, color: const Color(0xFFFF8A80), size: 22 * k),
                SizedBox(width: 12 * k),
                Flexible(
                  child: Text(message, style: TextStyle(fontSize: 15 * k, height: 1.35, color: Colors.white)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Botón de la tele: contorno suave; con el foco, borde blanco y algo más grande.
class FluxerTvButton extends StatelessWidget {
  const FluxerTvButton({super.key, required this.k, required this.label, required this.onPressed, this.icon, this.focusNode, this.autofocus = false});

  final double k;
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final FocusNode? focusNode;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final style = ButtonStyle(
      foregroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.focused) ? Colors.white : Colors.white.withValues(alpha: 0.85),
      ),
      backgroundColor: WidgetStateProperty.resolveWith(
        (states) => Colors.white.withValues(alpha: states.contains(WidgetState.focused) ? 0.12 : 0.04),
      ),
      side: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.focused)
            ? const BorderSide(color: Colors.white, width: 3)
            : BorderSide(color: Colors.white.withValues(alpha: 0.22), width: 1.5),
      ),
      shape: const WidgetStatePropertyAll(StadiumBorder()),
      padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 26 * k, vertical: 14 * k)),
      textStyle: WidgetStatePropertyAll(TextStyle(fontSize: 20 * k, fontWeight: FontWeight.w600)),
    );
    return icon == null
        ? OutlinedButton(focusNode: focusNode, autofocus: autofocus, onPressed: onPressed, style: style, child: Text(label))
        : OutlinedButton.icon(
            focusNode: focusNode,
            autofocus: autofocus,
            onPressed: onPressed,
            style: style,
            icon: Icon(icon, size: 24 * k),
            label: Text(label),
          );
  }
}

// ------------------------------------------------------------------------

class FluxerPasswordForm extends StatefulWidget {
  const FluxerPasswordForm({
    super.key,
    required this.k,
    required this.service,
    required this.secret,
    required this.emailFocus,
    required this.onStage,
    required this.onApproved,
    required this.onExtend,
    required this.onExpired,
    this.tv = false,
    this.showHelp = true,
    this.onHubUnreachable,
  });

  /// Sin conexión con Fluxer (o aún sin código): el aviso lo da la pantalla,
  /// una sola vez y sin mover nada; aquí no se repite.
  final VoidCallback? onHubUnreachable;

  final double k;

  /// En la tele: foco con borde blanco, botones en vez de enlaces y sin
  /// «¿Has olvidado la contraseña?» (no hay navegador).
  final bool tv;

  /// El texto de arriba («Accede con el correo…»).
  final bool showHelp;
  final FluxerLoginService service;
  final String? Function() secret;
  final FocusNode emailFocus;
  final ValueChanged<FluxerPasswordStage> onStage;
  final VoidCallback onApproved;
  final ValueChanged<DateTime> onExtend;
  final VoidCallback onExpired;

  @override
  State<FluxerPasswordForm> createState() => _FluxerPasswordFormState();
}

class _FluxerPasswordFormState extends State<FluxerPasswordForm> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _code = TextEditingController();
  final _passwordFocus = FocusNode();
  final _codeFocus = FocusNode();

  FluxerPasswordStage _stage = FluxerPasswordStage.form;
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

  void _go(FluxerPasswordStage stage) {
    setState(() => _stage = stage);
    widget.onStage(stage);
  }

  Future<void> _run(Future<FluxerPasswordStep> Function(String secret) call) async {
    final secret = widget.secret();
    if (secret == null) {
      setState(() => _error = null);
      widget.onHubUnreachable?.call();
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
        _go(FluxerPasswordStage.twoFactor);
        WidgetsBinding.instance.addPostFrameCallback((_) => _codeFocus.requestFocus());
      case FluxerPasswordStatus.chooseAccount:
        _accounts = step.accounts;
        _go(FluxerPasswordStage.account);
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
        setState(() => _error = null);
        widget.onHubUnreachable?.call();
        return;
      case FluxerPasswordProblem.codeExpired:
      case FluxerPasswordProblem.other:
        setState(() => _error = e.message ?? s.signInFailed);
        if (_stage == FluxerPasswordStage.twoFactor) _code.clear();
    }
  }

  void _backToForm({String? error}) {
    setState(() {
      _error = error;
      _info = null;
      _code.clear();
    });
    _go(FluxerPasswordStage.form);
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
      FluxerPasswordStage.form => _form(k),
      FluxerPasswordStage.twoFactor => _twoFactor(k),
      FluxerPasswordStage.account => _chooseAccount(k),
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
          if (widget.showHelp) ...[fluxerLoginBody(s.cardPasswordHelp, k), SizedBox(height: 18 * k)],
          FluxerLoginField(
            k: k,
            tv: widget.tv,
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
          FluxerLoginField(
            k: k,
            tv: widget.tv,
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
          FluxerBigButton(k: k, label: s.signIn, busy: _busy || _approved, onPressed: _submitPassword),
          _messages(k),
          if (!widget.tv) ...[
            SizedBox(height: 10 * k),
            FluxerTextLink(
              k: k,
              label: s.forgotPassword,
              onTap: () => launchUrl(Uri.parse('$fluxerHubUrl/login'), mode: LaunchMode.externalApplication),
            ),
          ],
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
        fluxerLoginBody(_method == 'totp' ? s.twoFactorTotpHelp : s.twoFactorEmailHelp(_maskedEmail), k),
        SizedBox(height: 18 * k),
        _CodeBoxes(k: k, tv: widget.tv, controller: _code, focusNode: _codeFocus, onComplete: _submitCode),
        SizedBox(height: 18 * k),
        FluxerBigButton(k: k, label: s.verify, busy: _busy || _approved, onPressed: _submitCode),
        _messages(k),
        SizedBox(height: 10 * k),
        if (widget.tv)
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 14 * k,
            runSpacing: 12 * k,
            children: [
              FluxerTvButton(k: k, label: s.back, onPressed: _busy ? null : () => _backToForm()),
              if (_method == 'email') FluxerTvButton(k: k, label: s.resendCode, onPressed: _busy ? null : _resend),
              if (hasTotp && hasEmail)
                FluxerTvButton(
                  k: k,
                  label: _method == 'totp' ? s.useEmailCode : s.useAuthenticatorApp,
                  onPressed: _busy ? null : _switchMethod,
                ),
            ],
          )
        else ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              FluxerTextLink(k: k, label: '← ${s.back}', muted: true, onTap: _busy ? null : () => _backToForm()),
              if (_method == 'email') FluxerTextLink(k: k, label: s.resendCode, onTap: _busy ? null : _resend),
            ],
          ),
          if (hasTotp && hasEmail) ...[
            SizedBox(height: 4 * k),
            FluxerTextLink(k: k, label: _method == 'totp' ? s.useEmailCode : s.useAuthenticatorApp, onTap: _busy ? null : _switchMethod),
          ],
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
      ).copyWith(
        side: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.focused)
              ? const BorderSide(color: Colors.white, width: 3)
              : BorderSide(color: Colors.white.withValues(alpha: 0.25)),
        ),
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
        fluxerLoginBody(s.chooseAccountHelp, k),
        SizedBox(height: 16 * k),
        for (final a in _accounts) ...[
          if (a.canLogin) _accountButton(a, k) else Tooltip(message: s.accountNoPassword, child: _accountButton(a, k)),
          SizedBox(height: 10 * k),
        ],
        if (_busy || _approved) const Padding(padding: EdgeInsets.only(top: 4), child: CircularProgressIndicator()),
        _messages(k),
        SizedBox(height: 6 * k),
        FluxerTextLink(k: k, tv: widget.tv, label: widget.tv ? s.back : '← ${s.back}', muted: true, onTap: _busy ? null : () => _backToForm()),
      ],
    );
  }
}

/// Un campo del formulario. En la tele ([tv]) se marca con el mando sin abrir
/// el teclado: con OK (o al tocarlo) se escribe, y al aceptar o con «atrás»
/// se cierra el teclado y el campo sigue marcado.
class FluxerLoginField extends StatefulWidget {
  const FluxerLoginField({
    super.key,
    required this.k,
    this.tv = false,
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
  final bool tv;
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
  State<FluxerLoginField> createState() => _FluxerLoginFieldState();
}

class _FluxerLoginFieldState extends State<FluxerLoginField> with WidgetsBindingObserver {
  bool _editing = false;
  bool _keyboardSeen = false;

  @override
  void initState() {
    super.initState();
    widget.focusNode.addListener(_focusChanged);
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didUpdateWidget(FluxerLoginField old) {
    super.didUpdateWidget(old);
    if (old.focusNode != widget.focusNode) {
      old.focusNode.removeListener(_focusChanged);
      widget.focusNode.addListener(_focusChanged);
    }
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(_focusChanged);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _focusChanged() {
    if (!widget.focusNode.hasFocus && _editing) setState(() => _editing = false);
  }

  void _startEditing() {
    setState(() {
      _editing = true;
      _keyboardSeen = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.focusNode.hasFocus) SystemChannels.textInput.invokeMethod<void>('TextInput.show');
    });
  }

  void _stopEditing() {
    if (!_editing) return;
    setState(() => _editing = false);
    SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
  }

  // El teclado se ha cerrado con «atrás» (Android se queda esa tecla).
  @override
  void didChangeMetrics() {
    if (!_editing || !mounted) return;
    if (View.of(context).viewInsets.bottom > 0) {
      _keyboardSeen = true;
    } else if (_keyboardSeen) {
      _stopEditing();
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (!widget.tv || event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (!_editing &&
        (key == LogicalKeyboardKey.select ||
            key == LogicalKeyboardKey.enter ||
            key == LogicalKeyboardKey.numpadEnter ||
            key == LogicalKeyboardKey.gameButtonA)) {
      _startEditing();
      return KeyEventResult.handled;
    }
    if (_editing &&
        (key == LogicalKeyboardKey.goBack || key == LogicalKeyboardKey.escape || key == LogicalKeyboardKey.browserBack)) {
      _stopEditing();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _submitted(String value) {
    if (widget.tv) _stopEditing();
    widget.onSubmitted?.call(value);
  }

  @override
  Widget build(BuildContext context) {
    final k = widget.k;
    final tv = widget.tv;
    OutlineInputBorder border(Color color, double width) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: color, width: width),
    );
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _onKey,
      child: TextField(
        controller: widget.controller,
        focusNode: widget.focusNode,
        readOnly: tv && !_editing,
        showCursor: !tv || _editing,
        onTap: tv && !_editing ? _startEditing : null,
        obscureText: widget.obscure,
        keyboardType: widget.keyboardType,
        autofillHints: widget.autofillHints,
        textInputAction: widget.textInputAction,
        onSubmitted: _submitted,
        autocorrect: false,
        enableSuggestions: !widget.obscure,
        style: TextStyle(fontSize: 16.5 * k, color: Colors.white),
        cursorColor: fluxerFocusBlue,
        decoration: InputDecoration(
          hintText: widget.hint,
          hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.6)),
          prefixIcon: Icon(widget.icon, color: Colors.white60, size: 22 * k),
          suffixIcon: widget.trailing,
          filled: true,
          fillColor: Colors.white.withValues(alpha: 0.03),
          contentPadding: EdgeInsets.symmetric(horizontal: 16 * k, vertical: 16 * k),
          enabledBorder: border(Colors.white.withValues(alpha: 0.22), 1),
          focusedBorder: tv ? border(_editing ? fluxerFocusBlue : Colors.white, 3) : border(fluxerFocusBlue, 2),
          border: border(Colors.white.withValues(alpha: 0.22), 1),
        ),
      ),
    );
  }
}

/// Seis casillas para el código; por debajo hay un campo invisible que es el
/// que recibe el teclado (también pegar).
class _CodeBoxes extends StatelessWidget {
  const _CodeBoxes({required this.k, required this.controller, required this.focusNode, required this.onComplete, this.tv = false});

  final double k;
  final bool tv;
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
                          color: focusNode.hasFocus && i == text.length.clamp(0, 5)
                              ? (tv ? Colors.white : fluxerFocusBlue)
                              : Colors.white.withValues(alpha: 0.22),
                          width: focusNode.hasFocus && i == text.length.clamp(0, 5) ? (tv ? 3 : 2) : 1,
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
