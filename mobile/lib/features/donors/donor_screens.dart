import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:provider/provider.dart';
import '../../core/api.dart';
import '../../core/session.dart';
import '../../core/ui.dart';
import '../chat/chat_screens.dart';
import '../ratings/rating_widget.dart';

class DonorSearchScreen extends StatefulWidget {
  const DonorSearchScreen({super.key});
  @override
  State<DonorSearchScreen> createState() => _DonorSearchScreenState();
}

class _DonorSearchScreenState extends State<DonorSearchScreen> {
  String? _group, _district;
  bool _availableOnly = true;
  double? _maxKm;
  Position? _pos;
  int _v = 0;

  Future<void> _locate() async {
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
        if (mounted) toast(context, 'Location permission denied', error: true);
        return;
      }
      final p = await Geolocator.getCurrentPosition();
      setState(() {
        _pos = p;
        _maxKm ??= 10;
        _v++;
      });
    } catch (e) {
      if (mounted) toast(context, 'Could not get location', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        child: Column(children: [
          Row(children: [
            Expanded(child: DropdownButtonFormField<String?>(value: _group, decoration: const InputDecoration(labelText: 'Blood group'), items: [const DropdownMenuItem(value: null, child: Text('Any')), for (final g in bloodGroups) DropdownMenuItem(value: g, child: Text(g))], onChanged: (v) => setState(() { _group = v; _v++; }))),
            const SizedBox(width: 10),
            Expanded(child: DropdownButtonFormField<String?>(value: _district, decoration: const InputDecoration(labelText: 'District'), items: [const DropdownMenuItem(value: null, child: Text('Any')), for (final d in districts) DropdownMenuItem(value: d, child: Text(d))], onChanged: (v) => setState(() { _district = v; _v++; }))),
          ]),
          Row(children: [
            FilterChip(label: const Text('Available now'), selected: _availableOnly, onSelected: (v) => setState(() { _availableOnly = v; _v++; })),
            const SizedBox(width: 8),
            ActionChip(avatar: Icon(_pos == null ? Icons.my_location : Icons.near_me, size: 18), label: Text(_pos == null ? 'Near me' : 'Within ${_maxKm!.round()} km'), onPressed: _locate),
          ]),
          if (_pos != null) Slider(min: 1, max: 50, divisions: 49, value: _maxKm!, label: '${_maxKm!.round()} km', onChanged: (v) => setState(() => _maxKm = v), onChangeEnd: (_) => setState(() => _v++)),
        ]),
      ),
      Expanded(
        child: PagedList(
          reloadKey: _v,
          fetch: (p) async => Map.from(await Api.instance.get('/search/donors', query: {
            'page': p, 'bloodGroup': _group, 'district': _district, 'available': _availableOnly ? 1 : null,
            if (_pos != null) ...{'lat': _pos!.latitude, 'lng': _pos!.longitude, 'maxKm': _maxKm},
          })),
          itemBuilder: (c, d) => Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: BloodBadge(d['blood_group']),
              title: Text(d['name'], style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text('${d['district']}${d['area'] != null ? ', ${d['area']}' : ''}${d['distance_km'] != null ? ' • ${d['distance_km']} km' : ''}${d['rating'] != null ? ' • ⭐ ${d['rating']}' : ''}'),
              trailing: Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3), decoration: BoxDecoration(color: (d['is_available'] == 1 ? Colors.green : Colors.grey).withOpacity(.15), borderRadius: BorderRadius.circular(12)), child: Text(d['is_available'] == 1 ? 'Available' : 'Unavailable', style: TextStyle(fontSize: 11, color: d['is_available'] == 1 ? Colors.green.shade800 : Colors.grey.shade700))),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => DonorDetailScreen(donorId: d['donor_id']))),
            ),
          ),
          empty: 'No donors match your filters',
        ),
      ),
    ]);
  }
}

class DonorDetailScreen extends StatelessWidget {
  final int donorId;
  const DonorDetailScreen({super.key, required this.donorId});
  @override
  Widget build(BuildContext context) {
    final s = context.read<Session>();
    return Scaffold(
      appBar: AppBar(title: const Text('Donor')),
      body: FutureBuilder(
        future: Api.instance.get('/donors/$donorId'),
        builder: (c, snap) {
          if (!snap.hasData) return Center(child: snap.hasError ? Text('${snap.error}') : const CircularProgressIndicator());
          final d = Map.from(snap.data as Map);
          return ListView(padding: const EdgeInsets.all(20), children: [
            Center(child: BloodBadge(d['blood_group'], size: 80)),
            const SizedBox(height: 12),
            Center(child: Text(d['name'], style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800))),
            Center(child: Text('@${d['username']} • ${d['district']}')),
            const SizedBox(height: 8),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              if (d['phone_verified'] == 1) const Chip(avatar: Icon(Icons.verified, size: 16, color: Colors.green), label: Text('Phone verified')),
              const SizedBox(width: 6),
              Chip(label: Text(d['is_available'] == 1 ? 'Available' : 'Unavailable')),
            ]),
            const Divider(height: 28),
            const Text('Donor Reliability', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 6),
            Text(d['reliability_score'] == null ? 'Not enough activity yet' : '${d['reliability_score']}%', style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w800, color: brand)),
            _kv('Response rate', d['response_rate'] == null ? '-' : '${d['response_rate']}%'),
            _kv('Accepted requests', '${d['accepted_requests']}'),
            _kv('Avg response time', d['avg_response_minutes'] == null ? '-' : '${d['avg_response_minutes']} min'),
            _kv('Successful donations', '${d['successful_donations']}'),
            Text(d['note'], style: TextStyle(color: Colors.grey.shade600, fontSize: 11)),
            if (s.on('ratings')) ...[const Divider(height: 28), const Text('Rate this donor', style: TextStyle(fontWeight: FontWeight.w700)), const SizedBox(height: 6), RatingWidget(targetType: 'donor', targetId: d['user_id'])],
            const SizedBox(height: 16),
            if (s.on('chat') && d['user_id'] != s.userId)
              FilledButton.icon(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ChatScreen(userId: d['user_id'], name: d['name']))), icon: const Icon(Icons.chat_bubble_outline), label: const Text('Message')),
          ]);
        },
      ),
    );
  }

  Widget _kv(String k, String v) => Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: Row(children: [Expanded(child: Text(k)), Text(v, style: const TextStyle(fontWeight: FontWeight.w600))]));
}

/// Create / edit my donor profile
class DonorProfileScreen extends StatefulWidget {
  const DonorProfileScreen({super.key});
  @override
  State<DonorProfileScreen> createState() => _DonorProfileScreenState();
}

class _DonorProfileScreenState extends State<DonorProfileScreen> {
  String _group = 'O+', _district = 'Chittagong', _gender = 'male';
  final _area = TextEditingController();
  DateTime? _dob, _last;
  bool _available = true, _rare = false, _loaded = false;
  double? _lat, _lng;
  int? _hour;

  @override
  void initState() {
    super.initState();
    Api.instance.get('/donors/me').then((d) {
      if (d != null && mounted) {
        setState(() {
          _group = d['blood_group'];
          _district = d['district'];
          _gender = d['gender'] ?? 'male';
          _area.text = d['area'] ?? '';
          _dob = d['date_of_birth'] != null ? DateTime.tryParse(d['date_of_birth']) : null;
          _last = d['last_donation_date'] != null ? DateTime.tryParse(d['last_donation_date']) : null;
          _available = d['is_available'] == 1;
          _rare = d['is_rare_network'] == 1;
          _lat = double.tryParse('${d['latitude']}');
          _lng = double.tryParse('${d['longitude']}');
          _hour = d['usual_active_hour'];
        });
      }
      if (mounted) setState(() => _loaded = true);
    });
  }

  Future<DateTime?> _date(DateTime? init, DateTime first, DateTime last) => showDatePicker(context: context, initialDate: init ?? DateTime(2000), firstDate: first, lastDate: last);

  Future<void> _locate() async {
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      final p = await Geolocator.getCurrentPosition();
      setState(() { _lat = p.latitude; _lng = p.longitude; });
    } catch (_) {
      if (mounted) toast(context, 'Could not get location', error: true);
    }
  }

  Future<void> _save() async {
    try {
      await Api.instance.put('/donors/me', {
        'blood_group': _group, 'district': _district, 'gender': _gender, 'area': _area.text,
        'date_of_birth': _dob?.toIso8601String().substring(0, 10), 'last_donation_date': _last?.toIso8601String().substring(0, 10),
        'is_available': _available, 'is_rare_network': _rare, 'latitude': _lat, 'longitude': _lng, 'usual_active_hour': _hour,
      });
      if (mounted) {
        toast(context, 'Donor profile saved');
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) toast(context, '$e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
    return Scaffold(
      appBar: AppBar(title: const Text('Donor profile')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        DropdownButtonFormField<String>(value: _group, decoration: const InputDecoration(labelText: 'Blood group'), items: [for (final g in bloodGroups) DropdownMenuItem(value: g, child: Text(g))], onChanged: (v) => setState(() => _group = v!)),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(value: _gender, decoration: const InputDecoration(labelText: 'Gender'), items: const [DropdownMenuItem(value: 'male', child: Text('Male')), DropdownMenuItem(value: 'female', child: Text('Female')), DropdownMenuItem(value: 'other', child: Text('Other'))], onChanged: (v) => setState(() => _gender = v!)),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(value: _district, decoration: const InputDecoration(labelText: 'District'), items: [for (final d in districts) DropdownMenuItem(value: d, child: Text(d))], onChanged: (v) => setState(() => _district = v!)),
        const SizedBox(height: 12),
        TextField(controller: _area, decoration: const InputDecoration(labelText: 'Area / neighbourhood')),
        const SizedBox(height: 12),
        InkWell(onTap: () async { final d = await _date(_dob, DateTime(1950), DateTime.now().subtract(const Duration(days: 365 * 16))); if (d != null) setState(() => _dob = d); }, child: InputDecorator(decoration: const InputDecoration(labelText: 'Date of birth', prefixIcon: Icon(Icons.cake_outlined)), child: Text(_dob == null ? 'Select' : fmtDay(_dob!.toIso8601String())))),
        const SizedBox(height: 12),
        InkWell(onTap: () async { final d = await _date(_last, DateTime(2010), DateTime.now()); if (d != null) setState(() => _last = d); }, child: InputDecorator(decoration: const InputDecoration(labelText: 'Last donation date', prefixIcon: Icon(Icons.event_available)), child: Text(_last == null ? 'Never / not sure' : fmtDay(_last!.toIso8601String())))),
        const SizedBox(height: 12),
        DropdownButtonFormField<int?>(value: _hour, decoration: const InputDecoration(labelText: 'Usually active around'), items: [const DropdownMenuItem(value: null, child: Text('Not set')), for (var h = 6; h <= 23; h++) DropdownMenuItem(value: h, child: Text('${h % 12 == 0 ? 12 : h % 12} ${h < 12 ? 'AM' : 'PM'}'))], onChanged: (v) => setState(() => _hour = v)),
        const SizedBox(height: 8),
        ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.my_location), title: Text(_lat == null ? 'Set my location' : 'Location set (${_lat!.toStringAsFixed(3)}, ${_lng!.toStringAsFixed(3)})'), subtitle: const Text('Used for travel-time matching. Never shown exactly to others.'), onTap: _locate),
        SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Available to donate'), value: _available, onChanged: (v) => setState(() => _available = v)),
        SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Join Rare Donor network'), subtitle: const Text('Get high-priority alerts for rare blood group requests'), value: _rare, onChanged: (v) => setState(() => _rare = v)),
        const SizedBox(height: 12),
        FilledButton(onPressed: _save, child: const Text('Save')),
      ]),
    );
  }
}
