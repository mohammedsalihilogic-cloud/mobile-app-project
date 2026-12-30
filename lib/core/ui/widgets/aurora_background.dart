import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Shared white-blue page background with soft radial brand blobs.
class AuroraBackground extends StatelessWidget {
  final Widget child;

  const AuroraBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      const ColoredBox(color: AppColors.background),
      const Positioned(
        top: -150,
        left: -180,
        child: _Blob(size: 390, color: Color(0x407DA8FF)),
      ),
      const Positioned(
        top: 210,
        right: -150,
        child: _Blob(size: 320, color: Color(0x38B9A2FF)),
      ),
      const Positioned(
        bottom: -170,
        left: -40,
        child: _Blob(size: 340, color: Color(0x457DE8C8)),
      ),
      child,
    ],
  );
}

class _Blob extends StatelessWidget {
  final double size;
  final Color color;

  const _Blob({required this.size, required this.color});

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [color, color.withValues(alpha: 0)],
          ),
        ),
      ),
    ),
  );
}
