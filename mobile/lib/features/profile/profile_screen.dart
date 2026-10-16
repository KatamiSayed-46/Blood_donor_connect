import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/api.dart';
import '../../core/constants.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../ai/ai_screen.dart';
import '../auth/auth_screens.dart';
import '../awareness/awareness_screen.dart';
import '../donors/donor_screens.dart';
import '../ratings/rating_widget.dart';
import 'edit_profile_screen.dart';
import 'settings_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  int _version = 0;

  Future<void> _refresh() async {
    final session = context.read<Session>();
    setState(() => _version++);
    await session.refreshUser();
  }

  Future<void> _editDonorProfile() async {
    await push(context, const DonorProfileScreen());
    if (mounted) setState(() => _version++);
  }

  Future<void> _logout() async {
    final session = context.read<Session>();
    final ok = await confirm(
      context,
      title: context.tr('auth.logoutTitle'),
      confirmLabel: context.tr('auth.logout'),
      destructive: true,
    );
    if (!ok) return;
    try {
      await Api.instance.post('/auth/logout');
    } catch (_) {}
    await session.logout();
  }

  void _reports() {
    final token = Api.instance.token;
    showModalBottomSheet(
      context: context,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(context.tr('profile.reports'), style: context.text.titleLarge),
            ),
            for (final key in reportKeys)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                leading: const Icon(Icons.picture_as_pdf_outlined),
                title: Text(context.tr('report.$key')),
                trailing: const Icon(Icons.open_in_new_rounded, size: 18),
                onTap: () => launchUrl(
                  Uri.parse('$apiBase/api/reports/$key/pdf?token=$token'),
                  mode: LaunchMode.externalApplication,
                ),
              ),
            const Gap(8),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    final user = s.user ?? const {};
    final p = context.palette;
    final emailOk = user['email_verified'] == true;
    final phoneOk = user['phone_verified'] == true;

    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          SurfaceCard(
            onTap: () => push(context, const EditProfileScreen()),
            child: Row(
              children: [
                const ProfilePhoto(size: 64, editable: true),
                const Gap(14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${user['name'] ?? ''}', style: context.text.titleLarge),
                      Text('@${user['username'] ?? ''}', style: context.text.bodyMedium?.copyWith(color: p.muted)),
                      Text(
                        '${user['email'] ?? ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.bodySmall?.copyWith(color: p.muted),
                      ),
                    ],
                  ),
                ),
                if (s.verified) Icon(Icons.verified_rounded, color: p.success),
                const Gap(4),
                Icon(Icons.chevron_right_rounded, color: p.muted),
              ],
            ),
          ),
          if (!s.verified) ...[
            const Gap(12),
            Notice(
              icon: Icons.shield_outlined,
              color: p.warning,
              title: context.tr('profile.verifyTitle'),
              text: context.tr('profile.verifyBody', {
                'email': context.tr(emailOk ? 'common.done' : 'common.pending'),
                'phone': context.tr(phoneOk ? 'common.done' : 'common.pending'),
              }),
              onTap: () => push(context, const VerifyScreen()),
            ),
          ],
          if (s.on('donors')) ...[
            SectionTitle(context.tr('profile.donorSection')),
            _DonorSummary(key: ValueKey(_version), onEdit: _editDonorProfile),
          ],
          SectionTitle(context.tr('profile.more')),
          SurfaceCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: _separated([
                MenuTile(
                  icon: Icons.manage_accounts_outlined,
                  title: context.tr('profile.edit'),
                  subtitle: context.tr('profile.editHint'),
                  onTap: () => push(context, const EditProfileScreen()),
                ),
                if (s.on('donors'))
                  MenuTile(
                    icon: Icons.water_drop_outlined,
                    title: context.tr('donor.profile'),
                    onTap: _editDonorProfile,
                  ),
                if (s.on('awareness'))
                  MenuTile(
                    icon: Icons.play_circle_outline_rounded,
                    title: context.tr('nav.learn'),
                    onTap: () => push(context, const AwarenessScreen()),
                  ),
                if (s.on('aiAssistant'))
                  MenuTile(
                    icon: Icons.auto_awesome_outlined,
                    title: context.tr('nav.assistant'),
                    onTap: () => push(context, const AiScreen()),
                  ),
                MenuTile(
                  icon: Icons.tune_rounded,
                  title: context.tr('settings.title'),
                  subtitle: context.tr('settings.subtitle'),
                  onTap: () => push(context, const SettingsScreen()),
                ),
                if (s.isAdmin && s.on('reports'))
                  MenuTile(
                    icon: Icons.insert_chart_outlined_rounded,
                    title: context.tr('profile.reports'),
                    onTap: _reports,
                  ),
              ]),
            ),
          ),
          if (s.on('ratings')) ...[
            SectionTitle(context.tr('rating.rateApp')),
            const SurfaceCard(child: RatingWidget(targetType: 'app')),
          ],
          const Gap(24),
          OutlinedButton.icon(
            onPressed: () => guard(context, _logout),
            icon: Icon(Icons.logout_rounded, color: p.danger),
            label: Text(context.tr('auth.logout'), style: TextStyle(color: p.danger)),
          ),
          const Gap(20),
          Text(
            context.tr('app.disclaimer'),
            textAlign: TextAlign.center,
            style: context.text.bodySmall?.copyWith(color: p.muted),
          ),
        ],
      ),
    );
  }

  List<Widget> _separated(List<Widget> tiles) => [
    for (var i = 0; i < tiles.length; i++) ...[if (i > 0) const Divider(indent: 56), tiles[i]],
  ];
}

/// Impact dashboard and donation cycle tracker for the current donor.
class _DonorSummary extends StatelessWidget {
  final VoidCallback onEdit;
  const _DonorSummary({super.key, required this.onEdit});

  @override
  Widget build(BuildContext context) => Loader(
    load: () => Future.wait([Api.instance.get('/donors/me'), Api.instance.get('/donors/me/cycle')]),
    builder: (context, data, reload) {
      final results = data as List;
      final donor = results[0] == null ? null : Map.from(results[0] as Map);
      final cycle = Map.from(results[1] as Map);
      final p = context.palette;
      if (donor == null) {
        return SurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(context.tr('donor.become'), style: context.text.titleMedium),
              const Gap(4),
              Text(context.tr('donor.becomeHint'), style: context.text.bodyMedium?.copyWith(color: p.muted)),
              const Gap(16),
              AsyncButton(label: context.tr('donor.becomeAction'), onPressed: () async => onEdit()),
            ],
          ),
        );
      }
      final available = donor['is_available'] == 1;
      String stat(Object? v) => v == null ? '—' : context.digits(v);
      return SurfaceCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                BloodBadge(donor['blood_group']),
                const Gap(12),
                Expanded(child: Text(context.tr('profile.impact'), style: context.text.titleMedium)),
                Text(
                  context.tr(available ? 'donor.available' : 'donor.unavailable'),
                  style: TextStyle(color: available ? p.success : p.muted, fontWeight: FontWeight.w600),
                ),
                Switch(
                  value: available,
                  onChanged: (v) => guard(context, () async {
                    await Api.instance.put('/donors/me/availability', {'available': v});
                    await reload();
                  }),
                ),
              ],
            ),
            const Gap(16),
            Row(
              children: [
                Expanded(
                  child: StatTile(
                    value: stat(donor['successful_donations']),
                    label: context.tr('reliability.donations'),
                  ),
                ),
                Expanded(
                  child: StatTile(value: stat(donor['accepted_requests']), label: context.tr('reliability.accepted')),
                ),
              ],
            ),
            const Gap(14),
            Row(
              children: [
                Expanded(
                  child: StatTile(
                    value: donor['avg_response_minutes'] == null
                        ? '—'
                        : context.tr('common.minutes', {'m': donor['avg_response_minutes']}),
                    label: context.tr('reliability.avgResponse'),
                  ),
                ),
                Expanded(
                  child: StatTile(
                    value: donor['reliability_score'] == null ? '—' : '${stat(donor['reliability_score'])}%',
                    label: context.tr('reliability.short'),
                  ),
                ),
              ],
            ),
            const Gap(16),
            const Divider(),
            const Gap(12),
            Text(context.tr('cycle.title'), style: context.text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
            const Gap(8),
            if (cycle['last_donation_date'] == null)
              Text(context.tr('cycle.none'), style: TextStyle(color: p.muted))
            else ...[
              Row(
                children: [
                  Expanded(
                    child: StatTile(
                      value: fmtDate(context, cycle['last_donation_date']),
                      label: context.tr('cycle.last'),
                    ),
                  ),
                  Expanded(
                    child: StatTile(value: fmtDate(context, cycle['review_date']), label: context.tr('cycle.review')),
                  ),
                ],
              ),
              const Gap(8),
              Text(context.tr('cycle.disclaimer'), style: context.text.bodySmall?.copyWith(color: p.muted)),
            ],
            const Gap(14),
            AsyncButton(
              outlined: true,
              icon: Icons.add_rounded,
              label: context.tr('cycle.record'),
              onPressed: () async {
                final day = await showDatePicker(
                  context: context,
                  initialDate: DateTime.now(),
                  firstDate: DateTime(2010),
                  lastDate: DateTime.now(),
                );
                if (day == null) return;
                await Api.instance.post('/donors/me/donations', {'donated_on': toServerDay(day)});
                if (context.mounted) toast(context, context.tr('cycle.recorded'));
                await reload();
              },
            ),
          ],
        ),
      );
    },
  );
}
