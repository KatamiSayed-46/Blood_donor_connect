import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/api.dart';
import '../../core/bd_locations.dart';
import '../../core/location_pickers.dart';
import '../../core/constants.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/location.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../chat/chat_screens.dart';
import '../ratings/rating_widget.dart';

class DonorSearchScreen extends StatefulWidget {
  const DonorSearchScreen({super.key});

  @override
  State<DonorSearchScreen> createState() => _DonorSearchScreenState();
}

class _DonorSearchScreenState extends State<DonorSearchScreen> {
  String _group = '', _district = '', _area = '';
  bool _availableOnly = true;
  bool _showMap = false;
  Position? _position;
  double _km = 10;
  int _version = 0;

  void _apply(VoidCallback change) => setState(() {
    change();
    _version++;
  });

  Future<void> _pickGroup() async {
    final v = await pickOption(
      context,
      title: context.tr('field.bloodGroup'),
      selected: _group,
      options: [('', context.tr('common.any')), for (final g in bloodGroups) (g, g)],
    );
    if (v != null) _apply(() => _group = v);
  }

  Future<void> _pickDistrict() async {
    final v = await pickDistrict(context, selected: _district, allowAny: true);
    if (v != null) {
      _apply(() {
        if (v != _district) _area = '';
        _district = v;
      });
    }
  }

  Future<void> _pickArea() async {
    final v = await pickArea(context, district: _district, selected: _area);
    if (v != null) _apply(() => _area = v);
  }

  Future<void> _nearMe() async {
    if (_position == null) {
      final pos = await currentPosition(context);
      if (pos != null && mounted) _apply(() => _position = pos);
      return;
    }
    final km = await showModalBottomSheet<double>(
      context: context,
      builder: (_) => _DistanceSheet(initial: _km),
    );
    if (km != null) _apply(() => _km = km);
  }

  Future<void> _toggleMap() async {
    if (!_showMap && _position == null) {
      final pos = await currentPosition(context);
      if (pos == null || !mounted) return;
      setState(() {
        _position = pos;
        _showMap = true;
        _version++;
      });
      return;
    }
    _apply(() => _showMap = !_showMap);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SizedBox(
          height: 52,
          child: Row(
            children: [
              Expanded(
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(16, 4, 8, 8),
                  children: [
                    _DropdownChip(
                      label: _group.isEmpty ? context.tr('field.bloodGroup') : _group,
                      active: _group.isNotEmpty,
                      onTap: _pickGroup,
                    ),
                    const Gap(8),
                    _DropdownChip(
                      label: _district.isEmpty ? context.tr('field.district') : context.districtLabel(_district),
                      active: _district.isNotEmpty,
                      onTap: _pickDistrict,
                    ),
                    if (_district.isNotEmpty) ...[
                      const Gap(8),
                      _DropdownChip(
                        label: _area.isEmpty ? context.tr('field.area') : context.areaLabel(_district, _area),
                        active: _area.isNotEmpty,
                        onTap: _pickArea,
                      ),
                    ],
                    const Gap(8),
                    FilterChip(
                      label: Text(context.tr('donor.availableNow')),
                      selected: _availableOnly,
                      onSelected: (v) => _apply(() => _availableOnly = v),
                    ),
                    const Gap(8),
                    _DropdownChip(
                      icon: Icons.near_me_outlined,
                      label: _position == null
                          ? context.tr('donor.nearMe')
                          : context.tr('donor.withinKm', {'km': _km.round()}),
                      active: _position != null,
                      onTap: _nearMe,
                    ),
                  ],
                ),
              ),
              if (_position != null)
                IconButton(
                  tooltip: context.tr('donor.clearLocation'),
                  icon: const Icon(Icons.location_off_outlined),
                  onPressed: () => _apply(() {
                    _position = null;
                    _showMap = false;
                  }),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton.tonalIcon(
              onPressed: _toggleMap,
              icon: Icon(_showMap ? Icons.view_list_rounded : Icons.map_outlined),
              label: Text(context.tr(_showMap ? 'donor.listView' : 'donor.mapView')),
            ),
          ),
        ),
        Expanded(
          child: _showMap
              ? DonorMapView(
                  key: ValueKey('map-$_version'),
                  position: _position!,
                  bloodGroup: _group,
                  district: _district,
                  area: _area,
                  availableOnly: _availableOnly,
                  maxKm: _km,
                )
              : PagedList(
                  key: ValueKey(_version),
                  fetch: (page) async => Map.from(
                    await Api.instance.get(
                      '/search/donors',
                      query: {
                        'page': page,
                        'bloodGroup': _group,
                        'district': _district,
                        'area': _area,
                        'available': _availableOnly ? 1 : null,
                        if (_position != null) ...{
                          'lat': _position!.latitude,
                          'lng': _position!.longitude,
                          'maxKm': _km,
                        },
                      },
                    ),
                  ),
                  itemBuilder: (_, d) => DonorTile(d),
                  emptyIcon: Icons.person_search_outlined,
                  emptyTitle: context.tr('donor.empty'),
                  emptyMessage: context.tr('donor.emptyHint'),
                ),
        ),
      ],
    );
  }
}

class DonorMapView extends StatefulWidget {
  final Position position;
  final String bloodGroup;
  final String district;
  final String area;
  final bool availableOnly;
  final double maxKm;

  const DonorMapView({
    super.key,
    required this.position,
    required this.bloodGroup,
    required this.district,
    required this.area,
    required this.availableOnly,
    required this.maxKm,
  });

  @override
  State<DonorMapView> createState() => _DonorMapViewState();
}

class _DonorMapViewState extends State<DonorMapView> {
  late Future<dynamic> _donors;

  @override
  void initState() {
    super.initState();
    _donors = _loadDonors();
  }

  Future<dynamic> _loadDonors() => Api.instance.get(
    '/search/donors/map',
    query: {
      'lat': widget.position.latitude,
      'lng': widget.position.longitude,
      'maxKm': widget.maxKm,
      'bloodGroup': widget.bloodGroup,
      'district': widget.district,
      'area': widget.area,
      'available': widget.availableOnly ? 1 : null,
    },
  );

  @override
  void didUpdateWidget(covariant DonorMapView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.position.latitude != widget.position.latitude ||
        oldWidget.position.longitude != widget.position.longitude ||
        oldWidget.bloodGroup != widget.bloodGroup ||
        oldWidget.district != widget.district ||
        oldWidget.area != widget.area ||
        oldWidget.availableOnly != widget.availableOnly ||
        oldWidget.maxKm != widget.maxKm) {
      _donors = _loadDonors();
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<dynamic>(
    future: _donors,
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) return const StateView.loading();
      if (snapshot.hasError) {
        return StateView(
          icon: Icons.map_outlined,
          title: context.tr('error.loadFailed'),
          message: errorText(context, snapshot.error!),
          actionLabel: context.tr('common.retry'),
          onAction: () => setState(() => _donors = _loadDonors()),
        );
      }

      final response = Map<String, dynamic>.from(snapshot.data as Map);
      final donors = List<Map<String, dynamic>>.from(
        (response['data'] as List).map((donor) => Map<String, dynamic>.from(donor as Map)),
      );
      return Stack(
        children: [
          FlutterMap(
            key: ValueKey('${widget.position.latitude},${widget.position.longitude}'),
            options: MapOptions(
              initialCenter: LatLng(widget.position.latitude, widget.position.longitude),
              initialZoom: 11,
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.bdc.blood_donor_connect',
              ),
              MarkerLayer(
                markers: [
                  for (final donor in donors)
                    if (donor['approx_latitude'] != null && donor['approx_longitude'] != null)
                      Marker(
                        point: LatLng(
                          (donor['approx_latitude'] as num).toDouble(),
                          (donor['approx_longitude'] as num).toDouble(),
                        ),
                        width: 68,
                        height: 44,
                        child: GestureDetector(
                          onTap: () => showModalBottomSheet<void>(
                            context: context,
                            builder: (_) => SafeArea(
                              child: Padding(padding: const EdgeInsets.all(12), child: DonorTile(donor)),
                            ),
                          ),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: context.colors.primary,
                              borderRadius: BorderRadius.circular(20),
                              boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4)],
                            ),
                            child: Center(
                              child: Text(
                                '${donor['blood_group']}',
                                style: TextStyle(color: context.colors.onPrimary, fontWeight: FontWeight.w700),
                              ),
                            ),
                          ),
                        ),
                      ),
                ],
              ),
              RichAttributionWidget(
                attributions: [
                  TextSourceAttribution(
                    '© OpenStreetMap contributors',
                    onTap: () => launchUrl(Uri.parse('https://www.openstreetmap.org/copyright')),
                  ),
                ],
              ),
            ],
          ),
          if (donors.isEmpty)
            Positioned(
              left: 16,
              right: 16,
              bottom: 16,
              child: Material(
                elevation: 3,
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(context.tr('donor.emptyHint'), textAlign: TextAlign.center),
                ),
              ),
            ),
          Positioned(
            top: 12,
            left: 12,
            right: 12,
            child: IgnorePointer(
              child: Align(
                alignment: Alignment.topCenter,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: context.colors.surface.withValues(alpha: .92),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    child: Text(context.tr('donor.approximateLocations'), style: context.text.bodySmall),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}

class _DropdownChip extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;
  final IconData? icon;

  const _DropdownChip({required this.label, required this.active, required this.onTap, this.icon});

  @override
  Widget build(BuildContext context) => FilterChip(
    selected: active,
    onSelected: (_) => onTap(),
    avatar: icon == null ? null : Icon(icon, size: 18, color: active ? context.colors.primary : context.palette.muted),
    label: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label),
        const Gap(2),
        Icon(Icons.expand_more_rounded, size: 18, color: active ? context.colors.primary : context.palette.muted),
      ],
    ),
  );
}

class _DistanceSheet extends StatefulWidget {
  final double initial;
  const _DistanceSheet({required this.initial});

  @override
  State<_DistanceSheet> createState() => _DistanceSheetState();
}

class _DistanceSheetState extends State<_DistanceSheet> {
  late double _km = widget.initial;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.tr('donor.distance'), style: context.text.titleLarge),
          const Gap(8),
          Text(context.tr('donor.withinKm', {'km': _km.round()}), style: context.text.bodyLarge),
          Slider(
            min: 1,
            max: 50,
            divisions: 49,
            value: _km,
            label: context.digits(_km.round()),
            onChanged: (v) => setState(() => _km = v),
          ),
          AsyncButton(label: context.tr('common.apply'), onPressed: () async => Navigator.pop(context, _km)),
        ],
      ),
    ),
  );
}

class DonorTile extends StatelessWidget {
  final Map d;
  const DonorTile(this.d, {super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final available = d['is_available'] == 1;
    final parts = [
      [
        context.districtLabel(d['district']),
        if (d['area'] != null && '${d['area']}'.isNotEmpty) context.areaLabel(d['district'], d['area']),
      ].join(', '),
      if (d['distance_km'] != null) context.tr('donor.kmApprox', {'km': d['distance_km']}),
      if (d['rating'] != null) '★ ${context.digits(d['rating'])}',
    ];
    return SurfaceCard(
      onTap: () => push(context, DonorDetailScreen(donorId: (d['donor_id'] as num).toInt())),
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          BloodBadge(d['blood_group']),
          const Gap(14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${d['name']}', style: context.text.titleMedium),
                const Gap(2),
                Text(
                  parts.join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall?.copyWith(color: p.muted),
                ),
              ],
            ),
          ),
          const Gap(8),
          Pill(context.tr(available ? 'donor.available' : 'donor.unavailable'), color: available ? p.success : p.muted),
        ],
      ),
    );
  }
}

class DonorDetailScreen extends StatelessWidget {
  final int donorId;
  const DonorDetailScreen({super.key, required this.donorId});

  @override
  Widget build(BuildContext context) {
    final session = context.read<Session>();
    return Loader(
      load: () => Api.instance.get('/donors/$donorId'),
      builder: (context, data, reload) {
        final d = Map.from(data as Map);
        final p = context.palette;
        final userId = (d['user_id'] as num).toInt();
        final available = d['is_available'] == 1;
        final score = d['reliability_score'];
        String stat(Object? v, [String suffix = '']) => v == null ? '—' : '${context.digits(v)}$suffix';
        return Scaffold(
          appBar: AppBar(),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            children: [
              Center(child: BloodBadge(d['blood_group'], size: 72)),
              const Gap(14),
              Text('${d['name']}', textAlign: TextAlign.center, style: context.text.headlineSmall),
              const Gap(4),
              Text(
                '@${d['username']} · ${context.districtLabel(d['district'])}',
                textAlign: TextAlign.center,
                style: context.text.bodyMedium?.copyWith(color: p.muted),
              ),
              const Gap(12),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (d['phone_verified'] == 1)
                    Pill(context.tr('donor.phoneVerified'), color: p.success, icon: Icons.verified_rounded),
                  Pill(
                    context.tr(available ? 'donor.available' : 'donor.unavailable'),
                    color: available ? p.success : p.muted,
                  ),
                ],
              ),
              SectionTitle(context.tr('reliability.title')),
              SurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          score == null ? '—' : '${context.digits(score)}%',
                          style: context.text.displaySmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: context.colors.primary,
                          ),
                        ),
                        const Gap(10),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Text(
                              context.tr(score == null ? 'reliability.none' : 'reliability.label'),
                              style: TextStyle(color: p.muted),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const Gap(16),
                    Row(
                      children: [
                        Expanded(
                          child: StatTile(
                            value: stat(d['response_rate'], '%'),
                            label: context.tr('reliability.responseRate'),
                          ),
                        ),
                        Expanded(
                          child: StatTile(
                            value: stat(d['accepted_requests']),
                            label: context.tr('reliability.accepted'),
                          ),
                        ),
                      ],
                    ),
                    const Gap(14),
                    Row(
                      children: [
                        Expanded(
                          child: StatTile(
                            value: d['avg_response_minutes'] == null
                                ? '—'
                                : context.tr('common.minutes', {'m': d['avg_response_minutes']}),
                            label: context.tr('reliability.avgResponse'),
                          ),
                        ),
                        Expanded(
                          child: StatTile(
                            value: stat(d['successful_donations']),
                            label: context.tr('reliability.donations'),
                          ),
                        ),
                      ],
                    ),
                    const Gap(14),
                    Text(context.tr('reliability.note'), style: context.text.bodySmall?.copyWith(color: p.muted)),
                  ],
                ),
              ),
              if (session.on('ratings') && userId != session.userId) ...[
                SectionTitle(context.tr('rating.rateDonor')),
                SurfaceCard(
                  child: RatingWidget(targetType: 'donor', targetId: userId),
                ),
              ],
            ],
          ),
          bottomNavigationBar: session.on('chat') && userId != session.userId
              ? BottomBar(
                  child: AsyncButton(
                    icon: Icons.chat_bubble_outline_rounded,
                    label: context.tr('chat.message'),
                    onPressed: () async => push(context, ChatScreen(userId: userId, name: '${d['name']}')),
                  ),
                )
              : null,
        );
      },
    );
  }
}

/// Create or edit my donor profile.
class DonorProfileScreen extends StatelessWidget {
  const DonorProfileScreen({super.key});

  @override
  Widget build(BuildContext context) => Loader(
    load: () => Api.instance.get('/donors/me'),
    builder: (context, data, _) => _DonorForm(initial: data == null ? null : Map.from(data as Map)),
  );
}

class _DonorForm extends StatefulWidget {
  final Map? initial;
  const _DonorForm({this.initial});

  @override
  State<_DonorForm> createState() => _DonorFormState();
}

class _DonorFormState extends State<_DonorForm> {
  late String _group, _gender;
  String _district = '', _area = '';
  bool _submitted = false;
  DateTime? _dob, _lastDonation;
  late bool _available, _rare;
  double? _lat, _lng;
  int? _activeHour;

  @override
  void initState() {
    super.initState();
    final d = widget.initial ?? const {};
    _group = bloodGroups.contains(d['blood_group']) ? d['blood_group'] as String : 'O+';
    _district = findDistrict(d['district'] as String?)?.en ?? '';
    _gender = (d['gender'] as String?) ?? 'male';
    _area = (d['area'] as String?) ?? '';
    _dob = parseDay(d['date_of_birth']);
    _lastDonation = parseDay(d['last_donation_date']);
    _available = d['is_available'] == null || d['is_available'] == 1;
    _rare = d['is_rare_network'] == 1;
    _lat = (d['latitude'] as num?)?.toDouble();
    _lng = (d['longitude'] as num?)?.toDouble();
    _activeHour = (d['usual_active_hour'] as num?)?.toInt();
  }

  Future<void> _pickDate({required bool dob}) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: (dob ? _dob : _lastDonation) ?? (dob ? DateTime(now.year - 25) : now),
      firstDate: dob ? DateTime(1950) : DateTime(2010),
      lastDate: dob ? DateTime(now.year - 16, now.month, now.day) : now,
    );
    if (picked == null) return;
    setState(() {
      if (dob) {
        _dob = picked;
      } else {
        _lastDonation = picked;
      }
    });
  }

  Future<void> _locate() async {
    final pos = await currentPosition(context);
    if (pos != null && mounted) {
      setState(() {
        _lat = pos.latitude;
        _lng = pos.longitude;
      });
    }
  }

  Future<void> _save() async {
    if (_district.isEmpty) {
      setState(() => _submitted = true);
      toast(context, context.tr('location.chooseDistrict'), error: true);
      return;
    }
    await Api.instance.put('/donors/me', {
      'blood_group': _group,
      'district': _district,
      'gender': _gender,
      'area': _area.trim(),
      'date_of_birth': _dob == null ? null : toServerDay(_dob!),
      'last_donation_date': _lastDonation == null ? null : toServerDay(_lastDonation!),
      'is_available': _available,
      'is_rare_network': _rare,
      'latitude': _lat,
      'longitude': _lng,
      'usual_active_hour': _activeHour,
    });
    if (!mounted) return;
    toast(context, context.tr('donor.saved'));
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr(widget.initial == null ? 'donor.become' : 'donor.profile'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          SectionTitle(context.tr('donor.sectionBasics'), padding: const EdgeInsets.fromLTRB(4, 8, 4, 10)),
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
                child: DropdownButtonFormField<String>(
                  initialValue: _gender,
                  decoration: InputDecoration(labelText: context.tr('field.gender')),
                  items: [
                    for (final g in ['male', 'female', 'other'])
                      DropdownMenuItem(value: g, child: Text(context.tr('gender.$g'))),
                  ],
                  onChanged: (v) => _gender = v ?? _gender,
                ),
              ),
            ],
          ),
          const Gap(12),
          PickerField(
            label: context.tr('field.dob'),
            value: _dob == null ? context.tr('common.select') : fmtDate(context, _dob),
            icon: Icons.cake_outlined,
            onTap: () => _pickDate(dob: true),
          ),
          SectionTitle(context.tr('donor.sectionLocation')),
          DistrictField(
            value: _district,
            errorText: _submitted && _district.isEmpty ? context.tr('location.chooseDistrict') : null,
            onChanged: (v) => setState(() {
              if (v != _district) _area = '';
              _district = v;
            }),
          ),
          if (_district.isNotEmpty) ...[
            const Gap(12),
            AreaField(district: _district, value: _area, onChanged: (v) => setState(() => _area = v)),
          ],
          const Gap(12),
          SurfaceCard(
            onTap: _locate,
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Icon(Icons.my_location_rounded, color: _lat == null ? p.muted : p.success),
                const Gap(12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.tr(_lat == null ? 'donor.setLocation' : 'donor.locationSet'),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const Gap(2),
                      Text(context.tr('donor.locationHint'), style: context.text.bodySmall?.copyWith(color: p.muted)),
                    ],
                  ),
                ),
                if (_lat != null || _lng != null)
                  IconButton(
                    tooltip: context.tr('donor.clearLocation'),
                    icon: const Icon(Icons.location_off_outlined),
                    onPressed: () => setState(() {
                      _lat = null;
                      _lng = null;
                    }),
                  ),
              ],
            ),
          ),
          SectionTitle(context.tr('donor.sectionDonation')),
          PickerField(
            label: context.tr('field.lastDonation'),
            value: _lastDonation == null ? context.tr('donor.never') : fmtDate(context, _lastDonation),
            icon: Icons.event_available_rounded,
            onTap: () => _pickDate(dob: false),
          ),
          const Gap(12),
          DropdownButtonFormField<int?>(
            initialValue: _activeHour,
            decoration: InputDecoration(labelText: context.tr('field.activeHour')),
            items: [
              DropdownMenuItem<int?>(value: null, child: Text(context.tr('common.notSet'))),
              for (var h = 6; h <= 23; h++) DropdownMenuItem<int?>(value: h, child: Text(hourLabel(context, h))),
            ],
            onChanged: (v) => _activeHour = v,
          ),
          const Gap(12),
          SurfaceCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                SwitchListTile(
                  title: Text(context.tr('donor.availableToggle')),
                  value: _available,
                  onChanged: (v) => setState(() => _available = v),
                ),
                const Divider(indent: 16, endIndent: 16),
                SwitchListTile(
                  title: Text(context.tr('donor.rareNetwork')),
                  subtitle: Text(context.tr('donor.rareNetworkHint')),
                  value: _rare,
                  onChanged: (v) => setState(() => _rare = v),
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: BottomBar(
        child: AsyncButton(label: context.tr('common.save'), onPressed: _save),
      ),
    );
  }
}
