import 'dart:ui' show FontFeature;
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/api.dart';
import '../../core/session.dart';
import '../../core/ui.dart';
import '../chat/chat_screens.dart';
import '../ratings/rating_widget.dart';

class RequestsScreen extends StatefulWidget {
  const RequestsScreen({super.key});
  @override
  State<RequestsScreen> createState() => _RequestsScreenState();
}

class _RequestsScreenState extends State<RequestsScreen> with SingleTickerProviderStateMixin {
  late final TabController _tc = TabController(length: 3, vsync: this);
  String? _group;

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      TabBar(controller: _tc, tabs: const [Tab(text: 'All open'), Tab(text: 'For me'), Tab(text: 'My requests')]),
      Expanded(
        child: TabBarView(controller: _tc, children: [
          Column(children: [
            SizedBox(
              height: 48,
              child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 8), children: [
                for (final g in [null, ...bloodGroups])
                  Padding(
                    padding: const EdgeInsets.all(4),
                    child: ChoiceChip(label: Text(g ?? 'All'), selected: _group == g, onSelected: (_) => setState(() => _group = g)),
                  ),
              ]),
            ),
            Expanded(
              child: PagedList(
                reloadKey: _group,
                fetch: (p) async => Map.from(await Api.instance.get('/requests', query: {'page': p, 'bloodGroup': _group})),
                itemBuilder: (c, r) => RequestCard(r),
                empty: 'No open requests',
              ),
            ),
          ]),
          const _ForMe(),
          PagedList(fetch: (p) async => Map.from(await Api.instance.get('/requests/mine', query: {'page': p})), itemBuilder: (c, r) => RequestCard(r), empty: "You haven't made any requests"),
        ]),
      ),
    ]);
  }
}

class _ForMe extends StatelessWidget {
  const _ForMe();
  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: Api.instance.get('/requests/for-me'),
        builder: (c, snap) {
          if (!snap.hasData) return Center(child: snap.hasError ? Text('${snap.error}') : const CircularProgressIndicator());
          final list = List<Map>.from(snap.data as List);
          if (list.isEmpty) return const Center(child: Text('No requests assigned to you'));
          return ListView(padding: const EdgeInsets.all(12), children: [for (final r in list) RequestCard(r)]);
        },
      );
}

class RequestCard extends StatelessWidget {
  final Map r;
  const RequestCard(this.r, {super.key});
  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => RequestDetailScreen(id: r['request_id']))),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            BloodBadge(r['blood_group'], size: 52),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [Expanded(child: Text(r['hospital'], style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16))), UrgencyChip(r['urgency'])]),
                const SizedBox(height: 2),
                Text('${r['units']} unit(s) • ${r['district']} • ${r['patient_name']}'),
                const SizedBox(height: 2),
                Text('Needed by ${fmtDate(r['required_at'])}', style: TextStyle(color: Colors.grey.shade700, fontSize: 12)),
                const SizedBox(height: 6),
                Wrap(spacing: 10, children: [
                  VerifiedChip(r['verification'] == 'verified'),
                  if (r['is_possible_duplicate'] == 1) const Text('⚠️ Possible duplicate', style: TextStyle(fontSize: 12)),
                  Text(r['status'].toString().replaceAll('_', ' '), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                ]),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

class CreateRequestScreen extends StatefulWidget {
  const CreateRequestScreen({super.key});
  @override
  State<CreateRequestScreen> createState() => _CreateRequestScreenState();
}

class _CreateRequestScreenState extends State<CreateRequestScreen> {
  final _form = GlobalKey<FormState>();
  final _patient = TextEditingController(), _hospital = TextEditingController(), _phone = TextEditingController(), _details = TextEditingController();
  String _group = 'O+', _district = 'Chittagong', _urgency = 'normal';
  int _units = 1;
  DateTime _when = DateTime.now().add(const Duration(hours: 6));
  bool _busy = false;

  Future<void> _pick() async {
    final d = await showDatePicker(context: context, initialDate: _when, firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 60)));
    if (d == null || !mounted) return;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_when));
    if (t == null) return;
    setState(() => _when = DateTime(d.year, d.month, d.day, t.hour, t.minute));
  }

  Map<String, dynamic> get _body => {
        'patient_name': _patient.text.trim(),
        'blood_group': _group,
        'units': _units,
        'hospital': _hospital.text.trim(),
        'district': _district,
        'required_at': _when.toUtc().toIso8601String().substring(0, 19).replaceFirst('T', ' '),
        'urgency': _urgency,
        'details': _details.text.trim(),
        'contact_phone': _phone.text.trim().isEmpty ? null : _phone.text.trim(),
      };

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      final chk = await Api.instance.post('/requests/check-duplicate', _body);
      if (chk['possible_duplicate'] == true && mounted) {
        final m = chk['matches'][0];
        final go = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: const Text('⚠️ Possible duplicate request'),
            content: Text('A similar request for ${m['blood_group']} at ${m['hospital']} was created recently (${m['similarity']}% similar). Create anyway?'),
            actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('View existing')), FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Create anyway'))],
          ),
        );
        if (go != true) {
          if (mounted) {
            Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => RequestDetailScreen(id: m['request_id'])));
          }
          setState(() => _busy = false);
          return;
        }
      }
      final r = await Api.instance.post('/requests', _body);
      if (!mounted) return;
      toast(context, _urgency == 'normal' ? 'Request created' : 'Request created. Contacting best donors now');
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => RequestDetailScreen(id: r['request_id'])));
    } catch (e) {
      if (mounted) toast(context, '$e', error: true);
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Request blood')),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Row(children: [
            Expanded(child: DropdownButtonFormField<String>(value: _group, decoration: const InputDecoration(labelText: 'Blood group'), items: [for (final g in bloodGroups) DropdownMenuItem(value: g, child: Text(g))], onChanged: (v) => setState(() => _group = v!))),
            const SizedBox(width: 12),
            Expanded(child: DropdownButtonFormField<int>(value: _units, decoration: const InputDecoration(labelText: 'Units'), items: [for (var i = 1; i <= 6; i++) DropdownMenuItem(value: i, child: Text('$i'))], onChanged: (v) => setState(() => _units = v!))),
          ]),
          const SizedBox(height: 12),
          TextFormField(controller: _patient, decoration: const InputDecoration(labelText: 'Patient name'), validator: (v) => (v ?? '').trim().isEmpty ? 'Required' : null),
          const SizedBox(height: 12),
          TextFormField(controller: _hospital, decoration: const InputDecoration(labelText: 'Hospital', prefixIcon: Icon(Icons.local_hospital_outlined)), validator: (v) => (v ?? '').trim().isEmpty ? 'Required' : null),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(value: _district, decoration: const InputDecoration(labelText: 'District'), items: [for (final d in districts) DropdownMenuItem(value: d, child: Text(d))], onChanged: (v) => setState(() => _district = v!)),
          const SizedBox(height: 12),
          InkWell(
            onTap: _pick,
            child: InputDecorator(decoration: const InputDecoration(labelText: 'Needed by', prefixIcon: Icon(Icons.event)), child: Text(fmtDate(_when.toIso8601String()))),
          ),
          const SizedBox(height: 12),
          const Text('Urgency'),
          const SizedBox(height: 6),
          SegmentedButton<String>(
            segments: const [ButtonSegment(value: 'normal', label: Text('Normal')), ButtonSegment(value: 'urgent', label: Text('Urgent')), ButtonSegment(value: 'critical', label: Text('Critical'))],
            selected: {_urgency},
            onSelectionChanged: (v) => setState(() => _urgency = v.first),
          ),
          if (_urgency != 'normal') Padding(padding: const EdgeInsets.only(top: 6), child: Text('Urgent requests start the Emergency Donor Chain automatically.', style: TextStyle(color: Colors.grey.shade600, fontSize: 12))),
          const SizedBox(height: 12),
          TextFormField(controller: _phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Hospital / contact phone (helps verification)', prefixIcon: Icon(Icons.phone_outlined))),
          const SizedBox(height: 12),
          TextFormField(controller: _details, maxLines: 3, decoration: const InputDecoration(labelText: 'Details (optional)')),
          const SizedBox(height: 20),
          FilledButton(onPressed: _busy ? null : _submit, child: _busy ? const CircularProgressIndicator(color: Colors.white) : const Text('Submit request')),
        ]),
      ),
    );
  }
}

class RequestDetailScreen extends StatefulWidget {
  final int id;
  const RequestDetailScreen({super.key, required this.id});
  @override
  State<RequestDetailScreen> createState() => _RequestDetailScreenState();
}

class _RequestDetailScreenState extends State<RequestDetailScreen> {
  Map? r;
  Map? chain;
  List<Map> ranked = [];
  String? error;
  Timer? _tick;
  int _secs = 0;
  String? _progress;

  @override
  void initState() {
    super.initState();
    _load();
    final sock = context.read<Session>().socket;
    sock?.emit('request:join', widget.id);
    sock?.on('request:status', _onUpdate);
    sock?.on('chain:update', _onUpdate);
    sock?.on('donor:progress', (d) {
      if (d['request_id'] == widget.id && mounted) setState(() => _progress = d['progress']);
    });
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _secs > 0) setState(() => _secs--);
    });
  }

  void _onUpdate(dynamic d) {
    if (d is Map && d['request_id'] == widget.id) _load();
  }

  @override
  void dispose() {
    _tick?.cancel();
    final sock = context.read<Session>().socket;
    sock?.emit('request:leave', widget.id);
    sock?.off('request:status', _onUpdate);
    sock?.off('chain:update', _onUpdate);
    super.dispose();
  }

  bool get _mine => r?['requester_id'] == context.read<Session>().userId;

  Future<void> _load() async {
    final s = context.read<Session>();
    try {
      final d = Map.from(await Api.instance.get('/requests/${widget.id}'));
      Map? c;
      var rk = <Map>[];
      if (d['requester_id'] == s.userId) {
        if (s.on('emergencyChain')) c = Map.from(await Api.instance.get('/chain/${widget.id}'));
        if (s.on('matching') && ['OPEN', 'MATCHING'].contains(d['status'])) {
          rk = List<Map>.from((await Api.instance.get('/matching/request/${widget.id}', query: {'limit': 5}))['donors']);
        }
      }
      if (mounted) {
        setState(() {
          r = d;
          chain = c;
          ranked = rk;
          _secs = d['seconds_remaining'];
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    }
  }

  Future<void> _act(Future<dynamic> Function() f, String ok) async {
    try {
      await f();
      if (mounted) toast(context, ok);
      _load();
    } catch (e) {
      if (mounted) toast(context, '$e', error: true);
    }
  }

  String _countdown() {
    final h = _secs ~/ 3600, m = (_secs % 3600) ~/ 60, s = _secs % 60;
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    if (r == null) return Scaffold(appBar: AppBar(), body: Center(child: error != null ? Text(error!) : const CircularProgressIndicator()));
    final d = r!;
    final s = context.watch<Session>();
    final closed = ['CANCELLED', 'REQUEST_COMPLETED', 'DONATION_COMPLETED'].contains(d['status']);
    final critical = _secs > 0 && _secs <= 1800 && !closed;
    final accepted = List<Map>.from(d['accepted_donors']);
    final iAccepted = accepted.any((a) => a['user_id'] == s.userId);
    return Scaffold(
      appBar: AppBar(title: Text('${d['blood_group']} request')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (!closed)
          Card(
            color: critical ? Colors.red.shade50 : null,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(children: [
                Text('${d['blood_group']} BLOOD NEEDED', style: const TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1)),
                const SizedBox(height: 4),
                Text(_secs > 0 ? _countdown() : 'Deadline passed', style: TextStyle(fontSize: 38, fontWeight: FontWeight.w800, color: critical ? Colors.red.shade700 : brand, fontFeatures: const [FontFeature.tabularFigures()])),
                if (critical) Text('Critical: ${_secs ~/ 60} minutes remaining', style: TextStyle(color: Colors.red.shade700, fontWeight: FontWeight.w600)),
              ]),
            ),
          ),
        const SizedBox(height: 8),
        Row(children: [BloodBadge(d['blood_group'], size: 56), const SizedBox(width: 12), Expanded(child: Text(d['hospital'], style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800))), UrgencyChip(d['urgency'])]),
        const SizedBox(height: 10),
        VerifiedChip(d['verification'] == 'verified'),
        if (d['is_possible_duplicate'] == 1) const Padding(padding: EdgeInsets.only(top: 4), child: Text('⚠️ Possible duplicate request')),
        const Divider(height: 28),
        _row(Icons.person_outline, 'Patient', d['patient_name']),
        _row(Icons.water_drop_outlined, 'Units', '${d['units_secured']} secured of ${d['units']}'),
        _row(Icons.place_outlined, 'District', d['district']),
        _row(Icons.event, 'Needed by', fmtDate(d['required_at'])),
        _row(Icons.flag_outlined, 'Status', d['status'].toString().replaceAll('_', ' ')),
        _row(Icons.account_circle_outlined, 'Requested by', d['requester_name']),
        if ((d['details'] ?? '').toString().isNotEmpty) _row(Icons.notes, 'Details', d['details']),
        if (d['contact_phone'] != null)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.phone_outlined),
            title: Text('${d['contact_phone']}'),
            trailing: const Icon(Icons.call, color: Colors.green),
            onTap: () => launchUrl(Uri.parse('tel:${d['contact_phone']}')),
          ),
        if (d['latitude'] != null)
          OutlinedButton.icon(
            onPressed: () => launchUrl(Uri.parse('https://www.google.com/maps/search/?api=1&query=${d['latitude']},${d['longitude']}'), mode: LaunchMode.externalApplication),
            icon: const Icon(Icons.map_outlined),
            label: const Text('Open hospital location'),
          ),
        if (_progress != null) Card(child: ListTile(leading: const Icon(Icons.directions_walk, color: Colors.green), title: Text('Donor update: ${_progress!.replaceAll('_', ' ')}'))),
        if (accepted.isNotEmpty) ...[
          const Divider(height: 28),
          const Text('Donors who accepted', style: TextStyle(fontWeight: FontWeight.w700)),
          for (final a in accepted)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: BloodBadge(a['blood_group'], size: 40),
              title: Text(a['name']),
              subtitle: a['eta_minutes'] != null ? Text('~${a['eta_minutes']} min away') : null,
              trailing: _mine && s.on('chat') ? IconButton(icon: const Icon(Icons.chat_bubble_outline), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ChatScreen(userId: a['user_id'], name: a['name'], requestId: widget.id)))) : null,
            ),
        ],
        if (_mine && chain != null && (chain!['groups'] as List).isNotEmpty) ...[
          const Divider(height: 28),
          const Text('Emergency Donor Chain', style: TextStyle(fontWeight: FontWeight.w700)),
          for (final g in chain!['groups'])
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(backgroundColor: brand, child: Text(g['group'], style: const TextStyle(color: Colors.white))),
              title: Text('${g['notified']} donor(s) notified'),
              subtitle: Text('${g['accepted'] ?? 0} accepted • ${g['pending'] ?? 0} waiting • ${g['skipped'] ?? 0} skipped'),
            ),
          if (chain!['running'] == true) Text('Next group is contacted automatically if nobody responds in ${(chain!['wait_seconds'] / 60).round()} min.', style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
        ],
        if (_mine && ranked.isNotEmpty) ...[
          const Divider(height: 28),
          const Text('Best matches (by travel time & availability)', style: TextStyle(fontWeight: FontWeight.w700)),
          for (final k in ranked)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: BloodBadge(k['blood_group'], size: 40),
              title: Text(k['name']),
              subtitle: Text('${k['eta_minutes'] ?? '?'} min • ${k['distance_km'] ?? '?'} km'),
              trailing: Text('${k['score']}%', style: const TextStyle(fontWeight: FontWeight.w800, color: brand, fontSize: 16)),
            ),
          Text('Ranked by logistics only, not medical suitability.', style: TextStyle(color: Colors.grey.shade600, fontSize: 11)),
        ],
        const SizedBox(height: 16),
        if (_mine && !closed) ..._requesterActions(d, s),
        if (!_mine && !closed) ..._donorActions(d, s, iAccepted),
        if (!_mine && s.on('community')) TextButton.icon(onPressed: () => _report(d), icon: const Icon(Icons.flag_outlined), label: const Text('Report this request')),
        if (_mine && d['status'] == 'REQUEST_COMPLETED' && accepted.isNotEmpty && s.on('ratings')) ...[
          const Divider(height: 28),
          const Text('Rate your donor', style: TextStyle(fontWeight: FontWeight.w700)),
          RatingWidget(targetType: 'donor', targetId: accepted.first['user_id']),
        ],
      ]),
    );
  }

  Widget _row(IconData i, String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(i, size: 20, color: Colors.grey.shade600), const SizedBox(width: 10), SizedBox(width: 96, child: Text(k, style: TextStyle(color: Colors.grey.shade600))), Expanded(child: Text(v))]),
      );

  List<Widget> _requesterActions(Map d, Session s) {
    final st = d['status'] as String;
    final next = {'DONOR_ACCEPTED': ['DONOR_ON_WAY', 'Donor is on the way'], 'DONOR_ON_WAY': ['DONATION_COMPLETED', 'Donation completed'], 'DONATION_COMPLETED': ['REQUEST_COMPLETED', 'Close request']}[st];
    return [
      if (s.on('emergencyChain') && ['OPEN', 'MATCHING'].contains(st) && chain?['running'] != true && (chain?['groups'] as List?)?.isEmpty != false)
        FilledButton.icon(onPressed: () => _act(() => Api.instance.post('/chain/${widget.id}/start'), 'Contacting donors'), icon: const Icon(Icons.bolt), label: const Text('Start Emergency Donor Chain')),
      if (next != null) ...[
        const SizedBox(height: 8),
        FilledButton(onPressed: () => _act(() => Api.instance.post('/requests/${widget.id}/status', {'status': next[0]}), 'Updated'), child: Text(next[1])),
      ],
      if (s.on('squads')) ...[const SizedBox(height: 8), OutlinedButton.icon(onPressed: _squad, icon: const Icon(Icons.groups_outlined), label: const Text('Emergency Squad'))],
      const SizedBox(height: 8),
      OutlinedButton(onPressed: () => _act(() => Api.instance.delete('/requests/${widget.id}'), 'Request cancelled'), child: const Text('Cancel request')),
    ];
  }

  List<Widget> _donorActions(Map d, Session s, bool iAccepted) {
    if (iAccepted) {
      return [
        const Text('You accepted this request. Update the requester:', style: TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, children: [
          for (final p in ['preparing', 'on_the_way', 'arrived'])
            ActionChip(label: Text(p.replaceAll('_', ' ')), onPressed: () => _act(() => Api.instance.post('/requests/${widget.id}/donor-progress', {'progress': p}), 'Requester notified')),
        ]),
        if (s.on('chat')) TextButton.icon(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ChatScreen(userId: d['requester_id'], name: d['requester_name'], requestId: widget.id))), icon: const Icon(Icons.chat_bubble_outline), label: const Text('Message requester')),
      ];
    }
    return [
      FilledButton.icon(onPressed: () => _act(() => Api.instance.post('/requests/${widget.id}/accept'), 'Thank you! The requester has been notified'), icon: const Icon(Icons.favorite), label: const Text("I can donate")),
      const SizedBox(height: 8),
      OutlinedButton(onPressed: () => _act(() => Api.instance.post('/requests/${widget.id}/decline'), 'Response recorded'), child: const Text("Can't donate")),
      if (s.on('squads')) TextButton.icon(onPressed: _squad, icon: const Icon(Icons.groups_outlined), label: const Text('Join / view squad')),
      if (s.on('chat')) TextButton.icon(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ChatScreen(userId: d['requester_id'], name: d['requester_name'], requestId: widget.id))), icon: const Icon(Icons.chat_bubble_outline), label: const Text('Message requester')),
      Text("Can't donate? You can still help: share this request.", style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
    ];
  }

  Future<void> _squad() async {
    try {
      var sq = await Api.instance.get('/squads/by-request/${widget.id}');
      if (sq == null && _mine) sq = await Api.instance.post('/squads', {'request_id': widget.id});
      if (sq == null) {
        if (mounted) toast(context, 'No squad yet for this request');
        return;
      }
      if (!mounted) return;
      await showModalBottomSheet(context: context, builder: (_) => SquadSheet(squad: Map.from(sq), mine: _mine));
      _load();
    } catch (e) {
      if (mounted) toast(context, '$e', error: true);
    }
  }

  Future<void> _report(Map d) async {
    final reason = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Report request'),
        content: TextField(controller: reason, decoration: const InputDecoration(hintText: 'Why is this suspicious?')),
        actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Report'))],
      ),
    );
    if (ok == true && reason.text.trim().isNotEmpty) {
      await _act(() => Api.instance.post('/community/report', {'target_type': 'request', 'target_id': widget.id, 'reason': reason.text}), 'Thanks, our team will review it');
    }
  }
}

class SquadSheet extends StatefulWidget {
  final Map squad;
  final bool mine;
  const SquadSheet({super.key, required this.squad, required this.mine});
  @override
  State<SquadSheet> createState() => _SquadSheetState();
}

class _SquadSheetState extends State<SquadSheet> {
  late Map sq = widget.squad;
  bool get _in => (sq['members'] as List).any((m) => m['user_id'] == context.read<Session>().userId);

  @override
  Widget build(BuildContext context) {
    final members = List<Map>.from(sq['members']);
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(sq['name'], style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        Text('👤 ${sq['donors_joined']} donors joined   🩸 ${sq['units_secured']} units secured   ⏳ ${sq['units_remaining']} remaining'),
        const Divider(height: 24),
        for (final m in members) ListTile(dense: true, leading: const Icon(Icons.person_outline), title: Text(m['name']), trailing: Text(m['role'])),
        const SizedBox(height: 8),
        if (!_in)
          FilledButton(
            onPressed: () async {
              final r = await Api.instance.post('/squads/${sq['squad_id']}/join', {'role': 'donor'});
              setState(() => sq = Map.from(r));
            },
            child: const Text('Join squad'),
          ),
      ]),
    );
  }
}
