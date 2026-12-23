import 'package:flutter/material.dart';
import '../../utils/responsive.dart';

const midnight = Color(0xff191936),
    mint = Color(0xffa3eed7),
    peach = Color(0xffffb89f),
    sky = Color(0xffb4dcff),
    lilac = Color(0xffc6baff),
    sun = Color(0xffffde78);

class Scout extends CustomPainter {
  const Scout();
  @override
  void paint(Canvas c, Size s) {
    c.scale(s.width / 130, s.height / 140);
    final p = Paint();
    void dot(double x, double y, double r, Color color) =>
        c.drawCircle(Offset(x, y), r, p..color = color);
    void box(double x, double y, double w, double h, double r, Color color) =>
        c.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x, y, w, h),
            Radius.circular(r),
          ),
          p..color = color,
        );
    c.drawOval(
      const Rect.fromLTWH(35, 126, 62, 8),
      p..color = midnight.withAlpha(38),
    );
    dot(64, 69, 54, Colors.white.withAlpha(100));
    c.translate(65, 65);
    c.rotate(-.11);
    c.translate(-65, -65);
    box(61, 10, 5, 22, 3, midnight);
    dot(63, 10, 8, midnight);
    dot(63, 9, 5, sun);
    box(41, 77, 47, 44, 19, midnight);
    box(45, 79, 39, 37, 16, Colors.white);
    dot(65, 101, 10, lilac);
    dot(65, 101, 5, midnight);
    box(22, 82, 15, 26, 8, midnight);
    box(25, 85, 9, 18, 6, sun);
    box(95, 72, 16, 27, 8, midnight);
    box(98, 75, 10, 18, 6, sun);
    box(9, 42, 111, 30, 12, midnight);
    box(12, 46, 105, 21, 10, sun);
    box(18, 22, 93, 69, 27, midnight);
    box(22, 26, 85, 60, 23, Colors.white);
    box(28, 36, 73, 43, 19, midnight);
    for (final x in [48.0, 80.0]) {
      box(x - 4, 45, 8, 15, 4, mint);
      dot(x + 1, 48, 2, Colors.white);
    }
    c.drawArc(
      const Rect.fromLTWH(58, 57, 13, 10),
      0,
      3.14,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = Colors.white,
    );
    for (final o in [const Offset(114, 20), const Offset(12, 107)]) {
      c.drawPath(
        Path()
          ..moveTo(o.dx, o.dy - 10)
          ..relativeLineTo(3, 7)
          ..relativeLineTo(7, 3)
          ..relativeLineTo(-7, 3)
          ..relativeLineTo(-3, 7)
          ..relativeLineTo(-3, -7)
          ..relativeLineTo(-7, -3)
          ..relativeLineTo(7, -3)
          ..close(),
        p..color = midnight,
      );
    }
  }

  @override
  bool shouldRepaint(Scout oldDelegate) => false;
}

class StudioHero extends StatelessWidget {
  const StudioHero(
    this.tag,
    this.title,
    this.detail, {
    super.key,
    this.tint = lilac,
    this.action,
    this.tap,
  });
  final String tag, title, detail;
  final Color tint;
  final String? action;
  final VoidCallback? tap;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final compact = constraints.maxWidth < 360;
      return Material(
        color: tint,
        borderRadius: BorderRadius.circular(28),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: tap,
          child: Padding(
            padding: EdgeInsets.all(compact ? 14 : 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  tag,
                  style: const TextStyle(
                    color: midnight,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.5,
                    fontSize: 11,
                  ),
                ),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: TextStyle(
                              color: midnight,
                              fontWeight: FontWeight.w900,
                              fontSize: compact ? 20 : 24,
                              height: 1.1,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            detail,
                            style: const TextStyle(color: midnight, fontSize: 14),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    CustomPaint(
                      size: compact ? const Size(70, 78) : const Size(94, 104),
                      painter: const Scout(),
                    ),
                  ],
                ),
                if (action != null) ...[
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: midnight,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: tap,
                    icon: const Icon(Icons.arrow_forward_rounded),
                    label: Text(action!),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    },
  );
}

class StudioGrid extends StatelessWidget {
  const StudioGrid(this.items, {super.key});
  final List<(String, IconData, Color, VoidCallback)> items;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (c, b) {
      final columns = b.maxWidth >= ResponsiveBreakpoints.laptopMin
          ? 4
          : b.maxWidth >= ResponsiveBreakpoints.tabletMin
              ? 3
              : b.maxWidth >= 310
                  ? 2
                  : 1;
      const spacing = 10.0;
      final tileWidth = (b.maxWidth - spacing * (columns - 1)) / columns;
      return Wrap(
        spacing: spacing,
        runSpacing: spacing,
        children: [
          for (final item in items)
            SizedBox(
              width: tileWidth > 0 ? tileWidth : b.maxWidth,
              child: Material(
                color: item.$3,
                borderRadius: BorderRadius.circular(23),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: item.$4,
                  child: Padding(
                    padding: const EdgeInsets.all(13),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            CircleAvatar(
                              radius: 18,
                              backgroundColor: Colors.white,
                              child: Icon(item.$2, color: midnight, size: 20),
                            ),
                            const Icon(
                              Icons.north_east_rounded,
                              color: midnight,
                              size: 18,
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight:
                                MediaQuery.textScalerOf(context).scale(16) *
                                2.24,
                          ),
                          child: Text(
                            item.$1,
                            style: const TextStyle(
                              color: midnight,
                              fontWeight: FontWeight.w800,
                              fontSize: 16,
                              height: 1.12,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}

class AnswerCard extends StatelessWidget {
  const AnswerCard(
    this.index,
    this.text,
    this.tap, {
    super.key,
    this.selected = false,
  });
  final int index;
  final String text;
  final VoidCallback? tap;
  final bool selected;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Material(
      color: selected ? midnight : [sky, mint, sun, peach][index],
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: tap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              CircleAvatar(
                radius: 15,
                backgroundColor: Colors.white,
                child: selected
                    ? const Icon(Icons.done, color: midnight, size: 18)
                    : Text(
                        '${index + 1}',
                        style: const TextStyle(
                          color: midnight,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  text,
                  style: TextStyle(
                    color: selected ? Colors.white : midnight,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
