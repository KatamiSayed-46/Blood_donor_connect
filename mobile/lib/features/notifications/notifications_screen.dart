import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/api.dart';
import '../../core/session.dart';
import '../../core/ui.dart';
import '../requests/request_screens.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});
  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final _list = GlobalKey<PagedListState>();
  late final Session _s = context.read<Session>();

  @override
  void initState() {
    super.initState();
    _s.socket?.on('notification', _onNew);
  }

  void _onNew(dynamic n) {
    if (n is Map) _list.currentState?.prepend(Map.from(n));
  }

  @override
  void dispose() {
    _s.socket?.off('notification', _onNew);
    super.dispose();
  }

  Color _c(String p) => p == 'critical' ? Colors.red.shade700 : p == 'urgent' ? Colors.orange.shade800 : Colors.blueGrey;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Notifications'), actions: [
          TextButton(onPressed: () async { await Api.instance.post('/notifications/read-all'); _s.clearUnread(); _list.currentState?.reload(); }, child: const Text('Mark all read')),
        ]),
        body: PagedList(
          key: _list,
          fetch: (p) async => Map.from(await Api.instance.get('/notifications', query: {'page': p})),
          empty: 'No notifications',
          itemBuilder: (c, n) {
            final unread = n['is_read'] == 0;
            final isReq = ['emergency_request', 'donor_accepted', 'request_update', 'chain'].contains(n['type']) && n['ref_id'] != null;
            return Card(
              color: unread ? _c(n['priority']).withOpacity(.06) : null,
              child: ListTile(
                leading: Icon(n['priority'] == 'critical' ? Icons.emergency : n['type'] == 'message' ? Icons.chat_bubble_outline : Icons.notifications_active_outlined, color: _c(n['priority'])),
                title: Text(n['title'], style: TextStyle(fontWeight: unread ? FontWeight.w700 : FontWeight.w500)),
                subtitle: Text('${n['body'] ?? ''}'),
                onTap: () async {
                  Api.instance.post('/notifications/${n['notification_id']}/read');
                  setState(() => n['is_read'] = 1);
                  if (isReq) Navigator.push(context, MaterialPageRoute(builder: (_) => RequestDetailScreen(id: n['ref_id'])));
                },
              ),
            );
          },
        ),
      );
}
