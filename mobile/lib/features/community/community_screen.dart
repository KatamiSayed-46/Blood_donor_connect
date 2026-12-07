import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../ratings/rating_widget.dart';

class CommunityScreen extends StatefulWidget {
  const CommunityScreen({super.key});

  @override
  State<CommunityScreen> createState() => _CommunityScreenState();
}

class _CommunityScreenState extends State<CommunityScreen> {
  final _list = GlobalKey<PagedListState>();
  late final Session _session;

  @override
  void initState() {
    super.initState();
    _session = context.read<Session>()
      ..joinRoom('feed')
      ..listen('post:counts', _onCounts)
      ..listen('post:new', _onNewPost)
      ..listen('post:removed', _onRemoved);
  }

  @override
  void dispose() {
    _session
      ..leaveRoom('feed')
      ..unlisten('post:counts', _onCounts)
      ..unlisten('post:new', _onNewPost)
      ..unlisten('post:removed', _onRemoved);
    super.dispose();
  }

  // Live like/dislike/comment counts from other users, without refreshing.
  void _onCounts(dynamic d) {
    if (d is! Map) return;
    _list.currentState?.update(
      (p) => p['post_id'] == d['post_id'],
      (p) => p
        ..['likes'] = d['likes']
        ..['dislikes'] = d['dislikes']
        ..['comments'] = d['comments'],
    );
  }

  void _onNewPost(dynamic d) {
    final list = _list.currentState;
    if (list == null || d is! Map || d['user_id'] == _session.userId) return;
    if (!list.items.any((p) => p['post_id'] == d['post_id'])) list.prepend(Map.from(d));
  }

  void _onRemoved(dynamic d) {
    if (d is Map) _list.currentState?.removeWhere((p) => p['post_id'] == d['post_id']);
  }

  Future<void> _compose() async {
    final post = await showModalBottomSheet<Map>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _Composer(),
    );
    if (post != null) _list.currentState?.prepend(post);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.transparent,
    body: PagedList(
      key: _list,
      fetch: (page) async => Map.from(await Api.instance.get('/community/posts', query: {'page': page})),
      itemBuilder: (_, p) => PostCard(
        p,
        key: ValueKey(p['post_id']),
        onRemoved: () => _list.currentState?.removeWhere((x) => x['post_id'] == p['post_id']),
      ),
      emptyIcon: Icons.forum_outlined,
      emptyTitle: context.tr('community.empty'),
      emptyMessage: context.tr('community.emptyHint'),
    ),
    floatingActionButton: FloatingActionButton(
      tooltip: context.tr('community.newPost'),
      onPressed: _compose,
      child: const Icon(Icons.edit_outlined),
    ),
  );
}

class _Composer extends StatefulWidget {
  const _Composer();

  @override
  State<_Composer> createState() => _ComposerState();
}

class _ComposerState extends State<_Composer> {
  final _text = TextEditingController();
  String? _imageUrl;
  bool _uploading = false, _generating = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1280, imageQuality: 80);
    if (file == null || !mounted) return;
    setState(() => _uploading = true);
    try {
      final bytes = await file.readAsBytes();
      final r = await Api.instance.post('/uploads', {
        'data': 'data:image/jpeg;base64,${base64Encode(bytes)}',
        'folder': 'posts',
      });
      if (mounted) setState(() => _imageUrl = r['url'] as String?);
    } catch (e) {
      if (mounted) toast(context, errorText(context, e), error: true);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _suggest() async {
    setState(() => _generating = true);
    try {
      final r = await Api.instance.post('/ai/awareness-post', {
        'topic': _text.text.trim().isEmpty ? 'why donating blood matters' : _text.text.trim(),
        'lang': context.lang,
      });
      _text.text = '${r['text']}';
      if (r['source'] == 'offline' && mounted) toast(context, context.tr('ai.offlineLabel'));
    } catch (e) {
      if (mounted) toast(context, errorText(context, e), error: true);
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  Future<void> _post() async {
    if (_text.text.trim().isEmpty) {
      toast(context, context.tr('community.writeSomething'), error: true);
      return;
    }
    final post = await Api.instance.post('/community/posts', {'body': _text.text.trim(), 'image_url': _imageUrl});
    if (mounted) Navigator.pop(context, Map.from(post as Map));
  }

  @override
  Widget build(BuildContext context) {
    final ai = context.read<Session>().on('aiAssistant');
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(context).viewInsets.bottom + 16),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(context.tr('community.newPost'), style: context.text.titleLarge),
            const Gap(16),
            TextField(
              controller: _text,
              autofocus: true,
              minLines: 3,
              maxLines: 8,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(hintText: context.tr('community.composeHint')),
            ),
            if (_imageUrl != null) ...[
              const Gap(12),
              Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Image.network(_imageUrl!, height: 140, width: double.infinity, fit: BoxFit.cover),
                  ),
                  Positioned(
                    top: 6,
                    right: 6,
                    child: IconButton.filledTonal(
                      onPressed: () => setState(() => _imageUrl = null),
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
                  ),
                ],
              ),
            ],
            const Gap(12),
            Row(
              children: [
                IconButton(
                  tooltip: context.tr('community.addPhoto'),
                  onPressed: _uploading ? null : _pickImage,
                  icon: _uploading
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.image_outlined),
                ),
                if (ai)
                  TextButton.icon(
                    onPressed: _generating ? null : _suggest,
                    icon: _generating
                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.auto_awesome_outlined, size: 18),
                    label: Text(context.tr('community.aiSuggest')),
                  ),
                const Spacer(),
                AsyncButton(label: context.tr('community.post'), expand: false, onPressed: _post),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class PostCard extends StatefulWidget {
  final Map post;
  final VoidCallback onRemoved;

  const PostCard(this.post, {super.key, required this.onRemoved});

  @override
  State<PostCard> createState() => _PostCardState();
}

class _PostCardState extends State<PostCard> {
  Map get p => widget.post;

  int _n(String key) => (p[key] as num?)?.toInt() ?? 0;

  Future<void> _react(String reaction) async {
    final previous = p['my_reaction'];
    // Optimistic update; the server response (and live counts) then confirm it.
    setState(() {
      if (previous == 'like') p['likes'] = _n('likes') - 1;
      if (previous == 'dislike') p['dislikes'] = _n('dislikes') - 1;
      if (previous == reaction) {
        p['my_reaction'] = null;
      } else {
        p['my_reaction'] = reaction;
        final key = reaction == 'like' ? 'likes' : 'dislikes';
        p[key] = _n(key) + 1;
      }
    });
    try {
      final r = await Api.instance.post('/community/posts/${p['post_id']}/react', {'reaction': reaction});
      if (!mounted) return;
      setState(() {
        p['likes'] = r['likes'];
        p['dislikes'] = r['dislikes'];
        p['my_reaction'] = r['my_reaction'];
      });
    } catch (e) {
      if (mounted) toast(context, errorText(context, e), error: true);
    }
  }

  Future<void> _menu(String action) async {
    if (action == 'delete') {
      final ok = await confirm(
        context,
        title: context.tr('community.deleteTitle'),
        confirmLabel: context.tr('common.delete'),
        destructive: true,
      );
      if (!ok) return;
      await Api.instance.delete('/community/posts/${p['post_id']}');
      widget.onRemoved();
    } else {
      final reason = await promptText(
        context,
        title: context.tr('report.title'),
        hint: context.tr('report.hint'),
        confirmLabel: context.tr('report.send'),
      );
      if (reason == null || reason.isEmpty) return;
      await Api.instance.post('/community/report', {
        'target_type': 'post',
        'target_id': p['post_id'],
        'reason': reason,
      });
      if (mounted) toast(context, context.tr('report.thanks'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = context.read<Session>();
    final palette = context.palette;
    final mine = p['user_id'] == session.userId || session.isAdmin;
    final rating = (p['rating'] as num?)?.toDouble();
    return SurfaceCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Avatar(p['name'], size: 40, imageUrl: p['profile_image'] as String?),
              const Gap(12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${p['name']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text(
                      timeAgo(context, p['created_at']),
                      style: context.text.bodySmall?.copyWith(color: palette.muted),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                icon: Icon(Icons.more_horiz_rounded, color: palette.muted),
                onSelected: (v) => guard(context, () => _menu(v)),
                itemBuilder: (_) => [
                  if (mine) PopupMenuItem(value: 'delete', child: Text(context.tr('common.delete'))),
                  if (!mine && session.on('community'))
                    PopupMenuItem(value: 'report', child: Text(context.tr('report.title'))),
                ],
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 10, 8, 0),
            child: Text('${p['body']}', style: context.text.bodyLarge?.copyWith(height: 1.45)),
          ),
          if (p['image_url'] != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 12, 8, 0),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Image.network(
                  '${p['image_url']}',
                  width: double.infinity,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            ),
          const Gap(4),
          Row(
            children: [
              _Action(
                icon: Icons.thumb_up_alt_outlined,
                activeIcon: Icons.thumb_up_alt_rounded,
                count: _n('likes'),
                active: p['my_reaction'] == 'like',
                tooltip: context.tr('community.like'),
                onTap: () => _react('like'),
              ),
              _Action(
                icon: Icons.thumb_down_alt_outlined,
                activeIcon: Icons.thumb_down_alt_rounded,
                count: _n('dislikes'),
                active: p['my_reaction'] == 'dislike',
                tooltip: context.tr('community.dislike'),
                onTap: () => _react('dislike'),
              ),
              _Action(
                icon: Icons.mode_comment_outlined,
                activeIcon: Icons.mode_comment_rounded,
                count: _n('comments'),
                active: false,
                tooltip: context.tr('community.comments'),
                onTap: () => showModalBottomSheet(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => CommentsSheet(postId: (p['post_id'] as num).toInt()),
                ),
              ),
              const Spacer(),
              if (session.on('ratings'))
                TextButton.icon(
                  onPressed: () => showModalBottomSheet(
                    context: context,
                    builder: (_) => SafeArea(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              child: Text(context.tr('rating.ratePost'), style: context.text.titleLarge),
                            ),
                            const Gap(12),
                            RatingWidget(targetType: 'post', targetId: (p['post_id'] as num).toInt()),
                          ],
                        ),
                      ),
                    ),
                  ),
                  icon: const Icon(Icons.star_rounded, size: 18, color: Color(0xFFF5A524)),
                  label: Text(
                    rating == null ? context.tr('rating.rate') : context.digits(rating.toStringAsFixed(1)),
                    style: TextStyle(color: palette.muted),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Action extends StatelessWidget {
  final IconData icon, activeIcon;
  final int count;
  final bool active;
  final String tooltip;
  final VoidCallback onTap;

  const _Action({
    required this.icon,
    required this.activeIcon,
    required this.count,
    required this.active,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = active ? context.colors.primary : context.palette.muted;
    return Tooltip(
      message: tooltip,
      child: TextButton.icon(
        onPressed: onTap,
        style: TextButton.styleFrom(foregroundColor: color, padding: const EdgeInsets.symmetric(horizontal: 10)),
        icon: AnimatedScale(
          scale: active ? 1.15 : 1,
          duration: const Duration(milliseconds: 150),
          child: Icon(active ? activeIcon : icon, size: 20, color: color),
        ),
        label: Text(context.digits(count), style: TextStyle(color: color)),
      ),
    );
  }
}

/// Live comments: new comments from anyone appear instantly via Socket.IO, no refresh.
class CommentsSheet extends StatefulWidget {
  final int postId;
  const CommentsSheet({super.key, required this.postId});

  @override
  State<CommentsSheet> createState() => _CommentsSheetState();
}

class _CommentsSheetState extends State<CommentsSheet> {
  final _text = TextEditingController();
  final _list = GlobalKey<PagedListState>();
  late final Session _session;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _session = context.read<Session>()
      ..joinRoom('post', widget.postId)
      ..listen('comment:new', _onComment)
      ..listen('comment:updated', _onUpdated)
      ..listen('comment:deleted', _onDeleted);
  }

  @override
  void dispose() {
    _session
      ..leaveRoom('post', widget.postId)
      ..unlisten('comment:new', _onComment)
      ..unlisten('comment:updated', _onUpdated)
      ..unlisten('comment:deleted', _onDeleted);
    _text.dispose();
    super.dispose();
  }

  void _onComment(dynamic c) {
    if (c is Map && c['post_id'] == widget.postId && c['user_id'] != _session.userId) {
      _list.currentState?.prepend(Map.from(c));
    }
  }

  // Live edits and deletions by other people (or another device)
  void _onUpdated(dynamic c) {
    if (c is! Map || c['post_id'] != widget.postId) return;
    _list.currentState?.update(
      (x) => x['comment_id'] == c['comment_id'],
      (x) => x
        ..['body'] = c['body']
        ..['edited_at'] = c['edited_at'],
    );
  }

  void _onDeleted(dynamic d) {
    if (d is Map && d['post_id'] == widget.postId) {
      _list.currentState?.removeWhere((x) => x['comment_id'] == d['comment_id']);
    }
  }

  Future<void> _commentAction(Map c, String action) async {
    final id = c['comment_id'];
    switch (action) {
      case 'copy':
        await Clipboard.setData(ClipboardData(text: '${c['body']}'));
        if (mounted) toast(context, context.tr('comment.copied'));
      case 'edit':
        final text = await promptText(
          context,
          title: context.tr('comment.editTitle'),
          initial: '${c['body']}',
          confirmLabel: context.tr('common.save'),
        );
        if (text == null || text.isEmpty || text == c['body'] || !mounted) return;
        await guard(context, () async {
          final r = Map.from(await Api.instance.put('/community/comments/$id', {'body': text}) as Map);
          _list.currentState?.update((x) => x['comment_id'] == id, (x) => x.addAll(r));
        });
      case 'delete':
        final ok = await confirm(
          context,
          title: context.tr('comment.deleteTitle'),
          confirmLabel: context.tr('common.delete'),
          destructive: true,
        );
        if (!ok || !mounted) return;
        await guard(context, () async {
          await Api.instance.delete('/community/comments/$id');
          _list.currentState?.removeWhere((x) => x['comment_id'] == id);
        });
    }
  }

  Future<void> _send() async {
    final body = _text.text.trim();
    if (body.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      final c = await Api.instance.post('/community/posts/${widget.postId}/comments', {'body': body});
      _text.clear();
      _list.currentState?.prepend(Map.from(c as Map));
    } catch (e) {
      if (mounted) toast(context, errorText(context, e), error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * .7,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(context.tr('community.comments'), style: context.text.titleLarge),
              ),
            ),
            Expanded(
              child: PagedList(
                key: _list,
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                spacing: 14,
                fetch: (page) async => Map.from(
                  await Api.instance.get(
                    '/community/posts/${widget.postId}/comments',
                    query: {'page': page, 'limit': 15},
                  ),
                ),
                itemBuilder: (_, c) => _CommentTile(c, onAction: (action) => _commentAction(c, action)),
                emptyIcon: Icons.mode_comment_outlined,
                emptyTitle: context.tr('community.noComments'),
              ),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: p.border)),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _text,
                          textCapitalization: TextCapitalization.sentences,
                          onSubmitted: (_) => _send(),
                          decoration: InputDecoration(hintText: context.tr('community.commentHint')),
                        ),
                      ),
                      const Gap(8),
                      IconButton.filled(
                        tooltip: context.tr('chat.send'),
                        onPressed: _sending ? null : _send,
                        icon: const Icon(Icons.arrow_upward_rounded),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One comment with a Copy / Edit / Delete menu (long-press or ⋮).
/// Only the author can edit; the author or an admin can delete.
class _CommentTile extends StatelessWidget {
  final Map c;
  final ValueChanged<String> onAction;

  const _CommentTile(this.c, {required this.onAction});

  @override
  Widget build(BuildContext context) {
    final session = context.read<Session>();
    final p = context.palette;
    final mine = c['user_id'] == session.userId;
    final actions = <(String, IconData, String)>[
      ('copy', Icons.content_copy_rounded, 'comment.copy'),
      if (mine) ('edit', Icons.edit_outlined, 'comment.edit'),
      if (mine || session.isAdmin) ('delete', Icons.delete_outline_rounded, 'common.delete'),
    ];

    Future<void> openSheet() async {
      final picked = await showModalBottomSheet<String>(
        context: context,
        builder: (sheet) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (id, icon, label) in actions)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                  leading: Icon(icon, color: id == 'delete' ? p.danger : null),
                  title: Text(context.tr(label), style: TextStyle(color: id == 'delete' ? p.danger : null)),
                  onTap: () => Navigator.pop(sheet, id),
                ),
              const Gap(8),
            ],
          ),
        ),
      );
      if (picked != null) onAction(picked);
    }

    return InkWell(
      onLongPress: openSheet,
      borderRadius: BorderRadius.circular(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Avatar(c['name'], size: 34, imageUrl: c['profile_image'] as String?),
          const Gap(10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '${c['name']}  ',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      TextSpan(
                        text: timeAgo(context, c['created_at']),
                        style: context.text.bodySmall?.copyWith(color: p.muted),
                      ),
                      if (c['edited_at'] != null)
                        TextSpan(
                          text: ' · ${context.tr('comment.edited')}',
                          style: context.text.bodySmall?.copyWith(color: p.muted),
                        ),
                    ],
                  ),
                ),
                const Gap(2),
                Text('${c['body']}'),
              ],
            ),
          ),
          SizedBox(
            width: 32,
            height: 32,
            child: PopupMenuButton<String>(
              padding: EdgeInsets.zero,
              tooltip: context.tr('comment.actions'),
              icon: Icon(Icons.more_vert_rounded, size: 18, color: p.muted),
              onSelected: onAction,
              itemBuilder: (_) => [
                for (final (id, icon, label) in actions)
                  PopupMenuItem(
                    value: id,
                    child: Row(
                      children: [
                        Icon(icon, size: 18, color: id == 'delete' ? p.danger : null),
                        const Gap(12),
                        Text(context.tr(label), style: TextStyle(color: id == 'delete' ? p.danger : null)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
