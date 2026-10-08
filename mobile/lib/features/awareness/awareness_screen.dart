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

class AwarenessScreen extends StatelessWidget {
  const AwarenessScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(context.tr('nav.learn'))),
    body: Loader(
      load: () => Api.instance.get('/awareness', query: {'limit': 50}),
      builder: (context, data, reload) {
        final items = List<Map>.from((data as Map)['data'] as List);
        final videos = items.where((i) => i['kind'] == 'video').toList();
        final articles = items.where((i) => i['kind'] == 'article').toList();
        final faqs = items.where((i) => i['kind'] == 'faq').toList();
        if (items.isEmpty) {
          return StateView(icon: Icons.play_circle_outline_rounded, title: context.tr('learn.empty'));
        }
        return RefreshIndicator(
          onRefresh: reload,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
            children: [
              if (videos.isNotEmpty) ...[
                SectionTitle(context.tr('learn.videos'), padding: const EdgeInsets.fromLTRB(4, 8, 4, 10)),
                for (final v in videos) ...[_VideoCard(v), const Gap(12)],
              ],
              if (articles.isNotEmpty) ...[
                SectionTitle(context.tr('learn.articles')),
                for (final a in articles) ...[
                  SurfaceCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_localized(context, a, 'title'), style: context.text.titleMedium),
                        const Gap(6),
                        Text(_localized(context, a, 'body'), style: context.text.bodyMedium?.copyWith(height: 1.5)),
                      ],
                    ),
                  ),
                  const Gap(12),
                ],
              ],
              if (faqs.isNotEmpty) ...[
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
                            title: Text(
                              _localized(context, faqs[i], 'title'),
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                            expandedCrossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _localized(context, faqs[i], 'body'),
                                style: context.text.bodyMedium?.copyWith(color: context.palette.muted, height: 1.5),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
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
    return SurfaceCard(
      padding: EdgeInsets.zero,
      onTap: () => push(context, VideoScreen(videoId: id, title: title)),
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
            padding: const EdgeInsets.all(14),
            child: Text(title, style: context.text.titleMedium),
          ),
        ],
      ),
    );
  }
}

/// Embedded YouTube playback (external media source).
class VideoScreen extends StatefulWidget {
  final String videoId;
  final String title;

  const VideoScreen({super.key, required this.videoId, required this.title});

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
            child: Text(widget.title, style: context.text.titleLarge),
          ),
        ],
      ),
    ),
  );
}
