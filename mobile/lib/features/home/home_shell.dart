import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/i18n.dart';
import '../../core/notifier.dart';
import '../../core/session.dart';
import '../../core/widgets.dart';
import '../chat/chat_screens.dart';
import '../community/community_screen.dart';
import '../donors/donor_screens.dart';
import '../notifications/notifications_screen.dart';
import '../profile/profile_screen.dart';
import '../requests/request_screens.dart';

class _Tab {
  final String id, label, title;
  final IconData icon, activeIcon;
  final Widget Function() build;
  const _Tab(this.id, this.label, this.icon, this.activeIcon, this.build, {String? title}) : title = title ?? label;
}

/// Bottom navigation is built from the server's feature flags (modules.json),
/// so a disabled module simply disappears from the app.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  String _current = 'requests';
  final _visited = <String>{};

  late final Session _session;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _session = context.read<Session>()
      ..foreground = true
      ..onForegroundNotification = _showBanner;
    // Tapping a system notification opens the request or chat it is about.
    Notifier.onTap = (type, refId) {
      final nav = navigatorKey.currentContext;
      if (nav != null) openNotificationTarget(nav, type, refId);
    };
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Notifier.flushPendingTap();
      Notifier.requestPermission();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _session.onForegroundNotification = null;
    Notifier.onTap = null;
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _session.foreground = state == AppLifecycleState.resumed;
    if (state == AppLifecycleState.resumed) _session.refreshUnread();
  }

  /// A notification that arrives while the app is open: short banner with a "View" action.
  void _showBanner(Map n) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(localizedNotification(context, n, 'title'), maxLines: 2, overflow: TextOverflow.ellipsis),
          duration: const Duration(seconds: 5),
          action: SnackBarAction(
            label: context.tr('common.view'),
            onPressed: () => openNotificationTarget(context, '${n['type']}', (n['ref_id'] as num?)?.toInt()),
          ),
        ),
      );
  }

  List<_Tab> _tabs(Session s) => [
    if (s.on('requests'))
      _Tab(
        'requests',
        'nav.requests',
        Icons.water_drop_outlined,
        Icons.water_drop_rounded,
        () => const RequestsScreen(),
      ),
    if (s.on('search'))
      _Tab(
        'search',
        'nav.donors',
        Icons.person_search_outlined,
        Icons.person_search_rounded,
        () => const DonorSearchScreen(),
      ),
    if (s.on('community'))
      _Tab(
        'community',
        'nav.feed',
        Icons.forum_outlined,
        Icons.forum_rounded,
        () => const CommunityScreen(),
        title: 'nav.community',
      ),
    if (s.on('chat'))
      _Tab(
        'chat',
        'nav.chat',
        Icons.chat_bubble_outline_rounded,
        Icons.chat_bubble_rounded,
        () => const ConversationsScreen(),
      ),
    _Tab('me', 'nav.me', Icons.person_outline_rounded, Icons.person_rounded, () => const ProfileScreen()),
  ];

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    final tabs = _tabs(s);
    var index = tabs.indexWhere((t) => t.id == _current);
    if (index < 0) index = 0;
    final tab = tabs[index];
    _visited.add(tab.id);

    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr(tab.title)),
        actions: [
          if (s.on('notifications'))
            IconButton(
              tooltip: context.tr('nav.notifications'),
              icon: Badge(
                isLabelVisible: s.unread > 0,
                label: Text(context.digits(s.unread > 99 ? '99+' : s.unread)),
                child: const Icon(Icons.notifications_none_rounded),
              ),
              onPressed: () async {
                await push(context, const NotificationsScreen());
                s.refreshUnread();
              },
            ),
          const Gap(8),
        ],
      ),
      // Tabs keep their state; each one is built the first time it is opened.
      body: IndexedStack(
        index: index,
        children: [
          for (final t in tabs)
            _visited.contains(t.id) ? KeyedSubtree(key: ValueKey(t.id), child: t.build()) : const SizedBox.shrink(),
        ],
      ),
      bottomNavigationBar: tabs.length < 2
          ? null
          : NavigationBar(
              selectedIndex: index,
              onDestinationSelected: (i) => setState(() => _current = tabs[i].id),
              destinations: [
                for (final t in tabs)
                  NavigationDestination(
                    icon: Icon(t.icon),
                    selectedIcon: Icon(t.activeIcon),
                    label: context.tr(t.label),
                  ),
              ],
            ),
      floatingActionButton: tab.id == 'requests'
          ? FloatingActionButton.extended(
              onPressed: () => push(context, const CreateRequestScreen()),
              icon: const Icon(Icons.add_rounded),
              label: Text(context.tr('request.new')),
            )
          : null,
    );
  }
}
