import 'task_help.dart';
import 'studio_art.dart';
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'quest_road.dart';
import 'package:flutter/material.dart';
import '../../services/growth.dart';

const _ink = Color(0xff171b31),
    _blue = Color(0xff2249ce),
    _red = Color(0xffee573c),
    _gold = Color(0xffffce46),
    _paper = Color(0xfffff9eb);

const _bold = TextStyle(fontSize: 18, fontWeight: FontWeight.w800);
const _space = SizedBox(height: 14);

class _Stairs extends CustomPainter {
  final int level;
  const _Stairs(this.level);
  @override
  void paint(Canvas c, Size s) {
    c.scale(s.width / 120, s.height / 110);
    final paint = Paint();
    void face(Color color, List<Offset> pts) {
      final p = Path()..addPolygon(pts, true);
      c.drawPath(
        p,
        paint
          ..style = PaintingStyle.fill
          ..color = color,
      );
      c.drawPath(
        p,
        paint
          ..color = _ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..strokeJoin = StrokeJoin.round,
      );
    }

    c.drawCircle(const Offset(30, 24), 19, paint..color = _red);
    for (int i = 4; i >= 0; i--) {
      final a = Offset(22 + i * 18, 72 - i * 13);
      final b = a + const Offset(18, -9),
          d = a + const Offset(-18, -9),
          e = a + const Offset(0, -18);
      final v = Offset(0, 24 + i * 5);
      face(_blue, [a, b, b + v, a + v]);
      face(i < level ? _gold : _paper, [a, d, d + v, a + v]);
      face(i <= level ? _gold : _paper, [a, b, e, d]);
    }
  }

  @override
  bool shouldRepaint(_Stairs old) => level != old.level;
}

Widget _hero(String tag, String title, String detail, int step) => Container(
  decoration: BoxDecoration(
    color: _paper,
    border: Border.all(width: 2, color: _ink),
    borderRadius: BorderRadius.circular(18),
  ),
  padding: const EdgeInsets.all(16),
  child: DefaultTextStyle(
    style: const TextStyle(color: _ink, fontSize: 14, height: 1.35),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          tag,
          style: const TextStyle(
            color: _blue,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.2,
            fontSize: 12,
          ),
        ),
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 25,
                  fontWeight: FontWeight.w900,
                  height: 1.1,
                ),
              ),
            ),
            CustomPaint(size: const Size(94, 86), painter: _Stairs(step)),
          ],
        ),
        Text(detail),
      ],
    ),
  ),
);

class DailyCard extends StatelessWidget {
  final Growth h;
  const DailyCard(this.h, {super.key});
  @override
  Widget build(BuildContext c) {
    final Data d = h.data['daily'];
    final won = (d['done'] as List).contains('quiz');
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: InkWell(
        onTap: () async {
          await Navigator.push(
            c,
            MaterialPageRoute(builder: (_) => DailyQuiz(h)),
          );
          if (c.mounted) await h.load();
        },
        child: _hero(
          'DAILY PRACTICE   /   ${d['points']} PTS',
          "${d['streak']} day streak",
          won
              ? 'Quiz complete · See your progress →'
              : 'Today’s quiz · Earn 5 points →',
          (d['streak'] as int).clamp(0, 5) - 1,
        ),
      ),
    );
  }
}

class DailyQuiz extends StatefulWidget {
  final Growth h;
  const DailyQuiz(this.h, {super.key});
  @override
  State<DailyQuiz> createState() => _DailyQuizState();
}

class _DailyQuizState extends State<DailyQuiz> {
  late Data d = widget.h.data['daily'];
  bool busy = false;
  String? error;
  Future<void> answer(int choice) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final Data r = await widget.h.request('dailyQuiz', {
        'choice': choice,
        'date': d['date'],
      });
      if (mounted) {
        widget.h.data["daily"] = r;
        widget.h.changed();
        setState(() => d = r);
      }
    } catch (_) {
      if (mounted)
        setState(() => error = 'Refresh the Learning hub and try again.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext c) {
    final done = d['done'] as List;
    final won = done.contains('quiz');
    return Scaffold(
      appBar: AppBar(title: const Text('Daily practice')),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          StudioHero(
            'DAILY QUIZ   /   BEST ${d["best"]}',
            "${d['points']} points",
            "+ ${d['today']} today · Resets at midnight IST",
            tint: sun,
          ),
          _space,
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final hit in d['week'])
                Icon(
                  hit ? Icons.check_circle : Icons.circle_outlined,
                  color: hit ? _gold : null,
                  semanticLabel: hit ? 'Active' : 'Missed',
                ),
            ],
          ),
          _space,
          Text(d['question'], style: _bold),
          if (!won) TaskHelp(widget.h, d['question']),
          _space,
          for (int i = 0; i < 4; i++)
            AnswerCard(
              i,
              d['choices'][i],
              won || busy ? null : () => answer(i),
            ),
          if (busy) const LinearProgressIndicator(),
          if (error != null) Text(error!),
          if (d['why'] != null)
            Text('${won ? "Solved!" : "Try again."} ${d["why"]}'),
          _space,
          const Text('Ways to earn', style: _bold),
          for (final e in const {
            'visit': 'Visit the hub · 1',
            'quiz': 'Solve today’s quiz · 5',
            'exchange': 'Connect with a peer · 15',
            'lesson': 'Pass a mentor review · 10',
          }.entries)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                done.contains(e.key)
                    ? Icons.check_circle
                    : Icons.circle_outlined,
              ),
              title: Text(e.value),
            ),
          const Text(
            'Each activity counts once per day. Every new skill challenge you solve adds 25 points. Learning points are separate from profile XP.',
          ),
        ],
      ),
    );
  }
}

class CareerCoach extends StatefulWidget {
  final Growth h;
  final bool startChat;
  const CareerCoach(this.h, {super.key, this.startChat = false});
  @override
  State<CareerCoach> createState() => _CoachState();
}

class _CoachState extends State<CareerCoach> {
  Data? state;
  bool busy = false, consent = true, chat = false;
  String? error;
  final answers = <int, int>{};
  final draft = TextEditingController(), work = TextEditingController();
  final scroll = ScrollController();
  @override
  void initState() {
    super.initState();
    identity = widget.h.owner;
    chat = widget.startChat || !widget.h.premium;
    work.addListener(saveDraft);
    run('view');
  }

  late final String? identity;
  String? draftKey;
  SharedPreferences? prefs;
  bool playing = false;
  int question = 0;
  bool saved = false;
  int writes = 0;
  Future<void> saveDraft() async {
    final key = draftKey;
    if (key == null || widget.h.owner != identity || prefs == null) return;
    final serial = ++writes;
    try {
      final ok = await prefs!.setString(
        key,
        jsonEncode({
          'work': work.text,
          'answers': [for (int i = 0; i < 3; i++) answers[i]],
          'question': question,
          'playing': playing,
        }),
      );
      if (mounted && writes == serial) setState(() => saved = ok);
    } catch (_) {
      if (mounted) setState(() => saved = false);
    }
  }

  Future<void> restoreDraft(Data r, String kind) async {
    if (identity == null) return;
    prefs ??= await SharedPreferences.getInstance();
    if (!mounted || widget.h.owner != identity) return;
    final lesson = r['lesson'];
    final key = lesson == null
        ? null
        : 'quest.v1.${sha256.convert(utf8.encode(jsonEncode([identity, widget.h.path?['profile']?['goal'], r['stage'], lesson['title'], lesson['quiz']])))}';
    final old = draftKey;
    if (key == old && kind != 'grade' && kind != 'review') return;
    draftKey = null;
    answers.clear();
    work.clear();
    question = 0;
    saved = false;
    playing = lesson != null;
    if (old != null && old != key) await prefs!.remove(old);
    if (!mounted || key == null) return;
    final raw = prefs!.getString(key);
    if (raw != null && kind != 'grade' && kind != 'review') {
      try {
        final data = jsonDecode(raw);
        work.text = data['work'];
        for (int i = 0; i < 3; i++) {
          final v = data['answers'][i];
          if (v is int && v >= 0 && v < 4) answers[i] = v;
        }
        question = (data['question'] as int).clamp(0, 2);
        playing = data['playing'] == true;
        saved = true;
      } catch (_) {
        await prefs!.remove(key);
      }
    }
    draftKey = key;
    if (kind == 'grade' || kind == 'review') await saveDraft();
  }

  @override
  void dispose() {
    draft.dispose();
    work.dispose();
    scroll.dispose();
    super.dispose();
  }

  String? resetTicket;
  Future<void> askReset() async {
    if (busy || resetTicket != null || state?['remaining'] != 0) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await widget.h.request('support', {
        'message':
            'AI token reset request. Please review my usage and reset my exhausted allowance.',
      });
      if (result['reference'] == null) throw StateError('Missing ticket');
      if (mounted)
        setState(() => resetTicket = 'Requested · ${result["reference"]}');
    } catch (_) {
      if (mounted)
        setState(() => error = 'Could not request a reset. Try again.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> run(String kind) async {
    if (busy || identity != widget.h.owner) return;
    final writing = kind == 'chat' || kind == 'review';
    final controller = kind == 'chat' ? draft : work;
    if (writing && controller.text.trim().isEmpty) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final Data r = await widget.h.request('mentor', {
        'kind': kind,
        'consent': consent,
        if (writing) 'text': controller.text.trim(),
        if (kind == 'grade') ...{
          'revision': state!['revision'],
          'answers': [for (int i = 0; i < 3; i++) answers[i]],
        },
      });
      if (!mounted || identity != widget.h.owner) return;
      try {
        await restoreDraft(r, kind);
      } catch (_) {
        // A local storage failure must not hide a valid mentor response.
        if (!mounted || identity != widget.h.owner) return;
        draftKey = null;
        saved = false;
        playing = r['lesson'] != null;
        question = 0;
        answers.clear();
        work.clear();
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(
            content: Text(
              'Device storage unavailable. Drafts may not be saved.',
            ),
          ),
        );
      }
      if (!mounted || identity != widget.h.owner) return;
      setState(() {
        state = r;
        if (r['remaining'] != 0) resetTicket = null;
        if (kind == 'chat') draft.clear();
        if (kind == 'grade' || kind == 'lesson') answers.clear();
      });
      if (kind == 'review') await widget.h.load();
      if (mounted && scroll.hasClients) {
        if (kind == 'chat') {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && scroll.hasClients)
              scroll.jumpTo(scroll.position.maxScrollExtent);
          });
        } else {
          scroll.jumpTo(0);
        }
      }
    } catch (e) {
      if (mounted)
        setState(
          () => error = e is HubError
              ? e.message
              : 'Could not reach the mentor. Try again.',
        );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget input(
    TextEditingController controller,
    String hint,
    String label,
    String kind,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        controller: controller,
        enabled: !busy,
        minLines: 2,
        maxLines: 6,
        maxLength: 1800,
        decoration: InputDecoration(
          labelText: hint,
          border: const OutlineInputBorder(),
        ),
      ),
      FilledButton(
        onPressed: canAsk ? () => run(kind) : null,
        child: Text(label),
      ),
    ],
  );
  bool get canAsk =>
      consent && !busy && state?['ready'] == true && state!['remaining'] > 0;
  Widget bubble(String text, bool mine) => Container(
    margin: EdgeInsets.only(
      bottom: 12,
      left: mine ? 30 : 0,
      right: mine ? 0 : 30,
    ),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: mine ? _blue : _paper,
      borderRadius: BorderRadius.only(
        topLeft: Radius.circular(mine ? 18 : 0),
        topRight: Radius.circular(mine ? 0 : 18),
        bottomLeft: const Radius.circular(18),
        bottomRight: const Radius.circular(18),
      ),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              mine ? Icons.square : Icons.circle,
              color: mine ? _gold : _red,
              size: 14,
            ),
            const SizedBox(width: 8),
            Text(
              mine ? 'You' : 'AI mentor',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: mine ? Colors.white : _ink,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SelectableText(
          text,
          style: TextStyle(height: 1.45, color: mine ? Colors.white : _ink),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext c) {
    final s = state;
    final int stage = s?['stage'] ?? 0;
    final Data? lesson = s?['lesson'];
    final progress = List<Data>.from(s?['progress'] ?? []);
    final history = List<Data>.from(s?['history'] ?? []);
    final Data? profile = widget.h.path?['profile'];
    final finished = stage >= 5;
    final tabs = ['My path', 'Mentor chat'];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Career studio'),
        actions: [
          IconButton(
            onPressed: busy ? null : () => run('view'),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          controller: scroll,
          padding: const EdgeInsets.all(18),
          children: [
            if (s != null) ...[
              if (widget.h.premium && !chat) ...[
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: _ink,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              finished
                                  ? 'ALL BADGES EARNED'
                                  : 'MISSION ${stage + 1}  /  5',
                              style: const TextStyle(
                                color: _gold,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1.5,
                              ),
                            ),
                            Text(
                              profile?['goal'] ?? 'Your career',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 23,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              finished ? 'Ready to apply' : stops[stage],
                              style: const TextStyle(color: Colors.white70),
                            ),
                          ],
                        ),
                      ),
                      SizedBox.square(
                        dimension: 64,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            SizedBox.expand(
                              child: CircularProgressIndicator(
                                value: stage / 5,
                                color: _gold,
                                backgroundColor: Colors.white24,
                                strokeWidth: 6,
                              ),
                            ),
                            Text(
                              '$stage/5',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                _space,
              ],
              if (widget.h.premium)
                SegmentedButton<int>(
                  segments: [
                    for (int i = 0; i < 2; i++)
                      ButtonSegment(value: i, label: Text(tabs[i])),
                  ],
                  selected: {chat ? 1 : 0},
                  onSelectionChanged: busy
                      ? null
                      : (v) => setState(() => chat = v.first == 1),
                ),
              _space,
              if (s['ready'] != true)
                TextButton.icon(
                  onPressed: busy ? null : () => run('view'),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Mentor unavailable · Retry'),
                ),
              if (s['remaining'] != null)
                Wrap(
                  spacing: 14,
                  children: [
                    Text('${s["remaining"]} tokens available'),
                    if (s['weekLimit'] != null)
                      Text('Week · ${s["weekLeft"]}/${s["weekLimit"]}'),
                  ],
                ),
              if (s['remaining'] == 0)
                OutlinedButton(
                  onPressed: busy || resetTicket != null ? null : askReset,
                  child: Text(resetTicket ?? 'Request token reset'),
                ),
              _space,
              if (s['needsPlan'] == true)
                const Text(
                  'Set your career goal in Learn to start the journey.',
                )
              else if (chat) ...[
                StudioHero(
                  'MENTOR CHAT',
                  profile?['goal'] ?? 'Ask your mentor',
                  'Choose a prompt or write your own.',
                  tint: mint,
                ),
                if (s['ready'] == true)
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final e in const {
                        'Show an example':
                            'Walk me through a practical example.',
                        'Interview me':
                            'Ask me one interview question and wait for my answer.',
                        'Give me a hint':
                            'Give me a hint for my current challenge without solving it.',
                      }.entries)
                        ActionChip(
                          label: Text(e.key),
                          onPressed: busy
                              ? null
                              : () {
                                  draft.text = e.value;
                                  scroll.animateTo(
                                    scroll.position.maxScrollExtent,
                                    duration: const Duration(milliseconds: 300),
                                    curve: Curves.easeOut,
                                  );
                                },
                        ),
                    ],
                  ),
                _space,
                for (final pair in history) ...[
                  bubble(pair['ask'], true),
                  bubble(pair['answer'], false),
                ],
                if (s['ready'] == true)
                  input(draft, 'Ask your mentor', 'Send', 'chat'),
              ] else if (!playing || lesson == null) ...[
                QuestRoad(
                  stage: stage,
                  active: lesson == null ? 'Start mission' : 'Resume',
                  open: (i) {
                    if (i < stage) {
                      final entries = progress.where((e) => e['stage'] == i);
                      showModalBottomSheet(
                        context: c,
                        showDragHandle: true,
                        builder: (_) => ListView(
                          shrinkWrap: true,
                          padding: const EdgeInsets.all(20),
                          children: [
                            Text(stops[i], style: _bold),
                            for (final e in entries)
                              ListTile(
                                title: Text(e['work']),
                                subtitle: Text(e['review']['feedback']),
                              ),
                          ],
                        ),
                      );
                    } else if (lesson != null) {
                      setState(() => playing = true);
                      saveDraft();
                    } else if (canAsk) {
                      run('lesson');
                    } else {
                      ScaffoldMessenger.of(c).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Check mentor availability and token balance above.',
                          ),
                        ),
                      );
                    }
                  },
                ),
                _space,
                if (!finished)
                  FilledButton.icon(
                    onPressed: busy
                        ? null
                        : lesson != null
                        ? () {
                            setState(() => playing = true);
                            saveDraft();
                          }
                        : canAsk
                        ? () => run('lesson')
                        : null,
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: Text(
                      lesson == null
                          ? 'Start ${stops[stage]}'
                          : 'Resume mission',
                    ),
                  ),
                if (finished)
                  const Text(
                    'Five missions complete. Revisit a badge to see your work or practise in Mentor chat.',
                  ),
                if (progress.isNotEmpty) ...[
                  Text(
                    progress.last['review']['pass']
                        ? 'Review passed'
                        : 'Try one revision',
                    style: _bold,
                  ),
                  SelectableText(progress.last['review']['feedback']),
                  _space,
                  Text('Next step · ${progress.last["review"]["next"]}'),
                  _space,
                ],
              ] else ...[
                TextButton.icon(
                  onPressed: busy
                      ? null
                      : () {
                          setState(() => playing = false);
                          saveDraft();
                        },
                  icon: const Icon(Icons.route),
                  label: const Text('View road'),
                ),
                if (saved) const Text('Draft saved on this device'),
                if (progress.isNotEmpty && progress.last['stage'] == stage)
                  Text(progress.last['review']['feedback']),
                Card(
                  child: ExpansionTile(
                    key: ValueKey((
                      lesson['title'],
                      question,
                      lesson['passed'],
                    )),
                    initiallyExpanded:
                        lesson['passed'] != true &&
                        question == 0 &&
                        answers.isEmpty,
                    leading: const Icon(Icons.auto_stories_rounded),
                    title: Text(lesson['title'], style: _bold),
                    childrenPadding: const EdgeInsets.all(16),
                    children: [SelectableText(lesson['lesson'])],
                  ),
                ),
                _space,
                if (lesson['passed'] != true) ...[
                  const Text('Knowledge check', style: _bold),
                  const Text(
                    'Score at least 2 out of 3 to unlock the assignment.',
                  ),
                ] else
                  const Text('Quiz passed · Assignment unlocked', style: _bold),
                if (lesson['score'] != null && lesson['passed'] != true)
                  Text('Last score · ${lesson["score"]}/3'),
                if (lesson['passed'] != true)
                  LinearProgressIndicator(value: answers.length / 3),
                for (final i
                    in lesson['passed'] == true ? <int>[] : [question]) ...[
                  _space,
                  Text(
                    '${i + 1}. ${lesson["quiz"][i]["question"]}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  TaskHelp(
                    widget.h,
                    lesson['quiz'][i]['question'],
                    onBalance: (n) {
                      if (mounted)
                        setState(() => state = {...?state, 'remaining': n});
                    },
                  ),
                  if (lesson['passed'] != true)
                    for (int j = 0; j < 4; j++)
                      AnswerCard(
                        j,
                        lesson['quiz'][i]['choices'][j],
                        busy
                            ? null
                            : () {
                                setState(() => answers[i] = j);
                                saveDraft();
                              },
                        selected: answers[i] == j,
                      ),
                  if (lesson['feedback'] != null)
                    Text(
                      '${lesson["feedback"][i]["correct"] ? "Correct" : "Review"} · ${lesson["feedback"][i]["why"]}',
                    ),
                ],
                _space,
                if (lesson['passed'] != true)
                  Row(
                    children: [
                      IconButton(
                        onPressed: busy || question == 0
                            ? null
                            : () {
                                setState(() => question--);
                                saveDraft();
                              },
                        icon: const Icon(Icons.arrow_back),
                      ),
                      Expanded(
                        child: FilledButton(
                          onPressed: busy || answers[question] == null
                              ? null
                              : () {
                                  if (question == 2) {
                                    if (answers.length == 3) run('grade');
                                  } else {
                                    setState(() => question++);
                                    saveDraft();
                                  }
                                },
                          child: Text(
                            question == 2 ? 'Check answers' : 'Next question',
                          ),
                        ),
                      ),
                    ],
                  )
                else ...[
                  const Text('Your assignment', style: _bold),
                  SelectableText(lesson['challenge']),
                  TaskHelp(
                    widget.h,
                    lesson['challenge'],
                    onBalance: (n) {
                      if (mounted)
                        setState(() => state = {...?state, 'remaining': n});
                    },
                  ),
                  _space,
                  Text('Review criteria · ${lesson["rubric"]}'),
                  _space,
                  input(
                    work,
                    'Describe what you did',
                    'Submit for review',
                    'review',
                  ),
                ],
              ],
            ],
            if (s != null)
              const Padding(
                padding: EdgeInsets.only(top: 16),
                child: Text(
                  'AI uses your learning history. Chats and submissions are saved. Leave out private information.',
                ),
              ),
            if (busy) const LinearProgressIndicator(),
            if (error != null) ...[
              Text(error!),
              TextButton(
                onPressed: () => run('view'),
                child: const Text('Reload progress'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
