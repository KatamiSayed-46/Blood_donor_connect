import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/session.dart';
import '../../core/ui.dart';
import '../ai/ai_screen.dart';
import '../awareness/awareness_screen.dart';
import '../chat/chat_screens.dart';
import '../community/community_screen.dart';
import '../donors/donor_screens.dart';
import '../notifications/notifications_screen.dart';
import '../profile/profile_screen.dart';
import '../requests/request_screens.dart';

class _Tab {
  final String module, label;
  final IconData icon;
  final Widget Function() build;
  _Tab(this.module, this.label, this.icon, this.build);
}

/// Bottom navigation is built from the backend feature flags (modules.json),
/// so a disabled module simply disappears from the app.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _i = 0;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    final tabs = <_Tab>[
      if (s.on('requests')) _Tab('requests', 'Requests', Icons.bloodtype_outlined, () => const RequestsScreen()),
      if (s.on('search')) _Tab('search', 'Donors', Icons.search, () => const DonorSearchScreen()),
      if (s.on('community')) _Tab('community', 'Community', Icons.forum_outlined, () => const CommunityScreen()),
      if (s.on('chat')) _Tab('chat', 'Chat', Icons.chat_bubble_outline, () => const ConversationsScreen()),
      _Tab('profile', 'Profile', Icons.person_outline, () => const ProfileScreen()),
    ];
    if (_i >= tabs.length) _i = 0;
    final tab = tabs[_i];
    return Scaffold(
      appBar: AppBar(
        title: Text(tab.label, style: const TextStyle(fontWeight: FontWeight.w700)),
        actions: [
          if (s.on('awareness')) IconButton(tooltip: 'Learn', icon: const Icon(Icons.play_circle_outline), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AwarenessScreen()))),
          if (s.on('aiAssistant')) IconButton(tooltip: 'Assistant', icon: const Icon(Icons.smart_toy_outlined), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AiScreen()))),
          if (s.on('notifications'))
            IconButton(
              tooltip: 'Notifications',
              icon: Badge(isLabelVisible: s.unread > 0, label: Text('${s.unread}'), child: const Icon(Icons.notifications_outlined)),
              onPressed: () async {
                await Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen()));
                s.refreshUnread();
              },
            ),
        ],
      ),
      body: AnimatedSwitcher(duration: const Duration(milliseconds: 250), child: KeyedSubtree(key: ValueKey(tab.module), child: tab.build())),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _i,
        onDestinationSelected: (i) => setState(() => _i = i),
        destinations: [for (final t in tabs) NavigationDestination(icon: Icon(t.icon), label: t.label)],
      ),
      floatingActionButton: tab.module == 'requests'
          ? FloatingActionButton.extended(
              backgroundColor: brand,
              foregroundColor: Colors.white,
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CreateRequestScreen())),
              icon: const Icon(Icons.add),
              label: const Text('Request blood'),
            )
          : null,
    );
  }
}
