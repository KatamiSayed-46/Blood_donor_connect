import 'package:flutter/material.dart';
import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'donation_pdf_preview_screen.dart';

class DonationHistoryScreen extends StatelessWidget {
  const DonationHistoryScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(context.tr('cycle.history'))),
    body: Loader(
      load: () => Api.instance.get('/donors/me/donations'),
      builder: (context, data, reload) {
        final donations = List<Map<String, dynamic>>.from(
          (data as List).map((donation) => Map<String, dynamic>.from(donation as Map)),
        );
        return Column(
          children: [
            Expanded(
              child: RefreshIndicator(
                onRefresh: reload,
                child: donations.isEmpty
                    ? ListView(
                        children: [
                          SizedBox(
                            height: 320,
                            child: StateView(icon: Icons.history_rounded, title: context.tr('cycle.emptyHistory')),
                          ),
                        ],
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: donations.length,
                        separatorBuilder: (_, _) => const Gap(8),
                        itemBuilder: (context, index) => _DonationCard(donation: donations[index]),
                      ),
              ),
            ),
            BottomBar(
              child: AsyncButton(
                icon: Icons.picture_as_pdf_outlined,
                label: context.tr('cycle.exportPdf'),
                onPressed: () async {
                  final bytes = await Api.instance.getBytes('/donors/me/donations/pdf');
                  if (!context.mounted) return;
                  await push(context, DonationPdfPreviewScreen(bytes: bytes));
                },
              ),
            ),
          ],
        );
      },
    ),
  );
}

class _DonationCard extends StatelessWidget {
  final Map<String, dynamic> donation;

  const _DonationCard({required this.donation});

  @override
  Widget build(BuildContext context) {
    final hospital = _hospital(donation);
    final recipient = donation['recipient_name'];
    final district = donation['request_district'];
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              BloodBadge(donation['blood_group']),
              const Gap(12),
              Expanded(
                child: Text(
                  fmtDate(context, donation['donated_on']),
                  style: context.text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const Gap(8),
          Text('${context.tr('cycle.donor')}: ${donation['donor_name'] ?? '—'}'),
          Text('${context.tr('cycle.recipient')}: ${recipient ?? context.tr('cycle.noRecipient')}'),
          if (hospital.isNotEmpty) Text('${context.tr('field.hospital')}: $hospital'),
          if (district != null && '$district'.isNotEmpty)
            Text('${context.tr('field.district')}: ${context.districtLabel(district)}'),
          if (donation['request_id'] != null) Text('Request #${donation['request_id']}'),
        ],
      ),
    );
  }
}

String _hospital(Map<String, dynamic> donation) {
  final saved = '${donation['hospital'] ?? ''}'.trim();
  if (saved.isNotEmpty) return saved;
  return '${donation['request_hospital'] ?? ''}'.trim();
}
