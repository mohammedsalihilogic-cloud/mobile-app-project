import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Static, code-drawn background shared by every app screen.
class AppBackground extends StatefulWidget {
  final Widget child;

  const AppBackground({super.key, required this.child});

  @override
  State<AppBackground> createState() => _AppBackgroundState();
}

class _AppBackgroundState extends State<AppBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController controller;

  @override
  void initState() {
    super.initState();
    controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 18),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      controller.stop();
      controller.value = 0;
    } else if (!controller.isAnimating) {
      controller.repeat();
    }
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final palette = context.appPalette;
    return RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: [
          AnimatedBuilder(
            animation: controller,
            builder: (context, _) => Positioned.fill(
              child: CustomPaint(
                painter: _AppBackgroundPainter(
                  controller.value,
                  isDark,
                  palette,
                ),
              ),
            ),
          ),
          widget.child,
        ],
      ),
    );
  }
}

class _AppBackgroundPainter extends CustomPainter {
  final double phase;
  final bool isDark;
  final AppPalette palette;

  const _AppBackgroundPainter(this.phase, this.isDark, this.palette);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    if (isDark) {
      canvas.drawRect(
        rect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              palette.background,
              palette.surface,
              palette.gradientEnd.withValues(alpha: .24),
            ],
          ).createShader(rect),
      );
      canvas.drawCircle(
        Offset(size.width * .94, size.height * .12),
        size.shortestSide * .42,
        Paint()
          ..shader =
              RadialGradient(
                colors: [
                  palette.gradientEnd.withValues(alpha: .18),
                  palette.gradientEnd.withValues(alpha: 0),
                ],
              ).createShader(
                Rect.fromCircle(
                  center: Offset(size.width * .94, size.height * .12),
                  radius: size.shortestSide * .42,
                ),
              ),
      );
      canvas.drawCircle(
        Offset(size.width * .08, size.height * .78),
        size.shortestSide * .32,
        Paint()
          ..shader =
              RadialGradient(
                colors: [
                  palette.primary.withValues(alpha: .14),
                  palette.primary.withValues(alpha: 0),
                ],
              ).createShader(
                Rect.fromCircle(
                  center: Offset(size.width * .08, size.height * .78),
                  radius: size.shortestSide * .32,
                ),
              ),
      );
      return;
    }

    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFCFE3FF), Color(0xFFE9E4FF), Color(0xFFF7FBFF)],
          stops: [0, .55, 1],
        ).createShader(rect),
    );

    final topWave = Path()
      ..moveTo(size.width, 0)
      ..lineTo(size.width * .58, 0)
      ..cubicTo(
        size.width * .72,
        size.height * .09,
        size.width * 1.08,
        size.height * .14,
        size.width,
        size.height * .27,
      )
      ..close();
    canvas.drawPath(topWave, Paint()..color = const Color(0x3D168BFF));

    final drift = (phase - .5) * 12;
    final blueWave = Path()
      ..moveTo(0, size.height * .82)
      ..cubicTo(
        size.width * .18 + drift,
        size.height * .73,
        size.width * .68 + drift,
        size.height * .94,
        size.width,
        size.height * .78,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(blueWave, Paint()..color = const Color(0x568FB8FF));

    final violetWave = Path()
      ..moveTo(0, size.height * .88)
      ..cubicTo(
        size.width * .28 - drift,
        size.height * .76,
        size.width * .70 - drift,
        size.height * .94,
        size.width,
        size.height * .84,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(violetWave, Paint()..color = const Color(0x51B9A6FF));

    for (final circle in [
      (
        Offset(
          size.width * .11 + 5 * (phase * 2 - 1),
          size.height * .18 + 4 * (phase * 2 - 1).abs(),
        ),
        20.0,
        const Color(0x55168BFF),
      ),
      (
        Offset(
          size.width * .86 - 4 * (phase * 2 - 1),
          size.height * .38 + 5 * (phase * 2 - 1).abs(),
        ),
        16.0,
        const Color(0x4DB9A6FF),
      ),
      (
        Offset(
          size.width * .16 + 3 * phase,
          size.height * .67 + 4 * (0.5 - phase).abs(),
        ),
        12.0,
        const Color(0x4D57B894),
      ),
    ]) {
      canvas.drawCircle(circle.$1, circle.$2, Paint()..color = circle.$3);
    }

    for (final origin in [
      Offset(10, size.height * .18),
      Offset(size.width - 34, size.height * .62),
    ]) {
      for (var row = 0; row < 4; row++) {
        for (var column = 0; column < 4; column++) {
          canvas.drawCircle(
            origin.translate(column * 8.0, row * 8.0),
            1.2,
            Paint()..color = const Color(0x332457D6),
          );
        }
      }
    }

    final skylinePaint = Paint()..color = const Color(0x1A0049E6);
    final skylineBottom = size.height * .88;
    for (var i = 0; i < 7; i++) {
      final width = 18.0 + (i % 3) * 8;
      final height = 12.0 + (i % 4) * 7;
      final left = size.width * .48 + i * 22;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(left, skylineBottom - height, width, height),
          const Radius.circular(3),
        ),
        skylinePaint,
      );
    }

    _paintOfficeScene(canvas, size);
  }

  void _paintOfficeScene(Canvas canvas, Size size) {
    final right = size.width;
    final baseY = size.height * .70;
    final deskPaint = Paint()..color = const Color(0xFFFFFFFF);
    final linePaint = Paint()
      ..color = const Color(0x85168BFF)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(size.width * .12, size.height * .34, 104, 14),
        const Radius.circular(7),
      ),
      Paint()..color = const Color(0x75FFFFFF),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(size.width * .18, size.height * .36, 78, 54),
        const Radius.circular(9),
      ),
      Paint()..color = const Color(0xEFFFFFFF),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(size.width * .21, size.height * .38, 62, 42),
        const Radius.circular(6),
      ),
      linePaint,
    );
    canvas.drawLine(
      Offset(size.width * .31, size.height * .47),
      Offset(size.width * .31, size.height * .52),
      linePaint,
    );

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(18, baseY - 118, 58, 88),
        const Radius.circular(10),
      ),
      Paint()..color = const Color(0x62FFFFFF),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(24, baseY - 112, 46, 76),
        const Radius.circular(7),
      ),
      linePaint,
    );
    for (var i = 0; i < 3; i++) {
      canvas.drawLine(
        Offset(28, baseY - 96 + i * 22),
        Offset(66, baseY - 96 + i * 22),
        linePaint,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(31, baseY - 101 + i * 22, 10, 14),
          const Radius.circular(3),
        ),
        Paint()
          ..color = i.isEven
              ? const Color(0x774E86D8)
              : const Color(0x7757B894),
      );
    }

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(right - 132, baseY - 8, 40, 7),
        const Radius.circular(4),
      ),
      Paint()..color = const Color(0x66FFFFFF),
    );
    canvas.drawLine(
      Offset(right - 112, baseY - 8),
      Offset(right - 112, baseY - 46),
      linePaint,
    );
    canvas.drawCircle(
      Offset(right - 112, baseY - 52),
      8,
      Paint()..color = const Color(0x6657B894),
    );

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(right - 116, baseY - 28, 96, 10),
        const Radius.circular(6),
      ),
      deskPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(right - 104, baseY - 62, 72, 46),
        const Radius.circular(8),
      ),
      Paint()..color = const Color(0xB8FFFFFF),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(right - 99, baseY - 57, 62, 36),
        const Radius.circular(5),
      ),
      linePaint,
    );
    canvas.drawLine(
      Offset(right - 68, baseY - 21),
      Offset(right - 68, baseY - 4),
      linePaint,
    );

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(right - 132, baseY - 8, 40, 7),
        const Radius.circular(4),
      ),
      Paint()..color = const Color(0x66FFFFFF),
    );
    canvas.drawLine(
      Offset(right - 112, baseY - 8),
      Offset(right - 112, baseY - 46),
      linePaint,
    );
    canvas.drawCircle(
      Offset(right - 112, baseY - 52),
      8,
      Paint()..color = const Color(0x6657B894),
    );
  }

  @override
  bool shouldRepaint(covariant _AppBackgroundPainter oldDelegate) =>
      oldDelegate.isDark != isDark;
}
