import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/api.dart';
import '../../core/session.dart';
import '../../core/ui.dart';

class ConversationsScreen extends StatefulWidget {
  const ConversationsScreen({super.key});
  @override
  State<ConversationsScreen> createState() => _ConversationsScreenState();
}

class _ConversationsScreenState extends State<ConversationsScreen> {
  List<Map>? _list;

  @override
  void initState() {
    super.initState();
    _load();
    context.read<Session>().socket?.on('chat:message', _onMsg);
  }

  void _onMsg(dynamic _) => _load();

  @override
  void dispose() {
    context.read<Session>().socket?.off('chat:message', _onMsg);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = List<Map>.from(await Api.instance.get('/chat/conversations'));
      if (mounted) setState(() => _list = r);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (_list == null) return const Center(child: CircularProgressIndicator());
    if (_list!.isEmpty) return const Center(child: Text('No conversations yet.\nOpen a donor or request to start chatting.', textAlign: TextAlign.center));
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(children: [
        for (final c in _list!)
          ListTile(
            leading: Stack(children: [
              CircleAvatar(backgroundColor: brand.withOpacity(.12), child: Text(c['name'][0].toUpperCase(), style: const TextStyle(color: brand, fontWeight: FontWeight.w700))),
              if (c['online'] == true) Positioned(right: 0, bottom: 0, child: Container(width: 12, height: 12, decoration: BoxDecoration(color: Colors.green, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)))),
            ]),
            title: Text(c['name'], style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text(c['last_message'], maxLines: 1, overflow: TextOverflow.ellipsis),
            trailing: (c['unread'] ?? 0) > 0 ? CircleAvatar(radius: 11, backgroundColor: brand, child: Text('${c['unread']}', style: const TextStyle(color: Colors.white, fontSize: 12))) : null,
            onTap: () async {
              await Navigator.push(context, MaterialPageRoute(builder: (_) => ChatScreen(userId: c['user_id'], name: c['name'])));
              _load();
            },
          ),
      ]),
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
  final _text = TextEditingController();
  final _scroll = ScrollController();
  final _msgs = <Map>[];
  bool _online = false, _typing = false, _loading = true;
  Timer? _typingTimer;
  late final Session _s = context.read<Session>();

  @override
  void initState() {
    super.initState();
    _load();
    _s.socket
      ?..on('chat:message', _onMsg)
      ..on('chat:typing', _onTyping)
      ..on('chat:read', _onRead)
      ..on('presence', _onPresence);
  }

  Future<void> _load() async {
    try {
      final r = await Api.instance.get('/chat/with/${widget.userId}', query: {'limit': 100});
      if (!mounted) return;
      setState(() {
        _msgs..clear()..addAll(List<Map>.from(r['data']));
        _online = r['user']?['online'] == true;
        _loading = false;
      });
      _toBottom();
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _toBottom() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.animateTo(_scroll.position.maxScrollExtent + 80, duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
      });

  void _onMsg(dynamic m) {
    if (m is! Map || !mounted) return;
    final mine = m['sender_id'] == _s.userId;
    final other = mine ? m['receiver_id'] : m['sender_id'];
    if (other != widget.userId) return;
    if (_msgs.any((x) => x['message_id'] == m['message_id'])) return;
    setState(() => _msgs.add(Map.from(m)));
    if (!mine) _s.socket?.emit('chat:read', {'from': widget.userId});
    _toBottom();
  }

  void _onTyping(dynamic d) {
    if (d is Map && d['from'] == widget.userId && mounted) setState(() => _typing = d['typing'] == true);
  }

  void _onRead(dynamic d) {
    if (d is Map && d['by'] == widget.userId && mounted) setState(() { for (final m in _msgs) { if (m['sender_id'] == _s.userId) m['status'] = 'read'; } });
  }

  void _onPresence(dynamic d) {
    if (d is Map && d['userId'] == widget.userId && mounted) setState(() => _online = d['online'] == true);
  }

  void _send() {
    final t = _text.text.trim();
    if (t.isEmpty) return;
    _text.clear();
    _s.socket?.emit('chat:send', {'to': widget.userId, 'body': t, 'request_id': widget.requestId});
    _s.socket?.emit('chat:typing', {'to': widget.userId, 'typing': false});
  }

  @override
  void dispose() {
    _s.socket
      ?..off('chat:message', _onMsg)
      ..off('chat:typing', _onTyping)
      ..off('chat:read', _onRead)
      ..off('presence', _onPresence);
    _typingTimer?.cancel();
    super.dispose();
  }

  IconData _tick(String s) => s == 'sent' ? Icons.check : Icons.done_all;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(widget.name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          Text(_typing ? 'typing...' : _online ? 'Online' : 'Offline', style: TextStyle(fontSize: 12, color: _online || _typing ? Colors.green : Colors.grey)),
        ]),
      ),
      body: Column(children: [
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.all(12),
                  itemCount: _msgs.length,
                  itemBuilder: (c, i) {
                    final m = _msgs[i];
                    final mine = m['sender_id'] == _s.userId;
                    return Align(
                      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.symmetric(vertical: 3),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * .75),
                        decoration: BoxDecoration(color: mine ? brand : Colors.white, borderRadius: BorderRadius.circular(16), border: mine ? null : Border.all(color: Colors.grey.shade200)),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                          Text(m['body'], style: TextStyle(color: mine ? Colors.white : Colors.black87)),
                          Row(mainAxisSize: MainAxisSize.min, children: [
                            Text(fmtDate(m['created_at']).split(', ').last, style: TextStyle(fontSize: 10, color: mine ? Colors.white70 : Colors.grey)),
                            if (mine) ...[const SizedBox(width: 4), Icon(_tick(m['status']), size: 13, color: m['status'] == 'read' ? Colors.lightBlueAccent : Colors.white70)],
                          ]),
                        ]),
                      ),
                    );
                  },
                ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 4, 10, 8),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: _text,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _send(),
                  onChanged: (_) {
                    _s.socket?.emit('chat:typing', {'to': widget.userId, 'typing': true});
                    _typingTimer?.cancel();
                    _typingTimer = Timer(const Duration(seconds: 2), () => _s.socket?.emit('chat:typing', {'to': widget.userId, 'typing': false}));
                  },
                  decoration: InputDecoration(hintText: 'Message', filled: true, fillColor: Colors.white, border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none)),
                ),
              ),
              const SizedBox(width: 8),
              CircleAvatar(backgroundColor: brand, child: IconButton(icon: const Icon(Icons.send, color: Colors.white, size: 20), onPressed: _send)),
            ]),
          ),
        ),
      ]),
    );
  }
}
