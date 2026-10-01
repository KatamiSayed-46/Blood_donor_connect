import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/api.dart';
import '../../core/session.dart';
import '../../core/ui.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _id = TextEditingController(), _pw = TextEditingController();
  bool _busy = false, _hide = true;

  Future<void> _login() async {
    setState(() => _busy = true);
    try {
      final res = await Api.instance.post('/auth/login', {'identifier': _id.text, 'password': _pw.text});
      if (mounted) await context.read<Session>().loginWith(res);
    } catch (e) {
      if (mounted) toast(context, '$e', error: true);
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Icon(Icons.bloodtype, size: 72, color: brand),
                const SizedBox(height: 8),
                const Text('Blood Donor Connect', textAlign: TextAlign.center, style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
                Text('Connecting donors with those in need', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey.shade600)),
                const SizedBox(height: 32),
                TextField(controller: _id, decoration: const InputDecoration(labelText: 'Username, email or phone', prefixIcon: Icon(Icons.person_outline))),
                const SizedBox(height: 12),
                TextField(
                  controller: _pw,
                  obscureText: _hide,
                  onSubmitted: (_) => _login(),
                  decoration: InputDecoration(
                    labelText: 'Password',
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(icon: Icon(_hide ? Icons.visibility : Icons.visibility_off), onPressed: () => setState(() => _hide = !_hide)),
                  ),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ForgotScreen())), child: const Text('Forgot password?')),
                ),
                FilledButton(onPressed: _busy ? null : _login, child: _busy ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Text('Log in')),
                const SizedBox(height: 8),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RegisterScreen())),
                  child: const Text('Create account'),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});
  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController(), _user = TextEditingController(), _email = TextEditingController(), _phone = TextEditingController(), _pw = TextEditingController();
  Timer? _debounce;
  bool? _available; // null = unknown / checking
  String? _reason;
  bool _checking = false, _busy = false;

  void _onUsername(String v) {
    _debounce?.cancel();
    setState(() {
      _available = null;
      _reason = null;
    });
    if (v.trim().length < 3) return;
    setState(() => _checking = true);
    _debounce = Timer(const Duration(milliseconds: 450), () async {
      try {
        final r = await Api.instance.get('/auth/username-available', query: {'username': v.trim()});
        if (mounted && v == _user.text) {
          setState(() {
            _available = r['available'];
            _reason = r['reason'];
            _checking = false;
          });
        }
      } catch (_) {
        if (mounted) setState(() => _checking = false);
      }
    });
  }

  Future<void> _register() async {
    if (!_form.currentState!.validate() || _available != true) return;
    setState(() => _busy = true);
    try {
      final res = await Api.instance.post('/auth/register', {
        'name': _name.text, 'username': _user.text, 'email': _email.text, 'phone': _phone.text, 'password': _pw.text,
      });
      if (!mounted) return;
      final session = context.read<Session>();
      await session.loginWith(res);
      if (!mounted) return;
      Navigator.of(context).popUntil((r) => r.isFirst);
      Navigator.push(context, MaterialPageRoute(builder: (_) => VerifyScreen(devEmailCode: res['dev_email_code'], devPhoneCode: res['dev_phone_code'])));
    } catch (e) {
      if (mounted) toast(context, '$e', error: true);
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    Widget? status;
    if (_checking) {
      status = const Padding(padding: EdgeInsets.all(12), child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)));
    } else if (_available == true) {
      status = const Icon(Icons.check_circle, color: Colors.green);
    } else if (_available == false) {
      status = const Icon(Icons.cancel, color: Colors.red);
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Create account')),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.all(20), children: [
          TextFormField(controller: _name, decoration: const InputDecoration(labelText: 'Full name'), validator: (v) => (v ?? '').trim().isEmpty ? 'Required' : null),
          const SizedBox(height: 12),
          TextFormField(
            controller: _user,
            onChanged: _onUsername,
            decoration: InputDecoration(
              labelText: 'Username',
              suffixIcon: status,
              helperText: _available == true ? 'Username is available' : null,
              errorText: _available == false ? (_reason ?? 'Username already taken') : null,
            ),
            validator: (v) => (v ?? '').trim().length < 3 ? 'At least 3 characters' : null,
          ),
          const SizedBox(height: 12),
          TextFormField(controller: _email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Email'), validator: (v) => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v ?? '') ? null : 'Enter a valid email'),
          const SizedBox(height: 12),
          TextFormField(controller: _phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Phone (01XXXXXXXXX)'), validator: (v) => RegExp(r'^(\+?88)?01[3-9]\d{8}$').hasMatch(v ?? '') ? null : 'Enter a valid Bangladeshi number'),
          const SizedBox(height: 12),
          TextFormField(controller: _pw, obscureText: true, decoration: const InputDecoration(labelText: 'Password (min 6)'), validator: (v) => (v ?? '').length < 6 ? 'At least 6 characters' : null),
          const SizedBox(height: 24),
          FilledButton(onPressed: _busy || _available != true ? null : _register, child: const Text('Register')),
        ]),
      ),
    );
  }
}

/// Gmail-style two-step verification: email code, then phone code.
class VerifyScreen extends StatefulWidget {
  final String? devEmailCode, devPhoneCode;
  const VerifyScreen({super.key, this.devEmailCode, this.devPhoneCode});
  @override
  State<VerifyScreen> createState() => _VerifyScreenState();
}

class _VerifyScreenState extends State<VerifyScreen> {
  final _code = TextEditingController();
  String? _devCode;
  bool _busy = false;

  String get _channel {
    final u = context.read<Session>().user!;
    return u['email_verified'] != true ? 'email' : 'phone';
  }

  @override
  void initState() {
    super.initState();
    _devCode = _channel == 'email' ? widget.devEmailCode : widget.devPhoneCode;
  }

  Future<void> _verify() async {
    setState(() => _busy = true);
    final s = context.read<Session>();
    try {
      await Api.instance.post('/auth/verify', {'channel': _channel, 'code': _code.text.trim()});
      await s.refreshUser();
      if (!mounted) return;
      _code.clear();
      final done = s.user!['email_verified'] == true && s.user!['phone_verified'] == true;
      if (done) {
        Navigator.pop(context);
      } else {
        setState(() => _devCode = _channel == 'email' ? widget.devEmailCode : widget.devPhoneCode);
      }
    } catch (e) {
      if (mounted) toast(context, '$e', error: true);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _resend() async {
    try {
      final r = await Api.instance.post('/auth/resend-otp', {'channel': _channel});
      setState(() => _devCode = r['dev_code']);
      if (mounted) toast(context, 'Code sent');
    } catch (e) {
      if (mounted) toast(context, '$e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    context.watch<Session>();
    final isEmail = _channel == 'email';
    final u = context.read<Session>().user!;
    return Scaffold(
      appBar: AppBar(title: Text(isEmail ? 'Verify your email' : 'Verify your phone')),
      body: ListView(padding: const EdgeInsets.all(24), children: [
        Row(children: [
          _step('1', 'Email', !isEmail),
          Expanded(child: Divider(color: Colors.grey.shade400)),
          _step('2', 'Phone', false),
        ]),
        const SizedBox(height: 24),
        Text('Enter the 6-digit code sent to ${isEmail ? u['email'] : u['phone']}'),
        const SizedBox(height: 16),
        TextField(controller: _code, keyboardType: TextInputType.number, maxLength: 6, textAlign: TextAlign.center, style: const TextStyle(fontSize: 28, letterSpacing: 8), decoration: const InputDecoration(counterText: '')),
        if (_devCode != null)
          Container(
            margin: const EdgeInsets.symmetric(vertical: 8),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: Colors.amber.shade50, borderRadius: BorderRadius.circular(10)),
            child: Text('Demo mode: your code is $_devCode', textAlign: TextAlign.center),
          ),
        const SizedBox(height: 8),
        FilledButton(onPressed: _busy ? null : _verify, child: const Text('Verify')),
        TextButton(onPressed: _resend, child: const Text('Resend code')),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Skip for now')),
      ]),
    );
  }

  Widget _step(String n, String label, bool done) => Column(children: [
        CircleAvatar(radius: 14, backgroundColor: done ? Colors.green : brand, child: done ? const Icon(Icons.check, size: 16, color: Colors.white) : Text(n, style: const TextStyle(color: Colors.white))),
        const SizedBox(height: 4),
        Text(label, style: const TextStyle(fontSize: 12)),
      ]);
}

class ForgotScreen extends StatefulWidget {
  const ForgotScreen({super.key});
  @override
  State<ForgotScreen> createState() => _ForgotScreenState();
}

class _ForgotScreenState extends State<ForgotScreen> {
  final _id = TextEditingController(), _code = TextEditingController(), _pw = TextEditingController();
  bool _sent = false;
  String? _dev;

  Future<void> _go() async {
    try {
      if (!_sent) {
        final r = await Api.instance.post('/auth/forgot-password', {'identifier': _id.text});
        setState(() {
          _sent = true;
          _dev = r['dev_code'];
        });
      } else {
        await Api.instance.post('/auth/reset-password', {'identifier': _id.text, 'code': _code.text, 'newPassword': _pw.text});
        if (mounted) {
          toast(context, 'Password updated. Please log in.');
          Navigator.pop(context);
        }
      }
    } catch (e) {
      if (mounted) toast(context, '$e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Reset password')),
        body: ListView(padding: const EdgeInsets.all(20), children: [
          TextField(controller: _id, decoration: const InputDecoration(labelText: 'Username or email')),
          if (_sent) ...[
            const SizedBox(height: 12),
            if (_dev != null) Text('Demo mode: code is $_dev', style: const TextStyle(color: Colors.orange)),
            TextField(controller: _code, decoration: const InputDecoration(labelText: '6-digit code')),
            const SizedBox(height: 12),
            TextField(controller: _pw, obscureText: true, decoration: const InputDecoration(labelText: 'New password')),
          ],
          const SizedBox(height: 20),
          FilledButton(onPressed: _go, child: Text(_sent ? 'Update password' : 'Send code')),
        ]),
      );
}
