import 'package:flutter/material.dart';
import '../../core/api.dart';
import '../../core/ui.dart';

class AiScreen extends StatefulWidget {
  const AiScreen({super.key});
  @override
  State<AiScreen> createState() => _AiScreenState();
}

class _AiScreenState extends State<AiScreen> {
  final _t = TextEditingController();
  final _msgs = <Map<String, String>>[
    {'role': 'assistant', 'content': 'Hi! I can help you create a request, find donors, or understand how emergency matching works. I cannot give medical advice.'}
  ];
  bool _busy = false;

  Future<void> _send([String? preset]) async {
    final text = (preset ?? _t.text).trim();
    if (text.isEmpty || _busy) return;
    _t.clear();
    setState(() {
      _msgs.add({'role': 'user', 'content': text});
      _busy = true;
    });
    try {
      final r = await Api.instance.post('/ai/chat', {'messages': _msgs.skip(1).toList()});
      setState(() => _msgs.add({'role': 'assistant', 'content': r['reply']}));
    } catch (e) {
      setState(() => _msgs.add({'role': 'assistant', 'content': '$e'}));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Assistant')),
        body: Column(children: [
          Expanded(
            child: ListView(padding: const EdgeInsets.all(12), children: [
              for (final m in _msgs)
                Align(
                  alignment: m['role'] == 'user' ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    padding: const EdgeInsets.all(12),
                    constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * .8),
                    decoration: BoxDecoration(color: m['role'] == 'user' ? brand : Colors.white, borderRadius: BorderRadius.circular(16), border: m['role'] == 'user' ? null : Border.all(color: Colors.grey.shade200)),
                    child: Text(m['content']!, style: TextStyle(color: m['role'] == 'user' ? Colors.white : Colors.black87)),
                  ),
                ),
              if (_busy) const Padding(padding: EdgeInsets.all(8), child: Align(alignment: Alignment.centerLeft, child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2)))),
              if (_msgs.length == 1)
                Wrap(spacing: 8, children: [
                  for (final q in ['Where can I find an O+ donor?', 'How does the emergency chain work?', 'What is a verified request?'])
                    ActionChip(label: Text(q), onPressed: () => _send(q)),
                ]),
            ]),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 4, 10, 8),
              child: Row(children: [
                Expanded(child: TextField(controller: _t, onSubmitted: (_) => _send(), decoration: const InputDecoration(hintText: 'Ask something...'))),
                IconButton(onPressed: () => _send(), icon: const Icon(Icons.send, color: brand)),
              ]),
            ),
          ),
        ]),
      );
}
