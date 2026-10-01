import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

const brand = Color(0xFFC62828);

ThemeData appTheme() => ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: brand, primary: brand),
      scaffoldBackgroundColor: const Color(0xFFFAF7F6),
      appBarTheme: const AppBarTheme(centerTitle: false, backgroundColor: Colors.white, surfaceTintColor: Colors.white, elevation: 0),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: Colors.grey.shade200)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
      ),
    );

void toast(BuildContext c, String msg, {bool error = false}) {
  ScaffoldMessenger.of(c)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg), backgroundColor: error ? Colors.red.shade700 : null, behavior: SnackBarBehavior.floating));
}

String fmtDate(dynamic s) {
  if (s == null) return '-';
  try {
    return DateFormat('d MMM y, h:mm a').format(DateTime.parse('$s'.replaceFirst(' ', 'T')).toLocal());
  } catch (_) {
    return '$s';
  }
}

String fmtDay(dynamic s) {
  if (s == null) return '-';
  try {
    return DateFormat('d MMM y').format(DateTime.parse('$s'.replaceFirst(' ', 'T')));
  } catch (_) {
    return '$s';
  }
}

const bloodGroups = ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'];
const districts = ['Dhaka', 'Chittagong', 'Sylhet', 'Rajshahi', 'Khulna', 'Barisal', 'Rangpur', 'Mymensingh', 'Comilla', "Cox's Bazar"];

class BloodBadge extends StatelessWidget {
  final String group;
  final double size;
  const BloodBadge(this.group, {super.key, this.size = 44});
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: brand.withOpacity(.1), shape: BoxShape.circle),
        child: Text(group, style: TextStyle(color: brand, fontWeight: FontWeight.w800, fontSize: size * .34)),
      );
}

class UrgencyChip extends StatelessWidget {
  final String urgency;
  const UrgencyChip(this.urgency, {super.key});
  @override
  Widget build(BuildContext context) {
    final c = urgency == 'critical' ? Colors.red.shade700 : urgency == 'urgent' ? Colors.orange.shade800 : Colors.blueGrey;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: c.withOpacity(.12), borderRadius: BorderRadius.circular(20)),
      child: Text(urgency.toUpperCase(), style: TextStyle(color: c, fontSize: 11, fontWeight: FontWeight.w700)),
    );
  }
}

class VerifiedChip extends StatelessWidget {
  final bool verified;
  const VerifiedChip(this.verified, {super.key});
  @override
  Widget build(BuildContext context) => Text(verified ? '🟢 Verified Request' : '🟡 Unverified Request', style: const TextStyle(fontSize: 12));
}

/// Paginated list that loads the next page when the user scrolls to the bottom.
class PagedList extends StatefulWidget {
  final Future<Map> Function(int page) fetch;
  final Widget Function(BuildContext, Map item) itemBuilder;
  final String empty;
  final Object? reloadKey;
  const PagedList({super.key, required this.fetch, required this.itemBuilder, this.empty = 'Nothing here yet', this.reloadKey});
  @override
  State<PagedList> createState() => PagedListState();
}

class PagedListState extends State<PagedList> {
  final items = <Map>[];
  final _ctl = ScrollController();
  int _page = 0, _pages = 1;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _ctl.addListener(() {
      if (_ctl.position.pixels > _ctl.position.maxScrollExtent - 300) _loadMore();
    });
    _loadMore();
  }

  @override
  void didUpdateWidget(covariant PagedList old) {
    super.didUpdateWidget(old);
    if (old.reloadKey != widget.reloadKey) reload();
  }

  Future<void> reload() async {
    items.clear();
    _page = 0;
    _pages = 1;
    _error = null;
    await _loadMore();
  }

  void prepend(Map item) => setState(() => items.insert(0, item));

  Future<void> _loadMore() async {
    if (_loading || _page >= _pages) return;
    setState(() => _loading = true);
    try {
      final r = await widget.fetch(_page + 1);
      _page = r['page'];
      _pages = r['pages'] ?? 1;
      items.addAll(List<Map>.from(r['data']));
      _error = null;
    } catch (e) {
      _error = '$e';
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty && _loading) return const Center(child: CircularProgressIndicator());
    if (items.isEmpty && _error != null) {
      return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [Text(_error!), TextButton(onPressed: reload, child: const Text('Retry'))]));
    }
    if (items.isEmpty) return Center(child: Text(widget.empty, style: TextStyle(color: Colors.grey.shade600)));
    return RefreshIndicator(
      onRefresh: reload,
      child: ListView.builder(
        controller: _ctl,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(12),
        itemCount: items.length + (_page < _pages ? 1 : 0),
        itemBuilder: (c, i) => i >= items.length
            ? const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator(strokeWidth: 2)))
            : widget.itemBuilder(c, items[i]),
      ),
    );
  }
}
