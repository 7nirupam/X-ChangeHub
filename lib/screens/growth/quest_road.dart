import 'package:flutter/material.dart';

const stops = [
  'Find your gaps',
  'Guided practice',
  'Project portfolio',
  'Mock interview',
  'Job applications',
];
const _icons = [
  Icons.explore,
  Icons.bolt,
  Icons.construction,
  Icons.mic,
  Icons.emoji_events,
];
const _colors = [
  Color(0xffffcf55),
  Color(0xff92e5c4),
  Color(0xffffac97),
  Color(0xffbeaaff),
  Color(0xff90dafa),
];
const _ink = Color(0xff1c2140);

class QuestRoad extends StatelessWidget {
  const QuestRoad({
    super.key,
    required this.stage,
    required this.open,
    required this.active,
  });
  final int stage;
  final ValueChanged<int> open;
  final String active;
  @override
  Widget build(BuildContext context) {
    final height =
        116.0 * MediaQuery.textScalerOf(context).scale(1).clamp(1, 2);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xffeff1fc),
        borderRadius: BorderRadius.circular(28),
      ),
      child: CustomPaint(
        painter: _Road(stage),
        child: Column(
          children: [
            for (int i = 0; i < 5; i++)
              SizedBox(
                height: height,
                child: LayoutBuilder(
                  builder: (context, size) {
                    final locked = i > stage, done = i < stage;
                    final color = locked ? const Color(0xffd9dded) : _colors[i];
                    final right = i.isOdd;
                    return Stack(
                      alignment: Alignment.center,
                      children: [
                        Positioned(
                          left: size.maxWidth * (right ? .79 : .21) - 32,
                          child: Semantics(
                            label: stops[i],
                            button: true,
                            enabled: !locked,
                            child: GestureDetector(
                              onTap: locked ? null : () => open(i),
                              child: Container(
                                width: 64,
                                height: 64,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: color,
                                  border: Border.all(
                                    color: Colors.white,
                                    width: 4,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Color.lerp(color, _ink, .35)!,
                                      offset: const Offset(0, 5),
                                    ),
                                  ],
                                ),
                                child: Icon(
                                  locked
                                      ? Icons.lock_outline
                                      : done
                                      ? Icons.check_rounded
                                      : _icons[i],
                                  size: 32,
                                  color: _ink,
                                ),
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          left: right ? 12 : size.maxWidth * .37,
                          right: right ? size.maxWidth * .37 : 12,
                          child: TextButton(
                            onPressed: locked ? null : () => open(i),
                            style: TextButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: _ink,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(18),
                              ),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  stops[i],
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                Text(
                                  done
                                      ? '★ Earned · Review'
                                      : locked
                                      ? 'Locked · 0${i + 1}'
                                      : active,
                                  style: const TextStyle(fontSize: 12),
                                  textAlign: TextAlign.center,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Road extends CustomPainter {
  final int stage;
  _Road(this.stage);
  @override
  void paint(Canvas canvas, Size size) {
    final h = size.height / 5;
    Offset point(int i) =>
        Offset(size.width * (i.isOdd ? .79 : .21), h * (i + .5));
    for (int i = 0; i < 4; i++) {
      final a = point(i), b = point(i + 1);
      final path = Path()
        ..moveTo(a.dx, a.dy)
        ..cubicTo(a.dx, a.dy + h * .83, b.dx, b.dy - h * .83, b.dx, b.dy);
      final brush = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 23
        ..color = i < stage ? const Color(0xff347865) : _ink;
      canvas.drawPath(path, brush);
      brush
        ..strokeWidth = 2
        ..color = Colors.white70;
      final metric = path.computeMetrics().first;
      for (double d = 0; d < metric.length; d += 14) {
        canvas.drawPath(metric.extractPath(d, d + 6), brush);
      }
    }
  }

  @override
  bool shouldRepaint(_Road old) => old.stage != stage;
}
