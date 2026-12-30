import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'glass_container.dart';

enum GlassButtonStyle { primary, secondary, icon }

class GlassButton extends StatefulWidget {
  final String? label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool loading;
  final GlassButtonStyle style;

  const GlassButton({
    super.key,
    this.label,
    this.icon,
    this.onPressed,
    this.loading = false,
    this.style = GlassButtonStyle.primary,
  }) : assert(label != null || icon != null);

  @override
  State<GlassButton> createState() => _GlassButtonState();
}

class _GlassButtonState extends State<GlassButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final iconOnly = widget.style == GlassButtonStyle.icon;
    final primary = widget.style == GlassButtonStyle.primary;
    final foreground = primary ? AppColors.surface : palette.textPrimary;

    return Semantics(
      button: true,
      label: widget.label,
      enabled: widget.onPressed != null && !widget.loading,
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapCancel: () => setState(() => _pressed = false),
        onTapUp: (_) => setState(() => _pressed = false),
        onTap: widget.loading ? null : widget.onPressed,
        child: AnimatedScale(
          scale: _pressed && !reduceMotion ? 0.96 : 1,
          duration: const Duration(milliseconds: 150),
          curve: Curves.easeOutCubic,
          child: GlassContainer(
            blurSigma: AppBlur.subtle,
            borderRadius: BorderRadius.circular(
              iconOnly ? 16 : AppRadius.small,
            ),
            fillColor: primary ? palette.primary : palette.glassFill,
            padding: EdgeInsets.symmetric(
              horizontal: iconOnly ? 12 : AppSpacing.x4,
              vertical: iconOnly ? 12 : 13,
            ),
            child: SizedBox(
              height: iconOnly ? 24 : 22,
              width: iconOnly ? 24 : null,
              child: widget.loading
                  ? const Center(
                      child: SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (widget.icon != null)
                          Icon(widget.icon, size: 20, color: foreground),
                        if (!iconOnly &&
                            widget.icon != null &&
                            widget.label != null)
                          const SizedBox(width: AppSpacing.x2),
                        if (!iconOnly && widget.label != null)
                          Flexible(
                            child: Text(
                              widget.label!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: foreground,
                                fontWeight: FontWeight.w600,
                              ),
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
