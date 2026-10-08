import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/api.dart';
import '../../core/i18n.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

/// Interactive star rating with a live average. Works for donors, posts and the app itself.
class RatingWidget extends StatefulWidget {
  final String targetType; // donor | post | app
  final int targetId;

  const RatingWidget({super.key, required this.targetType, this.targetId = 0});

  @override
  State<RatingWidget> createState() => _RatingWidgetState();
}

class _RatingWidgetState extends State<RatingWidget> {
  late final Session _session;
  double _average = 0;
  int _count = 0, _mine = 0;

  int get _id => widget.targetType == 'app' ? 0 : widget.targetId;

  @override
  void initState() {
    super.initState();
    _session = context.read<Session>()..listen('rating:update', _onLive);
    _load();
  }

  @override
  void dispose() {
    _session.unlisten('rating:update', _onLive);
    super.dispose();
  }

  void _onLive(dynamic d) {
    if (d is! Map || d['target_type'] != widget.targetType || d['target_id'] != _id || !mounted) return;
    setState(() {
      _average = (d['average'] as num).toDouble();
      _count = (d['count'] as num).toInt();
    });
  }

  Future<void> _load() async {
    try {
      final r = await Api.instance.get('/ratings/${widget.targetType}/$_id');
      if (!mounted) return;
      setState(() {
        _average = (r['average'] as num).toDouble();
        _count = (r['count'] as num).toInt();
        _mine = (r['my_stars'] as num?)?.toInt() ?? 0;
      });
    } catch (_) {}
  }

  Future<void> _rate(int stars) async {
    final previous = _mine;
    setState(() => _mine = stars);
    try {
      final r = await Api.instance.post('/ratings', {
        'target_type': widget.targetType,
        'target_id': _id,
        'stars': stars,
      });
      if (!mounted) return;
      setState(() {
        _average = (r['average'] as num).toDouble();
        _count = (r['count'] as num).toInt();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _mine = previous);
      toast(context, errorText(context, e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    const star = Color(0xFFF5A524);
    return Row(
      children: [
        for (var i = 1; i <= 5; i++)
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: context.digits(i),
            onPressed: () => _rate(i),
            icon: Icon(i <= _mine ? Icons.star_rounded : Icons.star_outline_rounded, color: star, size: 30),
          ),
        const Gap(8),
        Expanded(
          child: Text(
            _count == 0
                ? context.tr('rating.none')
                : context.tr('rating.summary', {'avg': context.digits(_average.toStringAsFixed(1)), 'n': _count}),
            textAlign: TextAlign.end,
            style: context.text.bodySmall?.copyWith(color: context.palette.muted),
          ),
        ),
      ],
    );
  }
}
