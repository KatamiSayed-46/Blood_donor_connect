import 'package:flutter/material.dart';
import '../../core/api.dart';
import '../../core/i18n.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

class AiScreen extends StatefulWidget {
  const AiScreen({super.key});

  @override
  State<AiScreen> createState() => _AiScreenState();
}

class _AiScreenState extends State<AiScreen> {
  final _text = TextEditingController();
  final _scroll = ScrollController();
  final _messages = <Map<String, String>>[];
  bool _busy = false;

  @override
  void dispose() {
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _toBottom() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (_scroll.hasClients) {
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  });

  Future<void> _send([String? preset]) async {
    final text = (preset ?? _text.text).trim();
    if (text.isEmpty || _busy) return;
    _text.clear();
    setState(() {
      _messages.add({'role': 'user', 'content': text});
      _busy = true;
    });
    _toBottom();
    try {
      final r = await Api.instance.post('/ai/chat', {'messages': _messages, 'lang': context.lang});
      if (mounted) setState(() => _messages.add({'role': 'assistant', 'content': '${r['reply']}'}));
    } catch (e) {
      if (mounted) setState(() => _messages.add({'role': 'assistant', 'content': errorText(context, e)}));
    } finally {
      if (mounted) setState(() => _busy = false);
      _toBottom();
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final suggestions = [context.tr('ai.q1'), context.tr('ai.q2'), context.tr('ai.q3')];
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('nav.assistant'))),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              children: [
                Notice(icon: Icons.auto_awesome_outlined, color: p.info, text: context.tr('ai.intro')),
                const Gap(12),
                for (final m in _messages) _AiBubble(m['content']!, mine: m['role'] == 'user'),
                if (_busy)
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)),
                    ),
                  ),
                if (_messages.isEmpty) ...[
                  const Gap(8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [for (final q in suggestions) ActionChip(label: Text(q), onPressed: () => _send(q))],
                  ),
                ],
              ],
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
                padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _text,
                        minLines: 1,
                        maxLines: 4,
                        textCapitalization: TextCapitalization.sentences,
                        onSubmitted: (_) => _send(),
                        decoration: InputDecoration(hintText: context.tr('ai.hint')),
                      ),
                    ),
                    const Gap(8),
                    IconButton.filled(
                      tooltip: context.tr('chat.send'),
                      onPressed: _busy ? null : _send,
                      icon: const Icon(Icons.arrow_upward_rounded),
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

class _AiBubble extends StatelessWidget {
  final String text;
  final bool mine;

  const _AiBubble(this.text, {required this.mine});

  @override
  Widget build(BuildContext context) => Align(
    alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
    child: Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * .8),
      decoration: BoxDecoration(
        color: mine ? context.colors.primary : context.palette.subtle,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Text(
        text,
        style: TextStyle(color: mine ? context.colors.onPrimary : context.colors.onSurface, height: 1.4),
      ),
    ),
  );
}
