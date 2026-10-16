import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'api.dart';
import 'format.dart';
import 'i18n.dart';
import 'settings.dart';
import 'theme.dart';

// ---- Navigation & feedback ---------------------------------------------------

Future<T?> push<T>(BuildContext context, Widget page) =>
    Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => page));

String errorText(BuildContext context, Object error) {
  if (error is ApiError) {
    if (error.network) return context.tr('error.network');
    return context.serverMessage(error.message);
  }
  return context.tr('error.generic');
}

void toast(BuildContext context, String message, {bool error = false}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message), backgroundColor: error ? context.palette.danger : null));
}

/// Runs [action] and shows any error as a toast.
Future<void> guard(BuildContext context, Future<void> Function() action) async {
  try {
    await action();
  } catch (e) {
    if (context.mounted) toast(context, errorText(context, e), error: true);
  }
}

Future<bool> confirm(
  BuildContext context, {
  required String title,
  String? message,
  required String confirmLabel,
  bool destructive = false,
}) async {
  final cancel = context.tr('common.cancel');
  final danger = context.palette.danger;
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(title),
      content: message == null ? null : Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d, false), child: Text(cancel)),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(64, 44), backgroundColor: destructive ? danger : null),
          onPressed: () => Navigator.pop(d, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return ok ?? false;
}

Future<String?> promptText(
  BuildContext context, {
  required String title,
  String? hint,
  String? initial,
  required String confirmLabel,
}) async {
  final controller = TextEditingController(text: initial);
  final cancel = context.tr('common.cancel');
  final result = await showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: controller,
        autofocus: true,
        maxLines: 3,
        minLines: 1,
        decoration: InputDecoration(hintText: hint),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d), child: Text(cancel)),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(64, 44)),
          onPressed: () => Navigator.pop(d, controller.text.trim()),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  controller.dispose();
  return result;
}

/// Bottom-sheet list picker. Returns the chosen value, or null when dismissed.
Future<String?> pickOption(
  BuildContext context, {
  required String title,
  required List<(String value, String label)> options,
  String? selected,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (sheet) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(sheet).size.height * .7),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(title, style: sheet.text.titleLarge),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.only(bottom: 12),
                children: [
                  for (final (value, label) in options)
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                      title: Text(label),
                      trailing: value == selected ? Icon(Icons.check_rounded, color: sheet.colors.primary) : null,
                      onTap: () => Navigator.pop(sheet, value),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

// ---- Layout primitives -----------------------------------------------------------

class Gap extends StatelessWidget {
  final double size;
  const Gap(this.size, {super.key});

  @override
  Widget build(BuildContext context) => SizedBox(width: size, height: size);
}

class BrandMark extends StatelessWidget {
  final double size;
  const BrandMark({super.key, this.size = 48});

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: context.colors.primary, borderRadius: BorderRadius.circular(size * .3)),
    child: CustomPaint(painter: _LogoPainter()),
  );
}

/// The app logo: a blood drop with a plus sign cut out. Same shape as the launcher icon
/// (android/app/src/main/res/drawable/ic_launcher_foreground.xml, 108-unit canvas).
class _LogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    // The icon's drop spans x 36..72, y 26..82 of 108; scale it up to fill the mark nicely.
    final s = size.width / 72;
    canvas.translate(size.width / 2 - 54 * s, size.height / 2 - 55 * s);
    canvas.scale(s);
    final drop = Path()
      ..moveTo(54, 26)
      ..cubicTo(54, 26, 36, 46, 36, 64)
      ..arcToPoint(const Offset(72, 64), radius: const Radius.circular(18), clockwise: false)
      ..cubicTo(72, 46, 54, 26, 54, 26)
      ..close()
      ..addPolygon(const [
        Offset(51.5, 55),
        Offset(56.5, 55),
        Offset(56.5, 60.5),
        Offset(62, 60.5),
        Offset(62, 65.5),
        Offset(56.5, 65.5),
        Offset(56.5, 71),
        Offset(51.5, 71),
        Offset(51.5, 65.5),
        Offset(46, 65.5),
        Offset(46, 60.5),
        Offset(51.5, 60.5),
      ], true)
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(drop, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Flat bordered surface: the basic card of the design.
class SurfaceCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final VoidCallback? onTap;
  final Color? color;
  final Color? borderColor;

  const SurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.margin = EdgeInsets.zero,
    this.onTap,
    this.color,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: margin,
    child: Material(
      color: color ?? context.colors.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: borderColor ?? context.palette.border),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(padding: padding, child: child),
      ),
    ),
  );
}

/// Tinted surface for notices (warning, success, info).
class Notice extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color color;
  final VoidCallback? onTap;
  final String? title;

  const Notice({super.key, required this.icon, required this.text, required this.color, this.onTap, this.title});

  @override
  Widget build(BuildContext context) => SurfaceCard(
    onTap: onTap,
    padding: const EdgeInsets.all(14),
    color: color.withValues(alpha: .08),
    borderColor: color.withValues(alpha: .25),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: color, size: 20),
        const Gap(12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (title != null) ...[
                Text(title!, style: context.text.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
                const Gap(2),
              ],
              Text(text, style: context.text.bodyMedium),
            ],
          ),
        ),
        if (onTap != null) Icon(Icons.chevron_right_rounded, color: context.palette.muted),
      ],
    ),
  );
}

class SectionTitle extends StatelessWidget {
  final String text;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;

  const SectionTitle(this.text, {super.key, this.trailing, this.padding = const EdgeInsets.fromLTRB(4, 24, 4, 10)});

  @override
  Widget build(BuildContext context) => Padding(
    padding: padding,
    child: Row(
      children: [
        Expanded(
          child: Text(
            text,
            style: context.text.titleSmall?.copyWith(color: context.palette.muted, fontWeight: FontWeight.w700),
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

/// Sticky footer for primary actions.
class BottomBar extends StatelessWidget {
  final Widget child;
  const BottomBar({super.key, required this.child});

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: context.theme.scaffoldBackgroundColor,
      border: Border(top: BorderSide(color: context.palette.border)),
    ),
    child: SafeArea(
      top: false,
      child: Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 12), child: child),
    ),
  );
}

// ---- Small display widgets -------------------------------------------------------

class Pill extends StatelessWidget {
  final String label;
  final Color color;
  final IconData? icon;

  const Pill(this.label, {super.key, required this.color, this.icon});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(color: color.withValues(alpha: .12), borderRadius: BorderRadius.circular(99)),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[Icon(icon, size: 13, color: color), const Gap(4)],
        Text(
          label,
          style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600, height: 1.3),
        ),
      ],
    ),
  );
}

class UrgencyPill extends StatelessWidget {
  final Object? urgency;
  const UrgencyPill(this.urgency, {super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final color = switch (urgency) {
      'critical' => p.danger,
      'urgent' => p.warning,
      _ => p.muted,
    };
    return Pill(context.urgencyLabel(urgency), color: color);
  }
}

class VerifiedPill extends StatelessWidget {
  final bool verified;
  const VerifiedPill(this.verified, {super.key});

  @override
  Widget build(BuildContext context) => verified
      ? Pill(context.tr('request.verified'), color: context.palette.success, icon: Icons.verified_rounded)
      : Pill(context.tr('request.unverified'), color: context.palette.muted, icon: Icons.help_outline_rounded);
}

class BloodBadge extends StatelessWidget {
  final Object? group;
  final double size;
  const BloodBadge(this.group, {super.key, this.size = 44});

  @override
  Widget build(BuildContext context) {
    final c = context.colors.primary;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: c.withValues(alpha: .1), borderRadius: BorderRadius.circular(size * .32)),
      child: Text(
        '${group ?? ''}',
        style: TextStyle(color: c, fontWeight: FontWeight.w800, fontSize: size * .32),
      ),
    );
  }
}

class Avatar extends StatelessWidget {
  final Object? name;
  final double size;
  final String? imageUrl;
  final bool online;

  const Avatar(this.name, {super.key, this.size = 40, this.imageUrl, this.online = false});

  String get _initials {
    final words = '${name ?? ''}'.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).take(2);
    return words.map((w) => w.characters.first.toUpperCase()).join();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        children: [
          CircleAvatar(
            radius: size / 2,
            backgroundColor: p.subtle,
            foregroundImage: imageUrl == null ? null : NetworkImage(imageUrl!),
            child: Text(
              _initials,
              style: TextStyle(fontSize: size * .36, fontWeight: FontWeight.w700, color: context.colors.onSurface),
            ),
          ),
          if (online)
            Positioned(
              right: 0,
              bottom: 0,
              child: Container(
                width: size * .3,
                height: size * .3,
                decoration: BoxDecoration(
                  color: p.success,
                  shape: BoxShape.circle,
                  border: Border.all(color: context.colors.surface, width: 2),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final VoidCallback? onTap;
  final Widget? trailing;

  const InfoRow({super.key, required this.icon, required this.label, required this.value, this.onTap, this.trailing});

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(12),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Icon(icon, size: 20, color: context.palette.muted),
          const Gap(14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: context.text.bodySmall?.copyWith(color: context.palette.muted)),
                const Gap(2),
                Text(value, style: context.text.bodyLarge),
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    ),
  );
}

class StatTile extends StatelessWidget {
  final String value;
  final String label;
  const StatTile({super.key, required this.value, required this.label});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(value, style: context.text.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
      const Gap(2),
      Text(label, style: context.text.bodySmall?.copyWith(color: context.palette.muted)),
    ],
  );
}

class MenuTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;
  final Widget? trailing;

  const MenuTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    required this.onTap,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) => ListTile(
    leading: Icon(icon),
    title: Text(title, style: context.text.bodyLarge?.copyWith(fontWeight: FontWeight.w500)),
    subtitle: subtitle == null ? null : Text(subtitle!),
    trailing: trailing ?? Icon(Icons.chevron_right_rounded, color: context.palette.muted),
    onTap: onTap,
  );
}

// ---- Inputs ------------------------------------------------------------------

class PasswordField extends StatefulWidget {
  final TextEditingController controller;
  final String label;
  final ValueChanged<String>? onSubmitted;
  final FormFieldValidator<String>? validator;
  final TextInputAction textInputAction;
  final Iterable<String>? autofillHints;

  const PasswordField({
    super.key,
    required this.controller,
    required this.label,
    this.onSubmitted,
    this.validator,
    this.textInputAction = TextInputAction.done,
    this.autofillHints,
  });

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: widget.controller,
    obscureText: _hidden,
    validator: widget.validator,
    onFieldSubmitted: widget.onSubmitted,
    textInputAction: widget.textInputAction,
    autofillHints: widget.autofillHints,
    decoration: InputDecoration(
      labelText: widget.label,
      prefixIcon: const Icon(Icons.lock_outline_rounded),
      suffixIcon: IconButton(
        tooltip: context.tr(_hidden ? 'auth.showPassword' : 'auth.hidePassword'),
        icon: Icon(_hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined),
        onPressed: () => setState(() => _hidden = !_hidden),
      ),
    ),
  );
}

/// Read-only field that opens a picker (date, time, list).
class PickerField extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final VoidCallback onTap;
  final String? errorText;

  const PickerField({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    required this.onTap,
    this.errorText,
  });

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(14),
    child: InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        errorText: errorText,
        prefixIcon: Icon(icon),
        suffixIcon: const Icon(Icons.expand_more_rounded),
      ),
      child: Text(value, style: context.text.bodyLarge, maxLines: 1, overflow: TextOverflow.ellipsis),
    ),
  );
}

/// Primary button that shows a spinner while [onPressed] runs and reports errors as a toast.
class AsyncButton extends StatefulWidget {
  final String label;
  final Future<void> Function()? onPressed;
  final IconData? icon;
  final bool outlined;
  final bool expand;

  const AsyncButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.outlined = false,
    this.expand = true,
  });

  @override
  State<AsyncButton> createState() => _AsyncButtonState();
}

class _AsyncButtonState extends State<AsyncButton> {
  bool _busy = false;

  Future<void> _run() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.onPressed!();
    } catch (e) {
      if (mounted) toast(context, errorText(context, e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final fg = widget.outlined ? context.colors.primary : context.colors.onPrimary;
    final Widget child = _busy
        ? SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: fg))
        : widget.icon == null
        ? Text(widget.label, textAlign: TextAlign.center)
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(widget.icon, size: 20),
              const Gap(8),
              Flexible(child: Text(widget.label, overflow: TextOverflow.ellipsis)),
            ],
          );
    final onPressed = widget.onPressed == null ? null : _run;
    final button = widget.outlined
        ? OutlinedButton(onPressed: onPressed, child: child)
        : FilledButton(onPressed: onPressed, child: child);
    return widget.expand ? SizedBox(width: double.infinity, child: button) : button;
  }
}

class LanguageToggle extends StatelessWidget {
  const LanguageToggle({super.key});

  @override
  Widget build(BuildContext context) => TextButton.icon(
    onPressed: () => context.read<AppSettings>().setLanguage(context.isBn ? 'en' : 'bn'),
    icon: const Icon(Icons.translate_rounded, size: 18),
    label: Text(context.isBn ? 'English' : 'বাংলা'),
  );
}

// ---- States --------------------------------------------------------------------

class StateView extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool loading;

  const StateView({super.key, required this.icon, required this.title, this.message, this.actionLabel, this.onAction})
    : loading = false;

  const StateView.loading({super.key})
    : icon = Icons.hourglass_empty_rounded,
      title = '',
      message = null,
      actionLabel = null,
      onAction = null,
      loading = true;

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Center(child: SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 2.5)));
    }
    final p = context.palette;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(color: p.subtle, shape: BoxShape.circle),
              child: Icon(icon, size: 28, color: p.muted),
            ),
            const Gap(16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: context.text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            if (message != null) ...[
              const Gap(6),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: context.text.bodyMedium?.copyWith(color: p.muted),
              ),
            ],
            if (actionLabel != null) ...[
              const Gap(20),
              OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size(140, 44)),
                onPressed: onAction,
                child: Text(actionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Loads data once with loading / error / retry handling.
class Loader extends StatefulWidget {
  final Future<dynamic> Function() load;
  final Widget Function(BuildContext context, dynamic data, Future<void> Function() reload) builder;

  const Loader({super.key, required this.load, required this.builder});

  @override
  State<Loader> createState() => _LoaderState();
}

class _LoaderState extends State<Loader> {
  dynamic _data;
  Object? _error;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    try {
      final data = await widget.load();
      if (!mounted) return;
      setState(() {
        _data = data;
        _error = null;
        _loaded = true;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded && _error != null) {
      return StateView(
        icon: Icons.cloud_off_rounded,
        title: context.tr('error.loadFailed'),
        message: errorText(context, _error!),
        actionLabel: context.tr('common.retry'),
        onAction: () {
          setState(() => _error = null);
          _reload();
        },
      );
    }
    if (!_loaded) return const StateView.loading();
    return widget.builder(context, _data, _reload);
  }
}

/// Infinite-scroll list over the API's `{page, pages, data}` responses.
class PagedList extends StatefulWidget {
  final Future<Map> Function(int page) fetch;
  final Widget Function(BuildContext context, Map item) itemBuilder;
  final IconData emptyIcon;
  final String emptyTitle;
  final String? emptyMessage;
  final EdgeInsetsGeometry padding;
  final double spacing;
  final Widget? header;
  final bool reverse;

  const PagedList({
    super.key,
    required this.fetch,
    required this.itemBuilder,
    required this.emptyTitle,
    this.emptyIcon = Icons.inbox_outlined,
    this.emptyMessage,
    this.padding = const EdgeInsets.fromLTRB(16, 8, 16, 96),
    this.spacing = 10,
    this.header,
    this.reverse = false,
  });

  @override
  State<PagedList> createState() => PagedListState();
}

class PagedListState extends State<PagedList> {
  final items = <Map>[];
  final _scroll = ScrollController();
  int _page = 0, _pages = 1, _generation = 0;
  bool _loading = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 400) _loadMore();
    });
    _loadMore();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> reload() async {
    _generation++;
    setState(() {
      items.clear();
      _page = 0;
      _pages = 1;
      _error = null;
      _loading = false;
    });
    await _loadMore();
  }

  void prepend(Map item) {
    if (mounted) setState(() => items.insert(0, item));
  }

  void update(bool Function(Map) test, void Function(Map) change) {
    var changed = false;
    for (final item in items.where(test)) {
      change(item);
      changed = true;
    }
    if (changed && mounted) setState(() {});
  }

  void removeWhere(bool Function(Map) test) {
    if (mounted) setState(() => items.removeWhere(test));
  }

  Future<void> _loadMore() async {
    if (_loading || _page >= _pages) return;
    final generation = _generation;
    setState(() => _loading = true);
    try {
      final r = await widget.fetch(_page + 1);
      if (!mounted || generation != _generation) return;
      setState(() {
        _page = (r['page'] as num?)?.toInt() ?? _page + 1;
        _pages = (r['pages'] as num?)?.toInt() ?? 1;
        items.addAll(List<Map>.from(r['data'] as List? ?? const []));
        _error = null;
        _loading = false;
      });
      // Keep loading while the first pages don't fill the screen
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _scroll.hasClients && _scroll.position.maxScrollExtent <= 0) _loadMore();
      });
    } catch (e) {
      if (mounted && generation == _generation) {
        setState(() {
          _error = e;
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      if (_error != null) {
        return StateView(
          icon: Icons.cloud_off_rounded,
          title: context.tr('error.loadFailed'),
          message: errorText(context, _error!),
          actionLabel: context.tr('common.retry'),
          onAction: reload,
        );
      }
      if (_loading || _page == 0) return const StateView.loading();
      return RefreshIndicator(
        onRefresh: reload,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: widget.padding,
          children: [
            ?widget.header,
            SizedBox(
              height: 360,
              child: StateView(icon: widget.emptyIcon, title: widget.emptyTitle, message: widget.emptyMessage),
            ),
          ],
        ),
      );
    }

    final offset = widget.header == null ? 0 : 1;
    final footer = _page < _pages || _error != null;
    return RefreshIndicator(
      onRefresh: reload,
      child: ListView.builder(
        controller: _scroll,
        reverse: widget.reverse,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: widget.padding,
        itemCount: offset + items.length + (footer ? 1 : 0),
        itemBuilder: (context, i) {
          if (offset == 1 && i == 0) return widget.header!;
          final k = i - offset;
          if (k >= items.length) {
            return Padding(
              padding: const EdgeInsets.all(12),
              child: Center(
                child: _error != null
                    ? TextButton(onPressed: _loadMore, child: Text(context.tr('common.retry')))
                    : const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)),
              ),
            );
          }
          return Padding(
            padding: EdgeInsets.only(bottom: widget.spacing),
            child: widget.itemBuilder(context, items[k]),
          );
        },
      ),
    );
  }
}

/// Live HH:MM:SS countdown to a deadline; turns red in the last 30 minutes.
class Countdown extends StatefulWidget {
  final DateTime deadline;
  const Countdown({super.key, required this.deadline});

  @override
  State<Countdown> createState() => _CountdownState();
}

class _CountdownState extends State<Countdown> {
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final left = widget.deadline.difference(DateTime.now());
    final passed = left.isNegative;
    final critical = !passed && left.inMinutes < 30;
    final color = passed || critical ? p.danger : context.colors.onSurface;
    String two(int n) => n.toString().padLeft(2, '0');
    final clock = '${two(left.inHours)}:${two(left.inMinutes % 60)}:${two(left.inSeconds % 60)}';
    return SurfaceCard(
      color: critical || passed ? p.danger.withValues(alpha: .06) : null,
      borderColor: critical || passed ? p.danger.withValues(alpha: .3) : null,
      padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
      child: Column(
        children: [
          Text(
            context.tr(passed ? 'time.deadlinePassed' : 'request.timeLeft'),
            style: context.text.labelLarge?.copyWith(color: p.muted),
          ),
          if (!passed) ...[
            const Gap(6),
            Text(
              context.digits(clock),
              style: TextStyle(
                fontSize: 40,
                fontWeight: FontWeight.w800,
                color: color,
                letterSpacing: 1,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
          const Gap(4),
          Text(
            critical
                ? context.tr('request.criticalLeft', {'m': left.inMinutes})
                : fmtDateTime(context, widget.deadline),
            style: context.text.bodySmall?.copyWith(
              color: critical ? p.danger : p.muted,
              fontWeight: critical ? FontWeight.w600 : null,
            ),
          ),
        ],
      ),
    );
  }
}
