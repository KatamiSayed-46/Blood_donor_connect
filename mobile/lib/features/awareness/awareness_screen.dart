import 'package:flutter/material.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';
import '../../core/api.dart';
import '../../core/ui.dart';

class AwarenessScreen extends StatelessWidget {
  const AwarenessScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Learn about blood donation')),
        body: PagedList(
          fetch: (p) async => Map.from(await Api.instance.get('/awareness', query: {'page': p, 'limit': 20})),
          itemBuilder: (c, i) {
            if (i['kind'] == 'video') return _VideoCard(i);
            return Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ExpansionTile(
                leading: Icon(i['kind'] == 'faq' ? Icons.help_outline : Icons.article_outlined, color: brand),
                title: Text(i['title'], style: const TextStyle(fontWeight: FontWeight.w600)),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                expandedCrossAxisAlignment: CrossAxisAlignment.start,
                children: [Text(i['body'] ?? '')],
              ),
            );
          },
        ),
      );
}

class _VideoCard extends StatefulWidget {
  final Map item;
  const _VideoCard(this.item);
  @override
  State<_VideoCard> createState() => _VideoCardState();
}

class _VideoCardState extends State<_VideoCard> {
  YoutubePlayerController? _ctl;

  @override
  void dispose() {
    _ctl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final id = widget.item['youtube_id'] as String;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (_ctl == null)
          GestureDetector(
            onTap: () => setState(() => _ctl = YoutubePlayerController(initialVideoId: id, flags: const YoutubePlayerFlags(autoPlay: true))),
            child: Stack(alignment: Alignment.center, children: [
              Image.network('https://img.youtube.com/vi/$id/hqdefault.jpg', width: double.infinity, height: 190, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(height: 190, color: Colors.black12)),
              const Icon(Icons.play_circle_fill, size: 64, color: Colors.white),
            ]),
          )
        else
          YoutubePlayer(controller: _ctl!, showVideoProgressIndicator: true),
        Padding(padding: const EdgeInsets.all(12), child: Text(widget.item['title'], style: const TextStyle(fontWeight: FontWeight.w700))),
      ]),
    );
  }
}
