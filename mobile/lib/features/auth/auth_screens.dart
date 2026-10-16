import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/api.dart';
import '../../core/i18n.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'otp_widgets.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _id = TextEditingController();
  final _password = TextEditingController();

  @override
  void dispose() {
    _id.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (_id.text.trim().isEmpty || _password.text.isEmpty) {
      toast(context, context.tr('auth.fillBoth'), error: true);
      return;
    }
    FocusScope.of(context).unfocus();
    final session = context.read<Session>();
    final res = await Api.instance.post('/auth/login', {'identifier': _id.text.trim(), 'password': _password.text});
    TextInput.finishAutofillContext();
    await session.loginWith(res as Map);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(actions: const [LanguageToggle(), Gap(8)]),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: AutofillGroup(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Align(alignment: Alignment.centerLeft, child: BrandMark(size: 56)),
                    const Gap(24),
                    Text(context.tr('auth.welcome'), style: context.text.headlineMedium),
                    const Gap(6),
                    Text(
                      context.tr('auth.tagline'),
                      style: context.text.bodyLarge?.copyWith(color: context.palette.muted),
                    ),
                    const Gap(32),
                    TextField(
                      controller: _id,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.username],
                      decoration: InputDecoration(
                        labelText: context.tr('auth.identifier'),
                        prefixIcon: const Icon(Icons.person_outline_rounded),
                      ),
                    ),
                    const Gap(12),
                    PasswordField(
                      controller: _password,
                      label: context.tr('auth.password'),
                      autofillHints: const [AutofillHints.password],
                      onSubmitted: (_) => guard(context, _login),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: () => push(context, const ForgotScreen()),
                        child: Text(context.tr('auth.forgot')),
                      ),
                    ),
                    const Gap(4),
                    AsyncButton(label: context.tr('auth.login'), onPressed: _login),
                    const Gap(8),
                    TextButton.icon(
                      onPressed: () => push(context, const OtpLoginScreen()),
                      icon: const Icon(Icons.password_rounded, size: 18),
                      label: Text(context.tr('otp.loginWithCode')),
                    ),
                    const Gap(8),
                    OutlinedButton(
                      onPressed: () => push(context, const RegisterScreen()),
                      child: Text(context.tr('auth.createAccount')),
                    ),
                    const Gap(28),
                    Text(
                      context.tr('auth.demoHint'),
                      textAlign: TextAlign.center,
                      style: context.text.bodySmall?.copyWith(color: context.palette.muted),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

enum _Availability { idle, checking, available, taken }

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _username = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  Timer? _debounce;
  _Availability _availability = _Availability.idle;
  bool _invalidFormat = false;

  static final _usernamePattern = RegExp(r'^[a-zA-Z0-9_]{3,20}$');
  static final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  static final _phonePattern = RegExp(r'^(\+?88)?01[3-9]\d{8}$');

  @override
  void dispose() {
    _debounce?.cancel();
    for (final c in [_name, _username, _email, _phone, _password]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Real-time username availability check against the server (debounced).
  void _onUsernameChanged(String raw) {
    _debounce?.cancel();
    final value = raw.trim().toLowerCase();
    if (value.length < 3) {
      setState(() => _availability = _Availability.idle);
      return;
    }
    setState(() => _availability = _Availability.checking);
    _debounce = Timer(const Duration(milliseconds: 400), () async {
      try {
        final r = await Api.instance.get('/auth/username-available', query: {'username': value});
        if (!mounted || _username.text.trim().toLowerCase() != value) return;
        setState(() {
          _availability = r['available'] == true ? _Availability.available : _Availability.taken;
          _invalidFormat = r['reason'] != null;
        });
      } catch (_) {
        if (mounted) setState(() => _availability = _Availability.idle);
      }
    });
  }

  Future<void> _register() async {
    if (!_form.currentState!.validate()) return;
    if (_availability != _Availability.available) {
      toast(context, context.tr('auth.usernameTaken'), error: true);
      return;
    }
    final session = context.read<Session>();
    final navigator = Navigator.of(context);
    final res = Map<String, dynamic>.from(
      await Api.instance.post('/auth/register', {
        'name': _name.text.trim(),
        'username': _username.text.trim(),
        'email': _email.text.trim(),
        'phone': _phone.text.trim(),
        'password': _password.text,
      }),
    );
    await session.loginWith(res);
    navigator.popUntil((r) => r.isFirst);
    navigator.push(MaterialPageRoute(builder: (_) => VerifyScreen(otp: Map.from(res['otp'] as Map? ?? const {}))));
  }

  Widget? _usernameSuffix(BuildContext context) => switch (_availability) {
    _Availability.checking => const Padding(
      padding: EdgeInsets.all(14),
      child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
    ),
    _Availability.available => Icon(Icons.check_circle_rounded, color: context.palette.success),
    _Availability.taken => Icon(Icons.cancel_rounded, color: context.palette.danger),
    _Availability.idle => null,
  };

  @override
  Widget build(BuildContext context) {
    String? required(String? v) => (v ?? '').trim().isEmpty ? context.tr('validation.required') : null;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('auth.createAccount'))),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          children: [
            Text(
              context.tr('auth.registerIntro'),
              style: context.text.bodyLarge?.copyWith(color: context.palette.muted),
            ),
            const Gap(24),
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(labelText: context.tr('field.fullName')),
              validator: required,
            ),
            const Gap(12),
            TextFormField(
              controller: _username,
              onChanged: _onUsernameChanged,
              textInputAction: TextInputAction.next,
              autocorrect: false,
              decoration: InputDecoration(
                labelText: context.tr('field.username'),
                prefixText: '@',
                suffixIcon: _usernameSuffix(context),
                helperText: _availability == _Availability.available ? context.tr('auth.usernameAvailable') : null,
                helperStyle: TextStyle(color: context.palette.success),
                errorText: _availability == _Availability.taken
                    ? context.tr(_invalidFormat ? 'auth.usernameRules' : 'auth.usernameTaken')
                    : null,
              ),
              validator: (v) => _usernamePattern.hasMatch((v ?? '').trim()) ? null : context.tr('auth.usernameRules'),
            ),
            const Gap(12),
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autocorrect: false,
              decoration: InputDecoration(labelText: context.tr('field.email')),
              validator: (v) => _emailPattern.hasMatch((v ?? '').trim()) ? null : context.tr('validation.email'),
            ),
            const Gap(12),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(labelText: context.tr('field.phone'), hintText: '01XXXXXXXXX'),
              validator: (v) => _phonePattern.hasMatch((v ?? '').trim()) ? null : context.tr('validation.phone'),
            ),
            const Gap(12),
            PasswordField(
              controller: _password,
              label: context.tr('auth.password'),
              validator: (v) => (v ?? '').length < 6 ? context.tr('validation.password') : null,
            ),
            const Gap(28),
            AsyncButton(label: context.tr('auth.register'), onPressed: _register),
            const Gap(16),
            Text(
              context.tr('app.disclaimer'),
              textAlign: TextAlign.center,
              style: context.text.bodySmall?.copyWith(color: context.palette.muted),
            ),
          ],
        ),
      ),
    );
  }
}

/// Gmail-style two-step verification: email code first, then phone code.
/// [otp] is the server's `otp` object: {email: {sent_to, dev_code, retry_after}, phone: {...}}.
class VerifyScreen extends StatefulWidget {
  final Map otp;
  const VerifyScreen({super.key, this.otp = const {}});

  @override
  State<VerifyScreen> createState() => _VerifyScreenState();
}

class _VerifyScreenState extends State<VerifyScreen> {
  final _code = TextEditingController();
  late final Map<String, Map> _sent = {
    for (final e in widget.otp.entries)
      if (e.value is Map) '${e.key}': Map.from(e.value as Map),
  };
  bool _busy = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  String _channel(Session s) => s.user?['email_verified'] == true ? 'phone' : 'email';

  Future<void> _verify() async {
    if (_busy) return;
    final session = context.read<Session>();
    final code = _code.text.trim();
    if (code.length != 6) {
      toast(context, context.tr('verify.enterCode'), error: true);
      return;
    }
    _busy = true;
    try {
      await Api.instance.post('/auth/verify', {'channel': _channel(session), 'code': code});
      await session.refreshUser();
      if (!mounted) return;
      _code.clear();
      if (session.verified) {
        toast(context, context.tr('verify.done'));
        Navigator.pop(context);
      } else {
        toast(context, context.tr('verify.emailDone'));
      }
    } catch (e) {
      if (mounted) toast(context, otpErrorText(context, e), error: true);
    } finally {
      _busy = false;
    }
  }

  Future<int?> _resend() async {
    final channel = _channel(context.read<Session>());
    final r = Map.from(await Api.instance.post('/auth/resend-otp', {'channel': channel}) as Map);
    if (!mounted) return null;
    setState(() => _sent[channel] = r);
    toast(context, context.tr('verify.sent'));
    return (r['retry_after'] as num?)?.toInt();
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final user = session.user ?? const {};
    final channel = _channel(session);
    final isEmail = channel == 'email';
    final sent = _sent[channel];
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('verify.title'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
        children: [
          _Steps(emailDone: user['email_verified'] == true, phoneDone: user['phone_verified'] == true),
          const Gap(32),
          Text(context.tr(isEmail ? 'verify.emailTitle' : 'verify.phoneTitle'), style: context.text.headlineSmall),
          const Gap(6),
          OtpSentInfo(
            sentTo: (sent?['sent_to'] as String?) ?? (isEmail ? user['email'] : user['phone']) as String?,
            devCode: sent?['dev_code'] as String?,
          ),
          const Gap(20),
          OtpCodeField(key: ValueKey(channel), controller: _code, onCompleted: (_) => _verify()),
          const Gap(20),
          AsyncButton(label: context.tr('verify.verify'), onPressed: _verify),
          const Gap(8),
          ResendButton(
            key: ValueKey('resend-$channel'),
            initialCooldown: (sent?['retry_after'] as num?)?.toInt() ?? 0,
            onResend: _resend,
          ),
          TextButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('verify.later'))),
          const Gap(8),
          Text(
            context.tr('otp.securityNote'),
            textAlign: TextAlign.center,
            style: context.text.bodySmall?.copyWith(color: context.palette.muted),
          ),
        ],
      ),
    );
  }
}

class _Steps extends StatelessWidget {
  final bool emailDone, phoneDone;
  const _Steps({required this.emailDone, required this.phoneDone});

  @override
  Widget build(BuildContext context) {
    Widget step(int n, String label, bool done, bool active) {
      final p = context.palette;
      final color = done ? p.success : (active ? context.colors.primary : p.muted);
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(
            radius: 14,
            backgroundColor: color.withValues(alpha: .14),
            child: done
                ? Icon(Icons.check_rounded, size: 16, color: color)
                : Text(
                    context.digits(n),
                    style: TextStyle(color: color, fontWeight: FontWeight.w700),
                  ),
          ),
          const Gap(8),
          Text(
            label,
            style: context.text.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
              color: active || done ? null : p.muted,
            ),
          ),
        ],
      );
    }

    return Row(
      children: [
        step(1, context.tr('field.email'), emailDone, !emailDone),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Divider(color: context.palette.border),
          ),
        ),
        step(2, context.tr('field.phone'), phoneDone, emailDone && !phoneDone),
      ],
    );
  }
}

/// Password reset with a one-time code sent by email, or by SMS when a phone number is entered.
class ForgotScreen extends StatefulWidget {
  const ForgotScreen({super.key});

  @override
  State<ForgotScreen> createState() => _ForgotScreenState();
}

class _ForgotScreenState extends State<ForgotScreen> {
  final _id = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();
  Map? _sent;

  @override
  void dispose() {
    _id.dispose();
    _code.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<int?> _send() async {
    if (_id.text.trim().isEmpty) {
      toast(context, context.tr('validation.required'), error: true);
      return null;
    }
    final r = Map.from(await Api.instance.post('/auth/forgot-password', {'identifier': _id.text.trim()}) as Map);
    if (mounted) setState(() => _sent = r);
    return (r['retry_after'] as num?)?.toInt();
  }

  Future<void> _reset() async {
    if (_code.text.trim().length != 6) {
      toast(context, context.tr('verify.enterCode'), error: true);
      return;
    }
    if (_password.text.length < 6) {
      toast(context, context.tr('validation.password'), error: true);
      return;
    }
    try {
      await Api.instance.post('/auth/reset-password', {
        'identifier': _id.text.trim(),
        'code': _code.text.trim(),
        'newPassword': _password.text,
      });
    } catch (e) {
      if (mounted) toast(context, otpErrorText(context, e), error: true);
      return;
    }
    if (!mounted) return;
    toast(context, context.tr('forgot.done'));
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final sent = _sent;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('forgot.title'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        children: [
          Text(
            context.tr(sent == null ? 'forgot.intro' : 'forgot.enterCode'),
            style: context.text.bodyLarge?.copyWith(color: context.palette.muted),
          ),
          const Gap(20),
          TextField(
            controller: _id,
            enabled: sent == null,
            decoration: InputDecoration(
              labelText: context.tr('forgot.identifier'),
              prefixIcon: const Icon(Icons.person_outline_rounded),
            ),
          ),
          if (sent != null) ...[
            const Gap(12),
            OtpSentInfo(sentTo: sent['sent_to'] as String?, devCode: sent['dev_code'] as String?),
            const Gap(12),
            OtpCodeField(controller: _code),
            const Gap(12),
            PasswordField(controller: _password, label: context.tr('forgot.newPassword')),
            const Gap(24),
            AsyncButton(label: context.tr('forgot.update'), onPressed: _reset),
            ResendButton(initialCooldown: (sent['retry_after'] as num?)?.toInt() ?? 60, onResend: _send),
          ] else ...[
            const Gap(24),
            AsyncButton(
              label: context.tr('forgot.send'),
              onPressed: () async {
                try {
                  await _send();
                } catch (e) {
                  if (context.mounted) toast(context, otpErrorText(context, e), error: true);
                }
              },
            ),
          ],
        ],
      ),
    );
  }
}

/// Passwordless login: a one-time code to the registered email, or by SMS for a phone number.
class OtpLoginScreen extends StatefulWidget {
  const OtpLoginScreen({super.key});

  @override
  State<OtpLoginScreen> createState() => _OtpLoginScreenState();
}

class _OtpLoginScreenState extends State<OtpLoginScreen> {
  final _id = TextEditingController();
  final _code = TextEditingController();
  Map? _sent;
  bool _busy = false;

  @override
  void dispose() {
    _id.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<int?> _request() async {
    if (_id.text.trim().isEmpty) {
      toast(context, context.tr('validation.required'), error: true);
      return null;
    }
    final r = Map.from(await Api.instance.post('/auth/login-otp/request', {'identifier': _id.text.trim()}) as Map);
    if (mounted) setState(() => _sent = r);
    return (r['retry_after'] as num?)?.toInt();
  }

  Future<void> _verify() async {
    if (_busy) return;
    if (_code.text.trim().length != 6) {
      toast(context, context.tr('verify.enterCode'), error: true);
      return;
    }
    _busy = true;
    final session = context.read<Session>();
    final navigator = Navigator.of(context);
    try {
      final res = await Api.instance.post('/auth/login-otp/verify', {
        'identifier': _id.text.trim(),
        'code': _code.text.trim(),
      });
      await session.loginWith(res as Map);
      navigator.popUntil((r) => r.isFirst);
    } catch (e) {
      if (mounted) toast(context, otpErrorText(context, e), error: true);
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final sent = _sent;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('otp.loginTitle'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        children: [
          Text(
            context.tr(sent == null ? 'otp.loginIntro' : 'otp.loginEnterCode'),
            style: context.text.bodyLarge?.copyWith(color: context.palette.muted),
          ),
          const Gap(20),
          TextField(
            controller: _id,
            enabled: sent == null,
            keyboardType: TextInputType.emailAddress,
            decoration: InputDecoration(
              labelText: context.tr('otp.identifier'),
              prefixIcon: const Icon(Icons.alternate_email_rounded),
            ),
          ),
          if (sent != null) ...[
            const Gap(12),
            OtpSentInfo(sentTo: sent['sent_to'] as String?, devCode: sent['dev_code'] as String?),
            const Gap(12),
            OtpCodeField(controller: _code, onCompleted: (_) => _verify()),
            const Gap(24),
            AsyncButton(label: context.tr('auth.login'), onPressed: _verify),
            ResendButton(initialCooldown: (sent['retry_after'] as num?)?.toInt() ?? 60, onResend: _request),
          ] else ...[
            const Gap(24),
            AsyncButton(
              label: context.tr('forgot.send'),
              onPressed: () async {
                try {
                  await _request();
                } catch (e) {
                  if (context.mounted) toast(context, otpErrorText(context, e), error: true);
                }
              },
            ),
          ],
          const Gap(16),
          Text(
            context.tr('otp.securityNote'),
            textAlign: TextAlign.center,
            style: context.text.bodySmall?.copyWith(color: context.palette.muted),
          ),
        ],
      ),
    );
  }
}
