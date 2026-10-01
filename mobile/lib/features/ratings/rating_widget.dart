import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/api.dart';
import '../../core/session.dart';
import '../../core/ui.dart';

/// Interactive star rating with live average. Works for donors, posts and the app itself.
class RatingWidget extends StatefulWidget {
  final String targetType; // donor | post | app
  final int targetId;
  const RatingWidget({super.key, required this.targetType, this.targetId = 0});
  @override
  State<RatingWidget> createState() => _RatingWidgetState();
}

class _RatingWidgetState extends State<RatingWidget> {
  double avg = 0;
  int count = 0, mine = 0;

  String get _path => '/ratings/${widget.targetType}/${widget.targetType == 'app' ? 0 : widget.targetId}';

  @override
  void initState() {
    super.initState();
    _load();
    context.read<Session>().socket?.on('rating:update', _live);
  }

  void _live(dynamic d) {
    if (d is Map && d['target_type'] == widget.targetType && d['target_id'] == (widget.targetType == 'app' ? 0 : widget.targetId) && mounted) {
      setState(() {
        avg = (d['average'] as num).toDouble();
        count = d['count'];
      });
    }
  }

  @override
  void dispose() {
    context.read<Session>().socket?.off('rating:update', _live);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await Api.instance.get(_path);
      if (mounted) {
        setState(() {
          avg = (r['average'] as num).toDouble();
          count = r['count'];
          mine = r['my_stars'] ?? 0;
        });
      }
    } catch (_) {}
  }

  Future<void> _rate(int stars) async {
    setState(() => mine = stars);
    try {
      await Api.instance.post('/ratings', {'target_type': widget.targetType, 'target_id': widget.targetId, 'stars': stars});
    } catch (e) {
      if (mounted) toast(context, '$e', error: true);
      _load();
    }
  }

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 1; i <= 5; i++)
          GestureDetector(
            onTap: () => _rate(i),
            child: Icon(i <= mine ? Icons.star : Icons.star_border, color: Colors.amber.shade700, size: 30),
          ),
        const SizedBox(width: 8),
        Text(count == 0 ? 'No ratings yet' : '${avg.toStringAsFixed(1)} ($count)', style: TextStyle(color: Colors.grey.shade700)),
      ]);
}
