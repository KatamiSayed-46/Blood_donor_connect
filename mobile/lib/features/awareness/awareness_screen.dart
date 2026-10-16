import 'package:flutter/material.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';
import '../../core/api.dart';
import '../../core/i18n.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

/// Content has optional Bangla columns (title_bn / body_bn); fall back to English.
String _localized(BuildContext context, Map item, String field) {
  final bn = item['${field}_bn'];
  if (context.isBn && bn is String && bn.trim().isNotEmpty) return bn;
  return '${item[field] ?? ''}';
}

/// About 200 words per minute; Bangla is counted by words as well.
int _readMinutes(String text) => (text.split(RegExp(r'\s+')).length / 200).ceil().clamp(1, 30);

class AwarenessScreen extends StatefulWidget {
  const AwarenessScreen({super.key});

  @override
  State<AwarenessScreen> createState() => _AwarenessScreenState();
}

class _AwarenessScreenState extends State<AwarenessScreen> {
  String _kind = ''; // '' = all

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(context.tr('nav.learn'))),
    body: Loader(
      load: () => Api.instance.get('/awareness', query: {'limit': 50}),
      builder: (context, data, reload) {
        final all = List<Map>.from((data as Map)['data'] as List);
        if (all.isEmpty) return StateView(icon: Icons.play_circle_outline_rounded, title: context.tr('learn.empty'));
        final videos = all.where((i) => i['kind'] == 'video').toList();
        final articles = all.where((i) => i['kind'] == 'article').toList();
        final faqs = all.where((i) => i['kind'] == 'faq').toList();
        bool show(String kind) => _kind.isEmpty || _kind == kind;
        return RefreshIndicator(
          onRefresh: reload,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
            children: [
              SizedBox(
                height: 44,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (final (kind, label) in [
                      ('', 'common.all'),
                      ('video', 'learn.videos'),
                      ('article', 'learn.articles'),
                      ('faq', 'learn.faq'),
                    ])
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(context.tr(label)),
                          selected: _kind == kind,
                          onSelected: (_) => setState(() => _kind = kind),
                        ),
                      ),
                  ],
                ),
              ),
              if (show('video') && videos.isNotEmpty) ...[
                SectionTitle(context.tr('learn.videos'), padding: const EdgeInsets.fromLTRB(4, 12, 4, 10)),
                for (final v in videos) ...[_VideoCard(v), const Gap(12)],
              ],
              if (show('article') && articles.isNotEmpty) ...[
                SectionTitle(context.tr('learn.articles')),
                for (final a in articles) ...[_ArticleCard(a), const Gap(10)],
              ],
              if (show('faq') && faqs.isNotEmpty) ...[
                SectionTitle(context.tr('learn.faq')),
                SurfaceCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      for (var i = 0; i < faqs.length; i++) ...[
                        if (i > 0) const Divider(),
                        Theme(
                          data: context.theme.copyWith(dividerColor: Colors.transparent),
                          child: ExpansionTile(
                            shape: const Border(),
                            title: Text(
                              _localized(context, faqs[i], 'title'),
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                            expandedCrossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _localized(context, faqs[i], 'body'),
                                style: context.text.bodyMedium?.copyWith(color: context.palette.muted, height: 1.55),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              const Gap(16),
              Text(
                context.tr('app.disclaimer'),
                textAlign: TextAlign.center,
                style: context.text.bodySmall?.copyWith(color: context.palette.muted),
              ),
            ],
          ),
        );
      },
    ),
  );
}

class _VideoCard extends StatelessWidget {
  final Map item;
  const _VideoCard(this.item);

  @override
  Widget build(BuildContext context) {
    final id = '${item['youtube_id']}';
    final title = _localized(context, item, 'title');
    final description = _localized(context, item, 'body');
    return SurfaceCard(
      padding: EdgeInsets.zero,
      onTap: () => push(context, VideoScreen(videoId: id, title: title, description: description)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 16 / 9,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.network(
                  'https://img.youtube.com/vi/$id/hqdefault.jpg',
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => ColoredBox(color: context.palette.subtle),
                ),
                Center(
                  child: Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(color: Colors.black.withValues(alpha: .55), shape: BoxShape.circle),
                    child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 34),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: context.text.titleMedium),
                if (description.isNotEmpty) ...[
                  const Gap(4),
                  Text(
                    description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodySmall?.copyWith(color: context.palette.muted),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ArticleCard extends StatelessWidget {
  final Map item;
  const _ArticleCard(this.item);

  @override
  Widget build(BuildContext context) {
    final title = _localized(context, item, 'title');
    final body = _localized(context, item, 'body');
    final preview = body.split('\n').firstWhere((l) => l.trim().isNotEmpty, orElse: () => '');
    return SurfaceCard(
      onTap: () => push(context, ArticleScreen(title: title, body: body)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: context.colors.primary.withValues(alpha: .1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(Icons.menu_book_rounded, color: context.colors.primary),
          ),
          const Gap(14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: context.text.titleMedium),
                const Gap(4),
                Text(
                  preview,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall?.copyWith(color: context.palette.muted),
                ),
                const Gap(6),
                Text(
                  context.tr('learn.readTime', {'m': _readMinutes(body)}),
                  style: context.text.labelSmall?.copyWith(color: context.colors.primary, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Article reader: blank lines separate paragraphs, lines starting with "• " are bullets,
/// and a short line ending without punctuation is treated as a sub-heading.
class ArticleScreen extends StatelessWidget {
  final String title;
  final String body;

  const ArticleScreen({super.key, required this.title, required this.body});

  @override
  Widget build(BuildContext context) {
    final style = context.text.bodyLarge?.copyWith(height: 1.6);
    final blocks = <Widget>[];
    for (final raw in body.split('\n')) {
      final line = raw.trim();
      if (line.isEmpty) {
        blocks.add(const Gap(10));
      } else if (line.startsWith('• ')) {
        blocks.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 10, right: 10),
                  child: CircleAvatar(radius: 3, backgroundColor: context.colors.primary),
                ),
                Expanded(child: Text(line.substring(2), style: style)),
              ],
            ),
          ),
        );
      } else if (line.length < 40 && !RegExp(r'[.।?!:;,]$').hasMatch(line)) {
        blocks.add(
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 6),
            child: Text(line, style: context.text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          ),
        );
      } else {
        blocks.add(Text(line, style: style));
      }
    }
    return Scaffold(
      appBar: AppBar(),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
        children: [
          Text(title, style: context.text.headlineSmall),
          const Gap(6),
          Text(
            context.tr('learn.readTime', {'m': _readMinutes(body)}),
            style: context.text.bodySmall?.copyWith(color: context.palette.muted),
          ),
          const Gap(20),
          ...blocks,
          const Gap(24),
          Notice(icon: Icons.medical_information_outlined, color: context.palette.info, text: context.tr('learn.note')),
        ],
      ),
    );
  }
}

/// Embedded YouTube playback (external media source).
class VideoScreen extends StatefulWidget {
  final String videoId;
  final String title;
  final String description;

  const VideoScreen({super.key, required this.videoId, required this.title, this.description = ''});

  @override
  State<VideoScreen> createState() => _VideoScreenState();
}

class _VideoScreenState extends State<VideoScreen> {
  late final YoutubePlayerController _controller = YoutubePlayerController(
    initialVideoId: widget.videoId,
    flags: const YoutubePlayerFlags(autoPlay: true),
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => YoutubePlayerBuilder(
    player: YoutubePlayer(controller: _controller, showVideoProgressIndicator: true),
    builder: (context, player) => Scaffold(
      appBar: AppBar(title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis)),
      body: ListView(
        children: [
          player,
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(widget.title, style: context.text.titleLarge),
                if (widget.description.isNotEmpty) ...[
                  const Gap(8),
                  Text(widget.description, style: context.text.bodyMedium?.copyWith(height: 1.5)),
                ],
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
