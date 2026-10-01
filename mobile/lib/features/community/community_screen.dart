import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../core/api.dart';
import '../../core/session.dart';
import '../../core/ui.dart';
import '../ratings/rating_widget.dart';

class CommunityScreen extends StatefulWidget {
  const CommunityScreen({super.key});
  @override
  State<CommunityScreen> createState() => _CommunityScreenState();
}

class _CommunityScreenState extends State<CommunityScreen> {
  final _list = GlobalKey<PagedListState>();
  late final Session _s = context.read<Session>();

  @override
  void initState() {
    super.initState();
    _s.socket
      ?..emit('feed:join')
      ..on('post:counts', _counts)
      ..on('post:new', _newPost);
  }

  void _counts(dynamic d) {
    final st = _list.currentState;
    if (st == null || d is! Map) return;
    for (final p in st.items) {
      if (p['post_id'] == d['post_id']) {
        p['likes'] = d['likes'];
        p['dislikes'] = d['dislikes'];
        p['comments'] = d['comments'];
      }
    }
    if (mounted) setState(() {});
  }

  void _newPost(dynamic d) {
    final st = _list.currentState;
    if (st == null || d is! Map || d['user_id'] == _s.userId) return;
    if (!st.items.any((p) => p['post_id'] == d['post_id'])) st.prepend(Map.from(d));
  }

  @override
  void dispose() {
    _s.socket
      ?..emit('feed:leave')
      ..off('post:counts', _counts)
      ..off('post:new', _newPost);
    super.dispose();
  }

  Future<void> _compose() async {
    final r = await showModalBottomSheet<Map>(context: context, isScrollControlled: true, builder: (_) => const _Composer());
    if (r != null) _list.currentState?.prepend(r);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.transparent,
        body: PagedList(key: _list, fetch: (p) async => Map.from(await Api.instance.get('/community/posts', query: {'page': p})), itemBuilder: (c, p) => PostCard(p, key: ValueKey(p['post_id'])), empty: 'No posts yet. Be the first to share!'),
        floatingActionButton: FloatingActionButton(backgroundColor: brand, foregroundColor: Colors.white, onPressed: _compose, child: const Icon(Icons.edit)),
      );
}

class _Composer extends StatefulWidget {
  const _Composer();
  @override
  State<_Composer> createState() => _ComposerState();
}

class _ComposerState extends State<_Composer> {
  final _t = TextEditingController();
  String? _imageUrl;
  bool _busy = false;

  Future<void> _pick() async {
    final f = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1280, imageQuality: 80);
    if (f == null) return;
    setState(() => _busy = true);
    try {
      final bytes = await f.readAsBytes();
      final r = await Api.instance.post('/uploads', {'data': 'data:image/jpeg;base64,${base64Encode(bytes)}', 'folder': 'posts'});
      setState(() => _imageUrl = r['url']);
    } catch (e) {
      if (mounted) toast(context, '$e', error: true);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _generate() async {
    setState(() => _busy = true);
    try {
      final r = await Api.instance.post('/ai/awareness-post', {'topic': _t.text.isEmpty ? 'why donating blood matters' : _t.text});
      _t.text = r['text'];
    } catch (e) {
      if (mounted) toast(context, '$e', error: true);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _post() async {
    if (_t.text.trim().isEmpty) return;
    setState(() => _busy = true);
    try {
      final p = await Api.instance.post('/community/posts', {'body': _t.text, 'image_url': _imageUrl});
      if (mounted) Navigator.pop(context, Map.from(p));
    } catch (e) {
      if (mounted) toast(context, '$e', error: true);
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ai = context.read<Session>().on('aiAssistant');
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(context).viewInsets.bottom + 16),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: _t, autofocus: true, maxLines: 4, decoration: const InputDecoration(hintText: 'Share something to inspire donors...')),
        if (_imageUrl != null) Padding(padding: const EdgeInsets.only(top: 8), child: ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.network(_imageUrl!, height: 120))),
        const SizedBox(height: 8),
        Row(children: [
          IconButton(onPressed: _busy ? null : _pick, icon: const Icon(Icons.image_outlined)),
          if (ai) TextButton.icon(onPressed: _busy ? null : _generate, icon: const Icon(Icons.auto_awesome), label: const Text('AI suggest')),
          const Spacer(),
          FilledButton(style: FilledButton.styleFrom(minimumSize: const Size(90, 44)), onPressed: _busy ? null : _post, child: const Text('Post')),
        ]),
      ]),
    );
  }
}

class PostCard extends StatefulWidget {
  final Map p;
  const PostCard(this.p, {super.key});
  @override
  State<PostCard> createState() => _PostCardState();
}

class _PostCardState extends State<PostCard> {
  Map get p => widget.p;

  Future<void> _react(String r) async {
    // Optimistic update; the server's live count then overrides it
    final prev = p['my_reaction'];
    setState(() {
      if (prev == 'like') p['likes'] = (p['likes'] ?? 1) - 1;
      if (prev == 'dislike') p['dislikes'] = (p['dislikes'] ?? 1) - 1;
      if (prev == r) {
        p['my_reaction'] = null;
      } else {
        p['my_reaction'] = r;
        p[r == 'like' ? 'likes' : 'dislikes'] = (p[r == 'like' ? 'likes' : 'dislikes'] ?? 0) + 1;
      }
    });
    try {
      final res = await Api.instance.post('/community/posts/${p['post_id']}/react', {'reaction': r});
      setState(() {
        p['likes'] = res['likes'];
        p['dislikes'] = res['dislikes'];
        p['my_reaction'] = res['my_reaction'];
      });
    } catch (e) {
      if (mounted) toast(context, '$e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.read<Session>();
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            CircleAvatar(backgroundColor: brand.withOpacity(.12), child: Text('${p['name']}'[0].toUpperCase(), style: const TextStyle(color: brand, fontWeight: FontWeight.w700))),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(p['name'], style: const TextStyle(fontWeight: FontWeight.w700)), Text(fmtDate(p['created_at']), style: TextStyle(color: Colors.grey.shade600, fontSize: 11))])),
          ]),
          const SizedBox(height: 10),
          Text(p['body']),
          if (p['image_url'] != null) Padding(padding: const EdgeInsets.only(top: 10), child: ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.network(p['image_url'], fit: BoxFit.cover, width: double.infinity, errorBuilder: (_, __, ___) => const SizedBox()))),
          const SizedBox(height: 6),
          Row(children: [
            _btn(Icons.thumb_up_alt, Icons.thumb_up_alt_outlined, '${p['likes'] ?? 0}', p['my_reaction'] == 'like', () => _react('like')),
            _btn(Icons.thumb_down_alt, Icons.thumb_down_alt_outlined, '${p['dislikes'] ?? 0}', p['my_reaction'] == 'dislike', () => _react('dislike')),
            _btn(Icons.chat_bubble, Icons.chat_bubble_outline, '${p['comments'] ?? 0}', false, () => showModalBottomSheet(context: context, isScrollControlled: true, builder: (_) => CommentsSheet(postId: p['post_id']))),
          ]),
          if (s.on('ratings')) RatingWidget(targetType: 'post', targetId: p['post_id']),
        ]),
      ),
    );
  }

  Widget _btn(IconData on, IconData off, String n, bool active, VoidCallback f) => TextButton.icon(onPressed: f, icon: AnimatedScale(scale: active ? 1.2 : 1, duration: const Duration(milliseconds: 150), child: Icon(active ? on : off, size: 20, color: active ? brand : Colors.grey.shade700)), label: Text(n, style: TextStyle(color: active ? brand : Colors.grey.shade700)));
}

/// Live comments: new comments from anyone appear instantly via Socket.IO, no refresh.
class CommentsSheet extends StatefulWidget {
  final int postId;
  const CommentsSheet({super.key, required this.postId});
  @override
  State<CommentsSheet> createState() => _CommentsSheetState();
}

class _CommentsSheetState extends State<CommentsSheet> {
  final _t = TextEditingController();
  final _list = GlobalKey<PagedListState>();
  late final Session _s = context.read<Session>();

  @override
  void initState() {
    super.initState();
    _s.socket
      ?..emit('post:join', widget.postId)
      ..on('comment:new', _onNew);
  }

  void _onNew(dynamic c) {
    if (c is Map && c['post_id'] == widget.postId && c['user_id'] != _s.userId) _list.currentState?.prepend(Map.from(c));
  }

  @override
  void dispose() {
    _s.socket
      ?..emit('post:leave', widget.postId)
      ..off('comment:new', _onNew);
    super.dispose();
  }

  Future<void> _send() async {
    final t = _t.text.trim();
    if (t.isEmpty) return;
    _t.clear();
    try {
      final c = await Api.instance.post('/community/posts/${widget.postId}/comments', {'body': t});
      _list.currentState?.prepend(Map.from(c));
    } catch (e) {
      if (mounted) toast(context, '$e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: SizedBox(
          height: MediaQuery.of(context).size.height * .65,
          child: Column(children: [
            const Padding(padding: EdgeInsets.all(14), child: Text('Comments', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
            Expanded(
              child: PagedList(
                key: _list,
                fetch: (p) async => Map.from(await Api.instance.get('/community/posts/${widget.postId}/comments', query: {'page': p, 'limit': 10})),
                itemBuilder: (c, m) => ListTile(dense: true, leading: CircleAvatar(radius: 16, child: Text('${m['name']}'[0].toUpperCase())), title: Text(m['name'], style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)), subtitle: Text(m['body'])),
                empty: 'No comments yet',
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Row(children: [
                Expanded(child: TextField(controller: _t, onSubmitted: (_) => _send(), decoration: const InputDecoration(hintText: 'Write a comment...'))),
                IconButton(onPressed: _send, icon: const Icon(Icons.send, color: brand)),
              ]),
            ),
          ]),
        ),
      );
}
