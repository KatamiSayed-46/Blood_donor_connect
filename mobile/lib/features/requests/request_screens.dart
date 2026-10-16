import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/api.dart';
import '../../core/bd_locations.dart';
import '../../core/location_pickers.dart';
import '../../core/constants.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../chat/chat_screens.dart';
import '../ratings/rating_widget.dart';

/// Bumped whenever a request changes so lists can refresh.
final requestsChanged = ValueNotifier<int>(0);

class RequestsScreen extends StatefulWidget {
  const RequestsScreen({super.key});

  @override
  State<RequestsScreen> createState() => _RequestsScreenState();
}

class _RequestsScreenState extends State<RequestsScreen> {
  int _segment = 0;
  String _group = '';

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: requestsChanged,
      builder: (context, version, _) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<int>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(value: 0, label: Text(context.tr('request.tabOpen'))),
                  ButtonSegment(value: 1, label: Text(context.tr('request.tabForMe'))),
                  ButtonSegment(value: 2, label: Text(context.tr('request.tabMine'))),
                ],
                selected: {_segment},
                onSelectionChanged: (v) => setState(() => _segment = v.first),
              ),
            ),
          ),
          if (_segment == 0)
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  for (final g in ['', ...bloodGroups])
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: ChoiceChip(
                        label: Text(g.isEmpty ? context.tr('common.all') : g),
                        selected: _group == g,
                        onSelected: (_) => setState(() => _group = g),
                      ),
                    ),
                ],
              ),
            ),
          Expanded(
            child: switch (_segment) {
              0 => PagedList(
                key: ValueKey('open-$_group-$version'),
                fetch: (p) async =>
                    Map.from(await Api.instance.get('/requests', query: {'page': p, 'bloodGroup': _group})),
                itemBuilder: (_, r) => RequestCard(r),
                emptyIcon: Icons.water_drop_outlined,
                emptyTitle: context.tr('request.emptyOpen'),
                emptyMessage: context.tr('request.emptyOpenHint'),
              ),
              1 => PagedList(
                key: ValueKey('for-me-$version'),
                fetch: (_) async => {'page': 1, 'pages': 1, 'data': await Api.instance.get('/requests/for-me')},
                itemBuilder: (_, r) => RequestCard(r),
                emptyIcon: Icons.notifications_none_rounded,
                emptyTitle: context.tr('request.emptyForMe'),
                emptyMessage: context.tr('request.emptyForMeHint'),
              ),
              _ => PagedList(
                key: ValueKey('mine-$version'),
                fetch: (p) async => Map.from(await Api.instance.get('/requests/mine', query: {'page': p})),
                itemBuilder: (_, r) => RequestCard(r),
                emptyIcon: Icons.assignment_outlined,
                emptyTitle: context.tr('request.emptyMine'),
                emptyMessage: context.tr('request.emptyMineHint'),
              ),
            },
          ),
        ],
      ),
    );
  }
}

class RequestCard extends StatelessWidget {
  final Map r;
  const RequestCard(this.r, {super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final status = '${r['status']}';
    final closed = closedStatuses.contains(status);
    final deadline = parseServerTime(r['required_at']);
    final soon = deadline != null && deadline.difference(DateTime.now()).inMinutes < 60;
    return SurfaceCard(
      onTap: () => push(context, RequestDetailScreen(id: (r['request_id'] as num).toInt())),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BloodBadge(r['blood_group'], size: 48),
          const Gap(14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${r['hospital']}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                    const Gap(8),
                    UrgencyPill(r['urgency']),
                  ],
                ),
                const Gap(2),
                Text(
                  context.tr('request.summary', {'n': r['units'], 'place': context.districtLabel(r['district'])}),
                  style: context.text.bodyMedium?.copyWith(color: p.muted),
                ),
                const Gap(10),
                Row(
                  children: [
                    Icon(
                      closed ? Icons.flag_outlined : Icons.schedule_rounded,
                      size: 15,
                      color: !closed && soon ? p.danger : p.muted,
                    ),
                    const Gap(4),
                    Expanded(
                      child: Text(
                        closed
                            ? context.statusLabel(status)
                            : '${timeLeft(context, deadline)} · ${context.statusLabel(status)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.bodySmall?.copyWith(
                          color: !closed && soon ? p.danger : p.muted,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
                const Gap(8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    VerifiedPill(r['verification'] == 'verified'),
                    if (r['is_possible_duplicate'] == 1)
                      Pill(context.tr('request.possibleDuplicate'), color: p.warning, icon: Icons.content_copy_rounded),
                  ],
                ),
              ],
            ),
          ),
        ],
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
  final _patient = TextEditingController();
  final _hospital = TextEditingController();
  final _phone = TextEditingController();
  final _details = TextEditingController();
  String _group = 'O+', _district = '', _urgency = 'normal';
  bool _submitted = false;

  @override
  void initState() {
    super.initState();
    // Start with the user's own district from their donor profile, if any.
    Api.instance
        .get('/donors/me')
        .then((d) {
          final district = d is Map ? findDistrict(d['district'] as String?)?.en : null;
          if (mounted && district != null && _district.isEmpty) setState(() => _district = district);
        })
        .catchError((_) {});
  }

  int _units = 1;
  DateTime _when = DateTime.now().add(const Duration(hours: 6));

  @override
  void dispose() {
    for (final c in [_patient, _hospital, _phone, _details]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickWhen() async {
    final now = DateTime.now();
    final day = await showDatePicker(
      context: context,
      initialDate: _when,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 60)),
    );
    if (day == null || !mounted) return;
    final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_when));
    if (time == null || !mounted) return;
    final picked = DateTime(day.year, day.month, day.day, time.hour, time.minute);
    if (picked.isBefore(DateTime.now())) {
      toast(context, context.tr('request.pastTime'), error: true);
      return;
    }
    setState(() => _when = picked);
  }

  Map<String, Object?> get _body => {
    'patient_name': _patient.text.trim(),
    'blood_group': _group,
    'units': _units,
    'hospital': _hospital.text.trim(),
    'district': _district,
    'required_at': toServerTime(_when),
    'urgency': _urgency,
    'details': _details.text.trim(),
    'contact_phone': _phone.text.trim().isEmpty ? null : _phone.text.trim(),
  };

  Future<void> _submit() async {
    setState(() => _submitted = true);
    if (!_form.currentState!.validate()) return;
    if (_district.isEmpty) {
      toast(context, context.tr('location.chooseDistrict'), error: true);
      return;
    }
    if (_when.isBefore(DateTime.now())) {
      toast(context, context.tr('request.pastTime'), error: true);
      return;
    }
    final navigator = Navigator.of(context);
    final check = await Api.instance.post('/requests/check-duplicate', _body);
    if (!mounted) return;
    if (check['possible_duplicate'] == true) {
      final match = Map.from((check['matches'] as List).first as Map);
      final choice = await showDialog<String>(
        context: context,
        builder: (d) => AlertDialog(
          icon: Icon(Icons.content_copy_rounded, color: d.palette.warning),
          title: Text(context.tr('duplicate.title')),
          content: Text(
            context.tr('duplicate.body', {
              'group': match['blood_group'],
              'hospital': match['hospital'],
              'pct': match['similarity'],
            }),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, 'view'), child: Text(context.tr('duplicate.view'))),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(64, 44)),
              onPressed: () => Navigator.pop(d, 'create'),
              child: Text(context.tr('duplicate.create')),
            ),
          ],
        ),
      );
      if (choice == null || !mounted) return;
      if (choice == 'view') {
        navigator.pushReplacement(
          MaterialPageRoute(builder: (_) => RequestDetailScreen(id: (match['request_id'] as num).toInt())),
        );
        return;
      }
    }
    final created = await Api.instance.post('/requests', _body);
    requestsChanged.value++;
    if (!mounted) return;
    toast(context, context.tr(_urgency == 'normal' ? 'request.created' : 'request.createdUrgent'));
    navigator.pushReplacement(
      MaterialPageRoute(builder: (_) => RequestDetailScreen(id: (created['request_id'] as num).toInt())),
    );
  }

  @override
  Widget build(BuildContext context) {
    String? required(String? v) => (v ?? '').trim().isEmpty ? context.tr('validation.required') : null;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('request.new'))),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            SectionTitle(context.tr('request.sectionBlood'), padding: const EdgeInsets.fromLTRB(4, 8, 4, 10)),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _group,
                    decoration: InputDecoration(labelText: context.tr('field.bloodGroup')),
                    items: [for (final g in bloodGroups) DropdownMenuItem(value: g, child: Text(g))],
                    onChanged: (v) => _group = v ?? _group,
                  ),
                ),
                const Gap(12),
                Expanded(
                  child: DropdownButtonFormField<int>(
                    initialValue: _units,
                    decoration: InputDecoration(labelText: context.tr('field.units')),
                    items: [for (var i = 1; i <= 6; i++) DropdownMenuItem(value: i, child: Text(context.digits(i)))],
                    onChanged: (v) => _units = v ?? _units,
                  ),
                ),
              ],
            ),
            const Gap(16),
            Text(context.tr('field.urgency'), style: context.text.labelLarge?.copyWith(color: context.palette.muted)),
            const Gap(8),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<String>(
                showSelectedIcon: false,
                segments: [
                  for (final u in ['normal', 'urgent', 'critical'])
                    ButtonSegment(value: u, label: Text(context.urgencyLabel(u))),
                ],
                selected: {_urgency},
                onSelectionChanged: (v) => setState(() => _urgency = v.first),
              ),
            ),
            if (_urgency != 'normal') ...[
              const Gap(10),
              Notice(icon: Icons.bolt_rounded, color: context.palette.info, text: context.tr('request.chainHint')),
            ],
            SectionTitle(context.tr('request.sectionPatient')),
            TextFormField(
              controller: _patient,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(labelText: context.tr('field.patientName')),
              validator: required,
            ),
            const Gap(12),
            TextFormField(
              controller: _hospital,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                labelText: context.tr('field.hospital'),
                prefixIcon: const Icon(Icons.local_hospital_outlined),
              ),
              validator: required,
            ),
            const Gap(12),
            DistrictField(
              value: _district,
              errorText: _submitted && _district.isEmpty ? context.tr('location.chooseDistrict') : null,
              onChanged: (v) => setState(() => _district = v),
            ),
            SectionTitle(context.tr('request.sectionWhen')),
            PickerField(
              label: context.tr('field.neededBy'),
              value: fmtDateTime(context, _when),
              icon: Icons.event_rounded,
              onTap: _pickWhen,
            ),
            SectionTitle(context.tr('request.sectionContact')),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                labelText: context.tr('field.contactPhone'),
                helperText: context.tr('request.contactHelper'),
                prefixIcon: const Icon(Icons.phone_outlined),
              ),
            ),
            const Gap(12),
            TextFormField(
              controller: _details,
              maxLines: 3,
              decoration: InputDecoration(labelText: context.tr('field.detailsOptional'), alignLabelWithHint: true),
            ),
          ],
        ),
      ),
      bottomNavigationBar: BottomBar(
        child: AsyncButton(label: context.tr('request.submit'), onPressed: _submit),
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
  late final Session _session;
  Map? _r;
  Map? _chain;
  List<Map> _ranked = const [];
  Object? _error;
  String? _donorProgress; // live updates from the donor
  String? _myProgress; // what I (as donor) last sent

  @override
  void initState() {
    super.initState();
    _session = context.read<Session>();
    _session
      ..joinRoom('request', widget.id)
      ..listen('request:status', _onEvent)
      ..listen('chain:update', _onEvent)
      ..listen('squad:update', _onEvent)
      ..listen('donor:progress', _onProgress);
    _load();
  }

  @override
  void dispose() {
    _session
      ..leaveRoom('request', widget.id)
      ..unlisten('request:status', _onEvent)
      ..unlisten('chain:update', _onEvent)
      ..unlisten('squad:update', _onEvent)
      ..unlisten('donor:progress', _onProgress);
    super.dispose();
  }

  void _onEvent(dynamic d) {
    if (d is Map && d['request_id'] == widget.id) _load();
  }

  void _onProgress(dynamic d) {
    if (d is Map && d['request_id'] == widget.id && mounted) setState(() => _donorProgress = '${d['progress']}');
  }

  bool get _mine => _r?['requester_id'] == _session.userId;

  Future<void> _load() async {
    try {
      final d = Map.from(await Api.instance.get('/requests/${widget.id}'));
      Map? chain;
      var ranked = <Map>[];
      if (d['requester_id'] == _session.userId) {
        final open = ['OPEN', 'MATCHING'].contains(d['status']);
        Future<dynamic> optional(bool enabled, Future<dynamic> Function() f) =>
            enabled ? f().catchError((_) => null) : Future.value(null);
        final results = await Future.wait([
          optional(_session.on('emergencyChain'), () => Api.instance.get('/chain/${widget.id}')),
          optional(
            _session.on('matching') && open,
            () => Api.instance.get('/matching/request/${widget.id}', query: {'limit': 5}),
          ),
        ]);
        if (results[0] != null) chain = Map.from(results[0] as Map);
        if (results[1] != null) ranked = List<Map>.from(results[1]['donors'] as List);
      }
      if (!mounted) return;
      setState(() {
        _r = d;
        _chain = chain;
        _ranked = ranked;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _post(String path, {Object? body, String? done}) async {
    await Api.instance.post(path, body);
    requestsChanged.value++;
    if (done != null && mounted) toast(context, context.tr(done));
    await _load();
  }

  void _openChat(int userId, Object? name) =>
      push(context, ChatScreen(userId: userId, name: '$name', requestId: widget.id));

  Future<void> _openSquad() async {
    var squad = await Api.instance.get('/squads/by-request/${widget.id}');
    if (squad == null && _mine) squad = await Api.instance.post('/squads', {'request_id': widget.id});
    if (!mounted) return;
    if (squad == null) {
      toast(context, context.tr('squad.none'));
      return;
    }
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => SquadSheet(squad: Map.from(squad as Map)),
    );
    _load();
  }

  Future<void> _cancel() async {
    final ok = await confirm(
      context,
      title: context.tr('request.cancelTitle'),
      message: context.tr('request.cancelBody'),
      confirmLabel: context.tr('request.cancel'),
      destructive: true,
    );
    if (!ok) return;
    await Api.instance.delete('/requests/${widget.id}');
    requestsChanged.value++;
    await _load();
  }

  Future<void> _report() async {
    final reason = await promptText(
      context,
      title: context.tr('report.title'),
      hint: context.tr('report.hint'),
      confirmLabel: context.tr('report.send'),
    );
    if (reason == null || reason.isEmpty) return;
    await Api.instance.post('/community/report', {'target_type': 'request', 'target_id': widget.id, 'reason': reason});
    if (mounted) toast(context, context.tr('report.thanks'));
  }

  Future<void> _setProgress(String progress) async {
    await Api.instance.post('/requests/${widget.id}/donor-progress', {'progress': progress});
    if (!mounted) return;
    setState(() => _myProgress = progress);
    toast(context, context.tr('request.requesterNotified'));
  }

  @override
  Widget build(BuildContext context) {
    final r = _r;
    if (r == null) {
      return Scaffold(
        appBar: AppBar(),
        body: _error == null
            ? const StateView.loading()
            : StateView(
                icon: Icons.cloud_off_rounded,
                title: context.tr('error.loadFailed'),
                message: errorText(context, _error!),
                actionLabel: context.tr('common.retry'),
                onAction: _load,
              ),
      );
    }

    final p = context.palette;
    final status = '${r['status']}';
    final closed = closedStatuses.contains(status);
    final deadline = parseServerTime(r['required_at']);
    final accepted = List<Map>.from(r['accepted_donors'] as List? ?? const []);
    final iAccepted = accepted.any((a) => a['user_id'] == _session.userId);
    final units = (r['units'] as num).toInt();
    final secured = (r['units_secured'] as num?)?.toInt() ?? 0;
    final details = '${r['details'] ?? ''}'.trim();
    final groups = List<Map>.from(_chain?['groups'] as List? ?? const []);

    final menu = <PopupMenuEntry<String>>[
      if (_session.on('squads') && !closed) PopupMenuItem(value: 'squad', child: Text(context.tr('squad.title'))),
      if (_mine && !closed) PopupMenuItem(value: 'cancel', child: Text(context.tr('request.cancel'))),
      if (!_mine && _session.on('community')) PopupMenuItem(value: 'report', child: Text(context.tr('report.title'))),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('request.title', {'group': r['blood_group']})),
        actions: [
          if (menu.isNotEmpty)
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert_rounded),
              itemBuilder: (_) => menu,
              onSelected: (v) => guard(context, switch (v) {
                'squad' => _openSquad,
                'cancel' => _cancel,
                _ => _report,
              }),
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            if (!closed && deadline != null)
              Countdown(deadline: deadline)
            else if (closed)
              Notice(
                icon: status == 'CANCELLED' ? Icons.cancel_outlined : Icons.check_circle_outline_rounded,
                color: status == 'CANCELLED' ? p.muted : p.success,
                text: context.statusLabel(status),
              ),
            const Gap(20),
            Row(
              children: [
                BloodBadge(r['blood_group'], size: 56),
                const Gap(14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${r['hospital']}', style: context.text.titleLarge),
                      const Gap(2),
                      Text(
                        context.districtLabel(r['district']),
                        style: context.text.bodyMedium?.copyWith(color: p.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const Gap(12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                UrgencyPill(r['urgency']),
                VerifiedPill(r['verification'] == 'verified'),
                if (r['is_possible_duplicate'] == 1)
                  Pill(context.tr('request.possibleDuplicate'), color: p.warning, icon: Icons.content_copy_rounded),
              ],
            ),
            const Gap(16),
            SurfaceCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(context.tr('request.unitsSecured'), style: TextStyle(color: p.muted)),
                      ),
                      Text(
                        context.tr('request.unitsOf', {'a': secured, 'b': units}),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                  const Gap(10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(value: units == 0 ? 0 : (secured / units).clamp(0, 1), minHeight: 8),
                  ),
                ],
              ),
            ),
            const Gap(12),
            SurfaceCard(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Column(
                children: [
                  InfoRow(
                    icon: Icons.person_outline_rounded,
                    label: context.tr('field.patient'),
                    value: '${r['patient_name']}',
                  ),
                  InfoRow(
                    icon: Icons.event_rounded,
                    label: context.tr('field.neededBy'),
                    value: fmtDateTime(context, r['required_at']),
                  ),
                  InfoRow(
                    icon: Icons.flag_outlined,
                    label: context.tr('field.status'),
                    value: context.statusLabel(status),
                  ),
                  InfoRow(
                    icon: Icons.account_circle_outlined,
                    label: context.tr('field.requestedBy'),
                    value: '${r['requester_name']}',
                  ),
                  if (r['contact_phone'] != null)
                    InfoRow(
                      icon: Icons.phone_outlined,
                      label: context.tr('field.contact'),
                      value: '${r['contact_phone']}',
                      trailing: Icon(Icons.call_rounded, color: p.success),
                      onTap: () => launchUrl(Uri.parse('tel:${r['contact_phone']}')),
                    ),
                  if (details.isNotEmpty)
                    InfoRow(icon: Icons.notes_rounded, label: context.tr('field.details'), value: details),
                ],
              ),
            ),
            if (r['latitude'] != null) ...[
              const Gap(12),
              OutlinedButton.icon(
                icon: const Icon(Icons.map_outlined),
                label: Text(context.tr('request.openMap')),
                onPressed: () => launchUrl(
                  Uri.parse('https://www.google.com/maps/search/?api=1&query=${r['latitude']},${r['longitude']}'),
                  mode: LaunchMode.externalApplication,
                ),
              ),
            ],
            if (_donorProgress != null) ...[
              const Gap(12),
              Notice(
                icon: Icons.directions_run_rounded,
                color: p.success,
                text: context.tr('request.donorProgress', {'p': context.tr('progress.$_donorProgress')}),
              ),
            ],
            if (accepted.isNotEmpty) ...[
              SectionTitle(context.tr('request.acceptedDonors')),
              SurfaceCard(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  children: [
                    for (final a in accepted)
                      ListTile(
                        leading: BloodBadge(a['blood_group'], size: 40),
                        title: Text('${a['name']}', style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: a['eta_minutes'] == null
                            ? null
                            : Text(context.tr('match.minutesAway', {'m': a['eta_minutes']})),
                        trailing: _mine && _session.on('chat')
                            ? IconButton(
                                tooltip: context.tr('chat.message'),
                                icon: const Icon(Icons.chat_bubble_outline_rounded),
                                onPressed: () => _openChat((a['user_id'] as num).toInt(), a['name']),
                              )
                            : null,
                      ),
                  ],
                ),
              ),
            ],
            if (_mine && groups.isNotEmpty) ...[
              SectionTitle(context.tr('chain.title')),
              SurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final g in groups) _ChainRow(g),
                    if (_chain?['running'] == true)
                      Text(
                        context.tr('chain.nextHint', {'m': ((_chain?['wait_seconds'] as num? ?? 600) / 60).round()}),
                        style: context.text.bodySmall?.copyWith(color: p.muted),
                      ),
                  ],
                ),
              ),
            ],
            if (_mine && _ranked.isNotEmpty) ...[
              SectionTitle(context.tr('match.title')),
              SurfaceCard(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  children: [
                    for (final k in _ranked)
                      ListTile(
                        leading: BloodBadge(k['blood_group'], size: 40),
                        title: Text('${k['name']}', style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text(
                          k['eta_minutes'] == null
                              ? context.tr('match.noLocation')
                              : context.tr('match.eta', {'m': k['eta_minutes'], 'km': k['distance_km']}),
                        ),
                        trailing: Text(
                          '${context.digits(k['score'])}%',
                          style: TextStyle(fontWeight: FontWeight.w800, color: context.colors.primary, fontSize: 16),
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
                child: Text(context.tr('match.note'), style: context.text.bodySmall?.copyWith(color: p.muted)),
              ),
            ],
            if (!_mine && iAccepted && !closed) ...[
              SectionTitle(context.tr('request.updateRequester')),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final step in ['preparing', 'on_the_way', 'arrived'])
                    ChoiceChip(
                      label: Text(context.tr('progress.$step')),
                      selected: _myProgress == step,
                      onSelected: (_) => guard(context, () => _setProgress(step)),
                    ),
                ],
              ),
            ],
            if (_mine && status == 'REQUEST_COMPLETED' && accepted.isNotEmpty && _session.on('ratings')) ...[
              SectionTitle(context.tr('rating.rateDonor')),
              SurfaceCard(
                child: RatingWidget(targetType: 'donor', targetId: (accepted.first['user_id'] as num).toInt()),
              ),
            ],
            if (!_mine && !closed && !iAccepted) ...[
              const Gap(20),
              Text(
                context.tr('request.cantDonateHint'),
                textAlign: TextAlign.center,
                style: context.text.bodySmall?.copyWith(color: p.muted),
              ),
            ],
          ],
        ),
      ),
      bottomNavigationBar: closed ? null : _actions(r, status, iAccepted),
    );
  }

  Widget? _actions(Map r, String status, bool iAccepted) {
    if (_mine) {
      const next = {
        'DONOR_ACCEPTED': 'DONOR_ON_WAY',
        'DONOR_ON_WAY': 'DONATION_COMPLETED',
        'DONATION_COMPLETED': 'REQUEST_COMPLETED',
      };
      final to = next[status];
      if (to != null) {
        return BottomBar(
          child: AsyncButton(
            label: context.tr('next.$to'),
            onPressed: () => _post('/requests/${widget.id}/status', body: {'status': to}, done: 'common.updated'),
          ),
        );
      }
      final groups = _chain?['groups'] as List?;
      final chainIdle =
          _session.on('emergencyChain') &&
          ['OPEN', 'MATCHING'].contains(status) &&
          _chain?['running'] != true &&
          (groups == null || groups.isEmpty);
      if (chainIdle) {
        return BottomBar(
          child: AsyncButton(
            icon: Icons.bolt_rounded,
            label: context.tr('chain.start'),
            onPressed: () => _post('/chain/${widget.id}/start', done: 'chain.started'),
          ),
        );
      }
      return null;
    }
    if (iAccepted) {
      if (!_session.on('chat')) return null;
      return BottomBar(
        child: AsyncButton(
          outlined: true,
          icon: Icons.chat_bubble_outline_rounded,
          label: context.tr('request.messageRequester'),
          onPressed: () async => _openChat((r['requester_id'] as num).toInt(), r['requester_name']),
        ),
      );
    }
    return BottomBar(
      child: Row(
        children: [
          Expanded(
            child: AsyncButton(
              outlined: true,
              label: context.tr('request.cantDonate'),
              onPressed: () => _post('/requests/${widget.id}/decline', done: 'request.responseSaved'),
            ),
          ),
          const Gap(12),
          Expanded(
            child: AsyncButton(
              icon: Icons.favorite_rounded,
              label: context.tr('request.canDonate'),
              onPressed: () => _post('/requests/${widget.id}/accept', done: 'request.thanks'),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChainRow extends StatelessWidget {
  final Map g;
  const _ChainRow(this.g);

  @override
  Widget build(BuildContext context) {
    final accepted = (g['accepted'] as num?)?.toInt() ?? 0;
    final color = accepted > 0 ? context.palette.success : context.colors.primary;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: color.withValues(alpha: .12), borderRadius: BorderRadius.circular(10)),
            child: Text(
              '${g['group']}',
              style: TextStyle(color: color, fontWeight: FontWeight.w800),
            ),
          ),
          const Gap(12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.tr('chain.notified', {'n': g['notified']}),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                Text(
                  context.tr('chain.stats', {'a': accepted, 'p': g['pending'] ?? 0, 's': g['skipped'] ?? 0}),
                  style: context.text.bodySmall?.copyWith(color: context.palette.muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class SquadSheet extends StatefulWidget {
  final Map squad;
  const SquadSheet({super.key, required this.squad});

  @override
  State<SquadSheet> createState() => _SquadSheetState();
}

class _SquadSheetState extends State<SquadSheet> {
  late Map _squad = widget.squad;

  @override
  Widget build(BuildContext context) {
    final session = context.read<Session>();
    final members = List<Map>.from(_squad['members'] as List? ?? const []);
    final joined = members.any((m) => m['user_id'] == session.userId);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${_squad['name']}', style: context.text.titleLarge),
            const Gap(4),
            Text(context.tr('squad.subtitle'), style: context.text.bodyMedium?.copyWith(color: context.palette.muted)),
            const Gap(20),
            Row(
              children: [
                Expanded(
                  child: StatTile(value: context.digits(_squad['donors_joined']), label: context.tr('squad.donors')),
                ),
                Expanded(
                  child: StatTile(value: context.digits(_squad['units_secured']), label: context.tr('squad.secured')),
                ),
                Expanded(
                  child: StatTile(
                    value: context.digits(_squad['units_remaining']),
                    label: context.tr('squad.remaining'),
                  ),
                ),
              ],
            ),
            const Gap(16),
            const Divider(),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 240),
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final m in members)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Avatar(m['name'], size: 36),
                      title: Text('${m['name']}'),
                      trailing: Pill(context.tr('squad.role.${m['role']}'), color: context.palette.muted),
                    ),
                ],
              ),
            ),
            if (!joined) ...[
              const Gap(12),
              AsyncButton(
                label: context.tr('squad.join'),
                onPressed: () async {
                  final r = await Api.instance.post('/squads/${_squad['squad_id']}/join', {'role': 'donor'});
                  if (mounted) setState(() => _squad = Map.from(r as Map));
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}
