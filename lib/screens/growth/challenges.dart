import 'task_help.dart';
import 'package:flutter/material.dart';
import '../../services/growth.dart';
import 'dashboard.dart';

class Challenges extends StatefulWidget {
  final Growth hub;
  const Challenges(this.hub, {super.key});
  @override
  State<Challenges> createState() => _Challenges();
}

class _Challenges extends State<Challenges> {
  Data? board;
  bool failed = false;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final result = await widget.hub.request('challenges');
      if (mounted)
        setState(() {
          board = result;
          failed = false;
        });
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = List<Data>.from(board?['items'] ?? []);
    final wins = items.where((i) => i['won'] == true).length;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Skill challenges'),
        actions: [IconButton(icon: const Icon(Icons.refresh), onPressed: load)],
      ),
      body: failed
          ? Center(
              child: TextButton(
                onPressed: load,
                child: const Text('Could not load. Retry'),
              ),
            )
          : board == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(18),
              children: [
                Container(
                  decoration: BoxDecoration(
                    color: const Color(0xff282253),
                    borderRadius: BorderRadius.circular(22),
                  ),
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.emoji_events_rounded,
                        color: Color(0xffffcf69),
                        size: 36,
                      ),
                      Text(
                        '${board!["points"]} points',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 30,
                          color: Colors.white,
                        ),
                      ),
                      Text(
                        '$wins of ${items.length} solved · 25 points per first win',
                        style: const TextStyle(color: Colors.white70),
                      ),
                      const SizedBox(height: 14),
                      LinearProgressIndicator(
                        value: items.isEmpty ? 0 : wins / items.length,
                        color: const Color(0xff66ecce),
                      ),
                    ],
                  ),
                ),
                heading('Practice at your pace'),
                if (items.isEmpty)
                  const Text('Your team has not published challenges yet.'),
                for (final item in items)
                  tile(
                    item['won'] ? Icons.check_circle : Icons.bolt,
                    item['title'],
                    '${item["topic"]} · ${item["won"] ? "Solved" : "25 points"}',
                    () async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => _Question(item, widget.hub),
                        ),
                      );
                      if (mounted) await load();
                    },
                  ),
              ],
            ),
    );
  }
}

class _Question extends StatefulWidget {
  final Data item;
  final Growth hub;
  const _Question(this.item, this.hub);
  @override
  State<_Question> createState() => _QuestionState();
}

class _QuestionState extends State<_Question> {
  bool busy = false;
  int? selected;
  String? feedback;
  late String? answer = widget.item['explanation'];
  Future<void> submit() async {
    setState(() => busy = true);
    try {
      final r = await widget.hub.request('attempt', {
        'id': widget.item['id'],
        'choice': selected,
      });
      if (!mounted) return;
      if (r['correct'] == true) {
        answer = r['explanation'];
        feedback = r['points'] == 25 ? 'Correct! +25 points' : 'Already solved';
      } else {
        feedback = 'Try another option. You can retry without losing points.';
      }
    } catch (_) {
      feedback = 'Could not check your answer. Refresh and retry.';
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext c) => Scaffold(
    appBar: AppBar(title: Text(widget.item['topic'])),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        heading(widget.item['title']),
        Text(widget.item['prompt'], style: Theme.of(c).textTheme.titleMedium),
        const SizedBox(height: 16),
        if (answer == null) ...[
          TaskHelp(widget.hub, widget.item["prompt"]),
          for (int i = 0; i < 4; i++)
            Card(
              child: ListTile(
                selected: selected == i,
                leading: Icon(
                  selected == i
                      ? Icons.radio_button_checked
                      : Icons.radio_button_off,
                ),
                title: Text(widget.item['choices'][i]),
                onTap: busy ? null : () => setState(() => selected = i),
              ),
            ),
          FilledButton(
            onPressed: busy || selected == null ? null : submit,
            child: Text(busy ? 'Checking…' : 'Check answer'),
          ),
        ],
        if (feedback != null) heading(feedback!),
        if (answer != null) ...[
          heading('Why it works'),
          Text(answer!),
          FilledButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Back to challenges'),
          ),
        ],
      ],
    ),
  );
}
