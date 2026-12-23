import 'package:flutter/material.dart';
import '../../screens/growth/studio_art.dart';
export '../../screens/growth/studio_art.dart';

enum Scene { peers, market, group, awards }

class FeaturePanel extends StatelessWidget {
  const FeaturePanel(
    this.scene,
    this.title,
    this.subtitle, {
    super.key,
    this.label,
    this.onTap,
  });
  final Scene scene;
  final String title, subtitle;
  final String? label;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final compact = constraints.maxWidth < 360;
      return Material(
        color: [mint, peach, sky, sun][scene.index],
        borderRadius: BorderRadius.circular(26),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.all(compact ? 14 : 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: TextStyle(
                              fontSize: compact ? 19 : 22,
                              height: 1.08,
                              letterSpacing: -.5,
                              color: midnight,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            subtitle,
                            style: const TextStyle(
                              fontSize: 14,
                              height: 1.3,
                              color: midnight,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    CustomPaint(
                      size: compact ? const Size(66, 70) : const Size(88, 92),
                      painter: ScenePainter(scene),
                    ),
                  ],
                ),
                if (label != null) ...[
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    onPressed: onTap,
                    icon: const Icon(Icons.arrow_forward_rounded),
                    label: Text(label!),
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

class ScenePainter extends CustomPainter {
  const ScenePainter(this.scene);
  final Scene scene;
  @override
  void paint(Canvas c, Size size) {
    c.scale(size.width / 112, size.height / 116);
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
    void shape(List<Offset> points, Color color) =>
        c.drawPath(Path()..addPolygon(points, true), p..color = color);
    void star(double x, double y, double a, Color color) {
      c.save();
      c.translate(x, y);
      c.scale(a);
      shape(const [
        Offset(0, -10),
        Offset(3, -3),
        Offset(10, 0),
        Offset(3, 3),
        Offset(0, 10),
        Offset(-3, 3),
        Offset(-10, 0),
        Offset(-3, -3),
      ], color);
      c.restore();
    }

    dot(56, 57, 48, Colors.white.withAlpha(115));
    c.drawOval(
      const Rect.fromLTWH(21, 100, 68, 8),
      p..color = midnight.withAlpha(36),
    );
    c.save();
    c.translate(56, 58);
    c.rotate(-.13);
    c.translate(-56, -58);
    switch (scene) {
      case Scene.peers:
        box(5, 18, 75, 54, 18, midnight);
        shape(const [Offset(17, 63), Offset(17, 87), Offset(42, 63)], midnight);
        for (final x in [24.0, 41.0, 58.0]) {
          dot(x, 41, 5, mint);
        }
        box(40, 51, 65, 39, 15, Colors.white);
        shape(const [
          Offset(77, 83),
          Offset(92, 100),
          Offset(92, 83),
        ], Colors.white);
        box(52, 66, 40, 6, 3, midnight);
        shape(const [Offset(75, 57), Offset(93, 69), Offset(75, 81)], midnight);
      case Scene.market:
        box(35, 16, 42, 30, 10, midnight);
        box(42, 23, 28, 20, 5, Colors.white);
        box(11, 34, 92, 61, 12, midnight);
        box(15, 38, 84, 52, 9, sun);
        box(11, 31, 92, 35, 11, midnight);
        box(15, 35, 84, 26, 8, Colors.white);
        box(48, 52, 17, 23, 5, midnight);
        box(52, 56, 9, 14, 3, peach);
      case Scene.group:
        for (final (x, y, color) in [
          (27.0, 46.0, lilac),
          (84.0, 40.0, sun),
          (55.0, 56.0, mint),
        ]) {
          box(x - 21, y + 13, 42, 27, 14, midnight);
          box(x - 18, y + 16, 36, 21, 12, color);
          dot(x, y, 19, midnight);
          dot(x, y, 16, color);
          dot(x - 6, y, 2.5, midnight);
          dot(x + 6, y, 2.5, midnight);
        }
      case Scene.awards:
        shape(const [
          Offset(22, 5),
          Offset(46, 5),
          Offset(75, 58),
          Offset(52, 61),
        ], midnight);
        shape(const [
          Offset(67, 5),
          Offset(91, 5),
          Offset(59, 62),
          Offset(36, 60),
        ], lilac);
        dot(55, 65, 34, midnight);
        dot(55, 65, 30, Colors.white);
        dot(55, 65, 24, sun);
        star(55, 65, 2, midnight);
    }
    c.restore();
    star(93, 15, 1, midnight);
    star(11, 16, .6, Colors.white);
    star(13, 94, .8, midnight);
  }

  @override
  bool shouldRepaint(ScenePainter oldDelegate) => oldDelegate.scene != scene;
}

class SceneEmpty extends StatelessWidget {
  const SceneEmpty(
    this.scene,
    this.title,
    this.detail, {
    super.key,
    this.action,
    this.tap,
  });
  final Scene scene;
  final String title, detail;
  final String? action;
  final VoidCallback? tap;
  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(18, 24, 18, 90),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: FeaturePanel(scene, title, detail, label: action, onTap: tap),
      ),
    ),
  );
}
