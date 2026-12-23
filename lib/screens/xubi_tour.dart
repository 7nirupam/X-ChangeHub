import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/design_system/scenes.dart';

class XubiTour extends StatefulWidget {
  const XubiTour({super.key});
  static const keyName = 'xch.intro.v1';
  static Future<bool> shouldShow() async {
    try {
      return (await SharedPreferences.getInstance().timeout(
            const Duration(seconds: 2),
          )).getBool(keyName) !=
          true;
    } catch (_) {
      return true;
    }
  }

  static Future<void> open(BuildContext context) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => const XubiTour(),
        fullscreenDialog: true,
      ),
    );
  }

  @override
  State<XubiTour> createState() => _TourState();
}

const _pages = [
  (
    lilac,
    Icons.waving_hand_rounded,
    'WELCOME',
    'Hi, I’m Xubi!',
    'I’ll show you around XchangeHub. Start with one skill you want to learn and one you can share.',
    'Profile → Edit → Add your skills',
  ),
  (
    mint,
    Icons.swap_horiz_rounded,
    'EXCHANGE',
    'Trade your skills',
    'Want to learn Python? Choose it in Discover Peers. Tap Connect on a match and offer a skill in return.',
    'Home → Discover Peers → Connect',
  ),
  (
    sky,
    Icons.videocam_rounded,
    'STUDY ROOMS',
    'Meet your partner',
    'Accept a request, agree on a time and meet your partner. After your session, tap Complete to rate the exchange.',
    'Exchange → Active → Complete',
  ),
  (
    peach,
    Icons.groups_rounded,
    'COMMUNITY',
    'Learn in a group',
    'Join a mini group to practise together. On the Learning Board, look for someone you can help or post your own request.',
    'Home → Mini Group Activities',
  ),
  (
    sun,
    Icons.bolt_rounded,
    'LEARNING HUB',
    'Make progress daily',
    'Solve the daily quiz to earn points and build your streak. With Premium, set a career goal and unlock five missions with your AI mentor.',
    'Learn → Daily quiz or Career Studio',
  ),
  (
    mint,
    Icons.work_rounded,
    'MARKETPLACE',
    'Put skills to work',
    'Browse projects, check the budget and apply for work that fits. Have an idea of your own? Tap Post Project to find a collaborator.',
    'Market → Browse Projects',
  ),
  (
    lilac,
    Icons.emoji_events_rounded,
    'YOUR PROFILE',
    'Ready for your first swap?',
    'Track your XP, badges and completed work in Profile. You can replay this tour with the help button whenever you like.',
    'Profile → View My Portfolio',
  ),
];

class _TourState extends State<XubiTour> {
  final controller = PageController();
  int index = 0;
  bool closing = false;
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  Future<void> finish() async {
    if (closing) return;
    closing = true;
    try {
      await SharedPreferences.getInstance()
          .then((p) => p.setBool(XubiTour.keyName, true))
          .timeout(const Duration(seconds: 2));
    } catch (_) {
      /* Storage must never block entry. */
    }
    if (mounted) Navigator.of(context).pop();
  }

  void jump(int to) {
    if (MediaQuery.disableAnimationsOf(context)) {
      controller.jumpToPage(to);
      return;
    }
    controller.animateToPage(
      to,
      duration: const Duration(milliseconds: 330),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final last = index == _pages.length - 1;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 350);
    return Scaffold(
      body: AnimatedContainer(
        color: _pages[index].$1,
        duration: duration,
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 580),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 6,
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.swap_horizontal_circle_rounded,
                          color: midnight,
                          size: 30,
                        ),
                        const SizedBox(width: 6),
                        const Expanded(
                          child: Text(
                            'XchangeHub',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                              color: midnight,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: finish,
                          child: Text(
                            last ? 'Done' : 'Skip',
                            style: const TextStyle(color: midnight),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: PageView.builder(
                      controller: controller,
                      itemCount: _pages.length,
                      onPageChanged: (i) => setState(() => index = i),
                      itemBuilder: (c, i) {
                        final (color, icon, tag, title, detail, hint) =
                            _pages[i];
                        return LayoutBuilder(
                          builder: (context, box) => SingleChildScrollView(
                            key: PageStorageKey(i),
                            padding: const EdgeInsets.symmetric(horizontal: 22),
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                minHeight: box.maxHeight,
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  SizedBox(
                                    height: math.max(
                                      120.0,
                                      math.min(320.0, box.maxHeight * .45),
                                    ),
                                    child: AspectRatio(
                                      aspectRatio: 1,
                                      child: Stack(
                                        children: [
                                          Positioned.fill(
                                            child:
                                                TweenAnimationBuilder<double>(
                                                  duration: duration,
                                                  tween: Tween(
                                                    begin: 0,
                                                    end: 1,
                                                  ),
                                                  builder: (_, v, child) =>
                                                      Transform.translate(
                                                        offset: Offset(
                                                          0,
                                                          14 * (1 - v),
                                                        ),
                                                        child: child,
                                                      ),
                                                  child: CustomPaint(
                                                    painter: XubiPainter(i),
                                                  ),
                                                ),
                                          ),
                                          Positioned(
                                            right: 7,
                                            bottom: 24,
                                            child: CircleAvatar(
                                              radius: 25,
                                              backgroundColor: midnight,
                                              child: Icon(
                                                icon,
                                                color: color,
                                                size: 27,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(22),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(32),
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '0${i + 1}   /   $tag',
                                          style: const TextStyle(
                                            color: Color(0xff5142ac),
                                            fontWeight: FontWeight.w900,
                                            fontSize: 12,
                                            letterSpacing: 1.3,
                                          ),
                                        ),
                                        const SizedBox(height: 10),
                                        Text(
                                          title,
                                          style: const TextStyle(
                                            fontSize: 27,
                                            height: 1.09,
                                            fontWeight: FontWeight.w900,
                                            color: midnight,
                                            letterSpacing: -.7,
                                          ),
                                        ),
                                        const SizedBox(height: 12),
                                        Text(
                                          detail,
                                          style: const TextStyle(
                                            fontSize: 16,
                                            height: 1.42,
                                            color: Color(0xff383854),
                                          ),
                                        ),
                                        const SizedBox(height: 18),
                                        Container(
                                          padding: const EdgeInsets.all(12),
                                          decoration: BoxDecoration(
                                            color: color.withAlpha(104),
                                            borderRadius: BorderRadius.circular(
                                              16,
                                            ),
                                          ),
                                          child: Text(
                                            hint,
                                            style: const TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w700,
                                              color: midnight,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
                    child: Row(
                      children: [
                        if (index > 0)
                          IconButton(
                            tooltip: 'Previous',
                            onPressed: () => jump(index - 1),
                            icon: const Icon(
                              Icons.arrow_back_rounded,
                              color: midnight,
                            ),
                          ),
                        Expanded(
                          child: Semantics(
                            label: 'Step ${index + 1} of ${_pages.length}',
                            child: Wrap(
                              spacing: 5,
                              runSpacing: 4,
                              children: [
                                for (int j = 0; j < _pages.length; j++)
                                  AnimatedContainer(
                                    duration: duration,
                                    width: j == index ? 20 : 7,
                                    height: 7,
                                    decoration: BoxDecoration(
                                      color: j == index
                                          ? midnight
                                          : midnight.withAlpha(55),
                                      borderRadius: BorderRadius.circular(7),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        Flexible(
                          child: FilledButton(
                            onPressed: last ? finish : () => jump(index + 1),
                            child: Text(last ? 'Get started' : 'Next'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// Rounded enamel shell, expressive visor and X-shaped chest badge.
class XubiPainter extends CustomPainter {
  const XubiPainter(this.step);
  final int step;
  @override
  void paint(Canvas c, Size s) {
    c.scale(s.width / 280, s.height / 280);
    const white = Colors.white, teal = Color(0xff16cbbc);
    Paint gloss(Rect r, List<Color> colors) => Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: colors,
      ).createShader(r);
    void shell(Rect r, double radius, {bool accent = false}) {
      final rr = RRect.fromRectAndRadius(r, Radius.circular(radius));
      c.drawShadow(Path()..addRRect(rr), midnight.withAlpha(100), 6, false);
      c.drawRRect(
        rr,
        gloss(
          r,
          accent
              ? [mint, teal, const Color(0xff008099)]
              : [
                  white,
                  white,
                  const Color(0xffbec7ee),
                  const Color(0xff939ed5),
                ],
        ),
      );
    }

    c.drawCircle(
      const Offset(140, 136),
      116,
      Paint()..color = white.withAlpha(85),
    );
    c.drawOval(
      const Rect.fromLTWH(82, 258, 116, 11),
      Paint()..color = midnight.withAlpha(32),
    );
    c.save();
    c.translate(140, 135);
    c.rotate(step.isEven ? -.10 : .09);
    c.translate(-140, -135);
    shell(const Rect.fromLTWH(82, 147, 116, 98), 49);
    for (final side in [-1, 1]) {
      c.save();
      c.translate(140 + side * 65, 174);
      c.rotate(side * (side == 1 && step.isEven ? -2.15 : -.48));
      shell(const Rect.fromLTWH(-15, -10, 32, 69), 16);
      c.restore();
    }
    shell(const Rect.fromLTWH(115, 180, 50, 50), 23, accent: true);
    final cross = Paint()
      ..color = white
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round;
    c.drawLine(const Offset(132, 197), const Offset(148, 213), cross);
    c.drawLine(const Offset(148, 197), const Offset(132, 213), cross);
    shell(const Rect.fromLTWH(135, 21, 10, 40), 5);
    shell(const Rect.fromLTWH(128, 10, 24, 24), 12, accent: true);
    shell(const Rect.fromLTWH(33, 78, 214, 62), 28, accent: true);
    shell(const Rect.fromLTWH(46, 40, 188, 137), 58);
    const face = Rect.fromLTWH(60, 61, 160, 100);
    c.drawRRect(
      RRect.fromRectAndRadius(face, const Radius.circular(46)),
      gloss(face, [const Color(0xff333466), const Color(0xff10112f), midnight]),
    );
    final light = Paint()
      ..color = const Color(0xff76fff2)
      ..strokeWidth = 9
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (final x in [106.0, 174.0]) {
      if (step % 3 == 0 || step == 2 && x > 150) {
        c.drawArc(Rect.fromLTWH(x - 13, 99, 26, 26), 3.45, 2.52, false, light);
      } else {
        c.drawOval(
          Rect.fromCenter(center: Offset(x, 106), width: 21, height: 30),
          Paint()..color = mint,
        );
        c.drawCircle(Offset(x + 3, 100), 5, Paint()..color = white);
      }
      c.drawOval(
        Rect.fromCenter(
          center: Offset(x + (x < 120 ? -13 : 13), 131),
          width: 15,
          height: 7,
        ),
        Paint()..color = peach,
      );
    }
    c.drawArc(
      const Rect.fromLTWH(129, 119, 22, 18),
      .25,
      2.64,
      false,
      light
        ..strokeWidth = 4
        ..color = white,
    );
    c.restore();
    for (final o in [
      const Offset(39, 40),
      const Offset(253, 157),
      const Offset(46, 224),
    ]) {
      c.drawPath(
        Path()
          ..moveTo(o.dx, o.dy - 12)
          ..relativeLineTo(4, 8)
          ..relativeLineTo(8, 4)
          ..relativeLineTo(-8, 4)
          ..relativeLineTo(-4, 8)
          ..relativeLineTo(-4, -8)
          ..relativeLineTo(-8, -4)
          ..relativeLineTo(8, -4)
          ..close(),
        Paint()..color = white,
      );
    }
  }

  @override
  bool shouldRepaint(XubiPainter oldDelegate) => step != oldDelegate.step;
}
