import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/api.dart';
import '../../core/i18n.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

/// Friendly text for OTP errors: attempts left, lockout and cooldown come from the server.
String otpErrorText(BuildContext context, Object e) {
  if (e is ApiError && !e.network) {
    if (e.status == 429 && e.retryAfter != null) {
      final s = e.retryAfter!;
      return s >= 120 ? context.tr('otp.tryLaterMin', {'m': (s / 60).ceil()}) : context.tr('otp.waitSec', {'s': s});
    }
    if (e.attemptsLeft != null) return context.tr('otp.wrongCode', {'n': e.attemptsLeft});
  }
  return errorText(context, e);
}

/// Large single-field 6-digit code input. Calls [onCompleted] when 6 digits are entered.
class OtpCodeField extends StatelessWidget {
  final TextEditingController controller;
  final ValueChanged<String>? onCompleted;
  final bool autofocus;

  const OtpCodeField({super.key, required this.controller, this.onCompleted, this.autofocus = true});

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    autofocus: autofocus,
    keyboardType: TextInputType.number,
    maxLength: 6,
    textAlign: TextAlign.center,
    autofillHints: const [AutofillHints.oneTimeCode],
    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
    style: const TextStyle(fontSize: 28, letterSpacing: 12, fontWeight: FontWeight.w700),
    decoration: const InputDecoration(counterText: '', hintText: '••••••'),
    onChanged: (v) {
      if (v.length == 6) onCompleted?.call(v);
    },
  );
}

/// "Code sent to e***@mail.com" plus the demo code when the server runs without SMS/email.
class OtpSentInfo extends StatelessWidget {
  final String? sentTo;
  final String? devCode;

  const OtpSentInfo({super.key, this.sentTo, this.devCode});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (sentTo != null)
        Text(
          context.tr('otp.sentTo', {'target': sentTo}),
          style: context.text.bodyMedium?.copyWith(color: context.palette.muted),
        ),
      if (devCode != null) ...[
        const Gap(12),
        Notice(
          icon: Icons.info_outline_rounded,
          color: context.palette.warning,
          text: context.tr('verify.demoCode', {'code': devCode}),
        ),
      ],
    ],
  );
}

/// Resend button with a countdown. [onResend] returns the new cooldown in seconds.
class ResendButton extends StatefulWidget {
  final int initialCooldown;
  final Future<int?> Function() onResend;

  const ResendButton({super.key, this.initialCooldown = 0, required this.onResend});

  @override
  State<ResendButton> createState() => _ResendButtonState();
}

class _ResendButtonState extends State<ResendButton> {
  Timer? _timer;
  int _left = 0;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _start(widget.initialCooldown);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _start(int seconds) {
    _timer?.cancel();
    setState(() => _left = seconds);
    if (seconds <= 0) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _left--);
      if (_left <= 0) t.cancel();
    });
  }

  Future<void> _resend() async {
    setState(() => _busy = true);
    try {
      final cooldown = await widget.onResend();
      if (mounted) _start(cooldown ?? 60);
    } catch (e) {
      if (!mounted) return;
      if (e is ApiError && e.retryAfter != null) _start(e.retryAfter!);
      toast(context, otpErrorText(context, e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: _left > 0 || _busy ? null : _resend,
    child: Text(_left > 0 ? context.tr('verify.resendIn', {'s': _left}) : context.tr('verify.resend')),
  );
}
