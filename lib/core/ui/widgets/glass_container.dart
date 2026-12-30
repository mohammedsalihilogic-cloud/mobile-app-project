import 'dart:ui';

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// A bounded, RepaintBoundary-wrapped translucent surface.
/// Keeps blur depth shallow and has a solid fallback for low-end/reduced-effects devices.
class GlassContainer extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final BorderRadius borderRadius;
  final double blurSigma;
  final bool enableBlur;
  final Color? fillColor;
  final Color? borderColor;
  final List<BoxShadow>? shadows;
  final VoidCallback? onTap;

  const GlassContainer({
    super.key,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.borderRadius = appLeafShape,
    this.blurSigma = AppBlur.medium,
    this.enableBlur = false,
    this.fillColor,
    this.borderColor,
    this.shadows,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    final config = context.glassConfig;
    final effectiveBlur = enableBlur ? config.effectiveBlur(blurSigma) : 0.0;
    final border = borderColor ?? palette.glassBorder;
    final surface = Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: fillColor ?? palette.glassFill,
        borderRadius: borderRadius,
        border: Border.all(color: border, width: 1),
        boxShadow:
            shadows ??
            [
              BoxShadow(
                color: palette.glassShadow,
                blurRadius: 22,
                offset: const Offset(0, 10),
              ),
            ],
      ),
      padding: padding,
      child: onTap == null
          ? child
          : Material(
              color: Colors.transparent,
              borderRadius: borderRadius,
              child: InkWell(
                borderRadius: borderRadius,
                onTap: onTap,
                child: child,
              ),
            ),
    );

    return RepaintBoundary(
      child: effectiveBlur == 0
          ? surface
          : ClipRRect(
              borderRadius: borderRadius,
              child: BackdropFilter(
                filter: ImageFilter.blur(
                  sigmaX: effectiveBlur,
                  sigmaY: effectiveBlur,
                ),
                child: surface,
              ),
            ),
    );
  }
}

typedef GlassCard = GlassContainer;
