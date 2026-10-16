import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

class ConversationsScreen extends StatefulWidget {
  const ConversationsScreen({super.key});

  @override
  State<ConversationsScreen> createState() => _ConversationsScreenState();
}

class _ConversationsScreenState extends State<ConversationsScreen> {
  late final Session _session;
  List<Map>? _items;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _session = context.read<Session>()
      ..listen('chat:message', _onChange)
      ..listen('presence', _onChange);
    _load();
  }

  @override
  void dispose() {
    _session
      ..unlisten('chat:message', _onChange)
      ..unlisten('presence', _onChange);
    super.dispose();
  }

  void _onChange(dynamic _) => _load();

  Future<void> _load() async {
    try {
      final r = List<Map>.from(await Api.instance.get('/chat/conversations') as List);
      if (!mounted) return;
      setState(() {
        _items = r;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    if (items == null) {
      return _error == null
          ? const StateView.loading()
          : StateView(
              icon: Icons.cloud_off_rounded,
              title: context.tr('error.loadFailed'),
              message: errorText(context, _error!),
              actionLabel: context.tr('common.retry'),
              onAction: _load,
            );
    }
    if (items.isEmpty) {
      return StateView(
        icon: Icons.chat_bubble_outline_rounded,
        title: context.tr('chat.empty'),
        message: context.tr('chat.emptyHint'),
      );
    }
    final p = context.palette;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(vertical: 4),
        itemCount: items.length,
        separatorBuilder: (_, _) => const Divider(indent: 76),
        itemBuilder: (context, i) {
          final c = items[i];
          final unread = (c['unread'] as num?)?.toInt() ?? 0;
          return ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            leading: Avatar(c['name'], size: 48, imageUrl: c['profile_image'] as String?, online: c['online'] == true),
            title: Row(
              children: [
                Expanded(
                  child: Text(
                    '${c['name']}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: unread > 0 ? FontWeight.w700 : FontWeight.w600),
                  ),
                ),
                Text(timeAgo(context, c['last_at']), style: context.text.bodySmall?.copyWith(color: p.muted)),
              ],
            ),
            subtitle: Row(
              children: [
                Expanded(
                  child: Text(
                    '${c['last_message']}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: unread > 0 ? context.colors.onSurface : p.muted),
                  ),
                ),
                if (unread > 0) Badge(label: Text(context.digits(unread))),
              ],
            ),
            onTap: () async {
              await push(context, ChatScreen(userId: (c['user_id'] as num).toInt(), name: '${c['name']}'));
              _load();
            },
          );
        },
      ),
    );
  }
}

class ChatScreen extends StatefulWidget {
  final int userId;
  final String name;
  final int? requestId;

  const ChatScreen({super.key, required this.userId, required this.name, this.requestId});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  late final Session _session;
  final _text = TextEditingController();
  final _messages = <Map>[]; // newest first (list is reversed)
  bool _online = false, _typing = false, _loading = true, _sending = false;
  String? _loadedName;

  String get _title => (_loadedName ?? '').isNotEmpty ? _loadedName! : widget.name;
  Object? _error;
  Timer? _typingTimer;

  @override
  void initState() {
    super.initState();
    _session = context.read<Session>()
      ..listen('chat:message', _onMessage)
      ..listen('chat:typing', _onTyping)
      ..listen('chat:read', _onRead)
      ..listen('presence', _onPresence);
    _load();
  }

  @override
  void dispose() {
    _session
      ..unlisten('chat:message', _onMessage)
      ..unlisten('chat:typing', _onTyping)
      ..unlisten('chat:read', _onRead)
      ..unlisten('presence', _onPresence)
      ..emit('chat:typing', {'to': widget.userId, 'typing': false});
    _typingTimer?.cancel();
    _text.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await Api.instance.get('/chat/with/${widget.userId}', query: {'limit': 100});
      if (!mounted) return;
      setState(() {
        _messages
          ..clear()
          ..addAll(List<Map>.from(r['data'] as List).reversed);
        _online = r['user']?['online'] == true;
        _loadedName = r['user']?['name'] as String?;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e;
      });
    }
  }

  void _onMessage(dynamic m) {
    if (m is! Map || !mounted) return;
    final mine = m['sender_id'] == _session.userId;
    final other = mine ? m['receiver_id'] : m['sender_id'];
    if (other != widget.userId) return;
    if (_messages.any((x) => x['message_id'] == m['message_id'])) return;
    setState(() {
      _messages.insert(0, Map.from(m));
      if (!mine) _typing = false;
    });
    if (!mine) _session.emit('chat:read', {'from': widget.userId});
  }

  void _onTyping(dynamic d) {
    if (d is Map && d['from'] == widget.userId && mounted) setState(() => _typing = d['typing'] == true);
  }

  void _onRead(dynamic d) {
    if (d is! Map || d['by'] != widget.userId || !mounted) return;
    setState(() {
      for (final m in _messages) {
        if (m['sender_id'] == _session.userId) m['status'] = 'read';
      }
    });
  }

  void _onPresence(dynamic d) {
    if (d is Map && d['userId'] == widget.userId && mounted) setState(() => _online = d['online'] == true);
  }

  void _onTextChanged(String _) {
    _session.emit('chat:typing', {'to': widget.userId, 'typing': true});
    _typingTimer?.cancel();
    _typingTimer = Timer(
      const Duration(seconds: 2),
      () => _session.emit('chat:typing', {'to': widget.userId, 'typing': false}),
    );
  }

  Future<void> _send() async {
    final body = _text.text.trim();
    if (body.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      final m = await Api.instance.post('/chat/send', {
        'to': widget.userId,
        'body': body,
        'request_id': widget.requestId,
      });
      _text.clear();
      _session.emit('chat:typing', {'to': widget.userId, 'typing': false});
      if (mounted && !_messages.any((x) => x['message_id'] == m['message_id'])) {
        setState(() => _messages.insert(0, Map.from(m as Map)));
      }
    } catch (e) {
      if (mounted) toast(context, errorText(context, e), error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final status = _typing ? context.tr('chat.typing') : context.tr(_online ? 'chat.online' : 'chat.offline');
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            Avatar(_title, size: 38, online: _online),
            const Gap(12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_title, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.titleMedium),
                  Text(
                    status,
                    style: context.text.bodySmall?.copyWith(color: _online || _typing ? p.success : p.muted),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: _loading
                ? const StateView.loading()
                : _error != null && _messages.isEmpty
                ? StateView(
                    icon: Icons.cloud_off_rounded,
                    title: context.tr('error.loadFailed'),
                    actionLabel: context.tr('common.retry'),
                    onAction: _load,
                  )
                : _messages.isEmpty
                ? StateView(icon: Icons.waving_hand_outlined, title: context.tr('chat.sayHello'))
                : ListView.builder(
                    reverse: true,
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
                    itemCount: _messages.length,
                    itemBuilder: (_, i) {
                      final m = _messages[i];
                      final mine = m['sender_id'] == _session.userId;
                      final grouped = i + 1 < _messages.length && _messages[i + 1]['sender_id'] == m['sender_id'];
                      return _Bubble(message: m, mine: mine, tight: grouped);
                    },
                  ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              color: context.colors.surface,
              border: Border(top: BorderSide(color: p.border)),
            ),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _text,
                        minLines: 1,
                        maxLines: 4,
                        textCapitalization: TextCapitalization.sentences,
                        onChanged: _onTextChanged,
                        decoration: InputDecoration(
                          hintText: context.tr('chat.hint'),
                          filled: true,
                          fillColor: p.subtle,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24),
                            borderSide: BorderSide.none,
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24),
                            borderSide: BorderSide.none,
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                    const Gap(8),
                    IconButton.filled(
                      tooltip: context.tr('chat.send'),
                      onPressed: _sending ? null : _send,
                      icon: _sending
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.arrow_upward_rounded),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  final Map message;
  final bool mine;
  final bool tight;

  const _Bubble({required this.message, required this.mine, required this.tight});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final bg = mine ? context.colors.primary : p.subtle;
    final fg = mine ? context.colors.onPrimary : context.colors.onSurface;
    final meta = mine ? Colors.white.withValues(alpha: .75) : p.muted;
    final read = message['status'] == 'read';
    const r = Radius.circular(18);
    const small = Radius.circular(6);
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: EdgeInsets.only(top: tight ? 2 : 10),
        padding: const EdgeInsets.fromLTRB(14, 9, 12, 7),
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * .76),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.only(
            topLeft: r,
            topRight: r,
            bottomLeft: mine ? r : small,
            bottomRight: mine ? small : r,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text('${message['body']}', style: TextStyle(color: fg, fontSize: 15, height: 1.35)),
            const Gap(3),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(fmtTime(context, message['created_at']), style: TextStyle(fontSize: 11, color: meta)),
                if (mine) ...[
                  const Gap(4),
                  Icon(
                    message['status'] == 'sent' ? Icons.check_rounded : Icons.done_all_rounded,
                    size: 14,
                    color: read ? const Color(0xFF7DD3FC) : meta,
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
