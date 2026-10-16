import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../chat/chat_screens.dart';
import '../requests/request_screens.dart';

/// Bangla text from the server (title_bn / body_bn) when the app is in Bangla.
String localizedNotification(BuildContext context, Map n, String field) {
  final bn = n['${field}_bn'];
  if (context.isBn && bn is String && bn.isNotEmpty) return bn;
  return '${n[field] ?? ''}';
}

/// Opens what a notification is about: the blood request, or the chat with the sender.
Future<void> openNotificationTarget(BuildContext context, String type, int? refId) async {
  if (refId == null) return;
  if (type == 'message') {
    await push(context, ChatScreen(userId: refId, name: ''));
  } else if (_NotificationsScreenState._requestTypes.contains(type)) {
    await push(context, RequestDetailScreen(id: refId));
  }
}

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final _list = GlobalKey<PagedListState>();
  late final Session _session;

  static const _requestTypes = {'emergency_request', 'new_request', 'donor_accepted', 'request_update', 'chain'};

  @override
  void initState() {
    super.initState();
    _session = context.read<Session>()..listen('notification', _onNew);
  }

  @override
  void dispose() {
    _session.unlisten('notification', _onNew);
    super.dispose();
  }

  void _onNew(dynamic n) {
    if (n is Map && n['channel'] == 'app') _list.currentState?.prepend(Map.from(n));
  }

  Future<void> _markAllRead() async {
    await Api.instance.post('/notifications/read-all');
    _session.clearUnread();
    _list.currentState?.update((n) => n['is_read'] == 0, (n) => n['is_read'] = 1);
  }

  Future<void> _open(Map n) async {
    if (n['is_read'] == 0) {
      setState(() => n['is_read'] = 1);
      _session.markOneRead();
      Api.instance.post('/notifications/${n['notification_id']}/read').catchError((_) => null);
    }
    await openNotificationTarget(context, '${n['type']}', (n['ref_id'] as num?)?.toInt());
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(context.tr('nav.notifications')),
      actions: [
        TextButton(onPressed: () => guard(context, _markAllRead), child: Text(context.tr('notifications.markAll'))),
        const Gap(8),
      ],
    ),
    body: PagedList(
      key: _list,
      fetch: (page) async => Map.from(await Api.instance.get('/notifications', query: {'page': page})),
      emptyIcon: Icons.notifications_none_rounded,
      emptyTitle: context.tr('notifications.empty'),
      emptyMessage: context.tr('notifications.emptyHint'),
      spacing: 8,
      itemBuilder: (context, n) => _NotificationTile(n, onTap: () => _open(n)),
    ),
  );
}

class _NotificationTile extends StatelessWidget {
  final Map n;
  final VoidCallback onTap;

  const _NotificationTile(this.n, {required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final unread = n['is_read'] == 0;
    final color = switch (n['priority']) {
      'critical' => p.danger,
      'urgent' => p.warning,
      _ => n['type'] == 'message' ? p.info : p.muted,
    };
    final icon = switch (n['type']) {
      'message' => Icons.chat_bubble_outline_rounded,
      'donor_accepted' => Icons.favorite_border_rounded,
      'emergency_request' => Icons.emergency_outlined,
      'chain' => Icons.bolt_rounded,
      _ => Icons.notifications_none_rounded,
    };
    final body = localizedNotification(context, n, 'body');
    return SurfaceCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      color: unread ? context.colors.primary.withValues(alpha: .04) : null,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: color.withValues(alpha: .12), shape: BoxShape.circle),
            child: Icon(icon, size: 20, color: color),
          ),
          const Gap(12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        localizedNotification(context, n, 'title'),
                        style: TextStyle(fontWeight: unread ? FontWeight.w700 : FontWeight.w500),
                      ),
                    ),
                    const Gap(8),
                    Text(timeAgo(context, n['created_at']), style: context.text.bodySmall?.copyWith(color: p.muted)),
                  ],
                ),
                if (body.isNotEmpty) ...[
                  const Gap(3),
                  Text(body, style: context.text.bodySmall?.copyWith(color: p.muted, height: 1.4)),
                ],
              ],
            ),
          ),
          if (unread) ...[
            const Gap(8),
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: CircleAvatar(radius: 4, backgroundColor: context.colors.primary),
            ),
          ],
        ],
      ),
    );
  }
}
