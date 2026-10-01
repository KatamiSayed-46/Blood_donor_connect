import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/api.dart';
import '../../core/session.dart';
import '../../core/ui.dart';
import '../auth/auth_screens.dart';
import '../donors/donor_screens.dart';
import '../ratings/rating_widget.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    final u = s.user!;
    final unverified = u['email_verified'] != true || u['phone_verified'] != true;
    return ListView(padding: const EdgeInsets.all(16), children: [
      Row(children: [
        CircleAvatar(radius: 32, backgroundColor: brand.withOpacity(.12), child: Text('${u['name']}'[0].toUpperCase(), style: const TextStyle(fontSize: 28, color: brand, fontWeight: FontWeight.w800))),
        const SizedBox(width: 14),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(u['name'], style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)), Text('@${u['username']}'), Text(u['email'], style: TextStyle(color: Colors.grey.shade600, fontSize: 12))])),
      ]),
      if (unverified)
        Card(
          color: Colors.amber.shade50,
          child: ListTile(leading: const Icon(Icons.warning_amber, color: Colors.orange), title: const Text('Verify your account'), subtitle: Text('Email ${u['email_verified'] == true ? '✓' : '✗'}   Phone ${u['phone_verified'] == true ? '✓' : '✗'}'), trailing: const Icon(Icons.chevron_right), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const VerifyScreen()))),
        ),
      const SizedBox(height: 8),
      if (s.on('donors')) ...[
        _tile(context, Icons.bloodtype, 'My donor profile', 'Blood group, location, availability', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DonorProfileScreen()))),
        const _DonorSummary(),
      ],
      if (s.isAdmin && s.on('reports')) _tile(context, Icons.picture_as_pdf_outlined, 'Reports', 'Open PDF reports in browser', () => _reports(context)),
      const Divider(height: 32),
      if (s.on('ratings')) ...[const Text('Rate this app', style: TextStyle(fontWeight: FontWeight.w700)), const SizedBox(height: 6), const RatingWidget(targetType: 'app'), const SizedBox(height: 16)],
      const Text('Blood Donor Connect only connects volunteers and requesters. It does not provide medical advice or decide donation eligibility.', style: TextStyle(color: Colors.grey, fontSize: 12)),
      const SizedBox(height: 16),
      OutlinedButton.icon(onPressed: () async { try { await Api.instance.post('/auth/logout'); } catch (_) {} s.logout(); }, icon: const Icon(Icons.logout), label: const Text('Log out')),
    ]);
  }

  Widget _tile(BuildContext c, IconData i, String t, String sub, VoidCallback f) => Card(child: ListTile(leading: Icon(i, color: brand), title: Text(t), subtitle: Text(sub), trailing: const Icon(Icons.chevron_right), onTap: f));

  void _reports(BuildContext c) {
    final tok = Api.instance.token;
    showModalBottomSheet(
      context: c,
      builder: (_) => ListView(children: [
        for (final k in ['requests-by-blood-group', 'requests-by-district', 'donations-by-month', 'request-status', 'donors', 'users'])
          ListTile(leading: const Icon(Icons.picture_as_pdf), title: Text(k.replaceAll('-', ' ')), onTap: () => launchUrl(Uri.parse('$apiBase/api/reports/$k/pdf?token=$tok'), mode: LaunchMode.externalApplication)),
      ]),
    );
  }
}

class _DonorSummary extends StatelessWidget {
  const _DonorSummary();
  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: Future.wait([Api.instance.get('/donors/me'), Api.instance.get('/donors/me/cycle')]),
        builder: (c, snap) {
          if (!snap.hasData) return const SizedBox();
          final d = (snap.data as List)[0];
          final cy = (snap.data as List)[1];
          if (d == null) return const Card(child: ListTile(leading: Icon(Icons.info_outline), title: Text('Become a donor'), subtitle: Text('Create your donor profile to receive requests')));
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [BloodBadge(d['blood_group']), const SizedBox(width: 12), Expanded(child: Text('Your impact', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))), Text(d['is_available'] == 1 ? 'Available' : 'Unavailable')]),
                const Divider(height: 20),
                _kv('Donations reported', '${d['successful_donations']}'),
                _kv('Emergency requests accepted', '${d['accepted_requests']}'),
                _kv('Avg response time', d['avg_response_minutes'] == null ? '-' : '${d['avg_response_minutes']} min'),
                _kv('Reliability', d['reliability_score'] == null ? '-' : '${d['reliability_score']}%'),
                if (cy['last_donation_date'] != null) ...[
                  const Divider(height: 20),
                  _kv('Last donation', fmtDay(cy['last_donation_date'])),
                  _kv('Review date', fmtDay(cy['review_date'])),
                  Text(cy['disclaimer'], style: TextStyle(color: Colors.grey.shade600, fontSize: 11)),
                ],
              ]),
            ),
          );
        },
      );
  Widget _kv(String k, String v) => Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: Row(children: [Expanded(child: Text(k)), Text(v, style: const TextStyle(fontWeight: FontWeight.w700))]));
}
