import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../theme/app_theme.dart';
import 'glass_container.dart';

class GlassEntrance extends StatelessWidget {
  final Widget child;
  final int index;
  final Duration? duration;
  const GlassEntrance({
    super.key,
    required this.child,
    this.index = 0,
    this.duration,
  });

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    final animationDuration = duration ?? const Duration(milliseconds: 480);
    if (animationDuration == Duration.zero) return child;
    final delay = Duration(milliseconds: math.min(index, 9) * 65);
    return child
        .animate(delay: delay)
        .fadeIn(duration: animationDuration, curve: Curves.easeOutCubic)
        .slideY(begin: 0.045, end: 0, duration: animationDuration);
  }
}

class GlassNavDestination {
  final IconData icon;
  final String label;
  const GlassNavDestination({required this.icon, required this.label});
}

class GlassBottomNavBar extends StatelessWidget {
  final int selectedIndex;
  final List<GlassNavDestination> destinations;
  final ValueChanged<int> onSelected;

  const GlassBottomNavBar({
    super.key,
    required this.selectedIndex,
    required this.destinations,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      child: GlassContainer(
        borderRadius: BorderRadius.circular(999),
        blurSigma: AppBlur.subtle,
        enableBlur: true,
        padding: const EdgeInsets.all(4),
        child: Row(
          children: List.generate(destinations.length, (index) {
            final item = destinations[index];
            final selected = selectedIndex == index;
            return Expanded(
              child: Semantics(
                button: true,
                selected: selected,
                label: item.label,
                child: InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: () => onSelected(index),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOutCubic,
                    constraints: const BoxConstraints(minHeight: 48),
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    decoration: BoxDecoration(
                      color: selected
                          ? palette.primary.withValues(alpha: 0.14)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          item.icon,
                          size: 20,
                          color: selected
                              ? palette.primary
                              : palette.textSecondary,
                        ),
                        Text(
                          item.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }),
        ),
      ),
    );
  }
}

class GlassTabBar extends StatelessWidget {
  final List<String> tabs;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  const GlassTabBar({
    super.key,
    required this.tabs,
    required this.selectedIndex,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    return GlassContainer(
      blurSigma: 0,
      borderRadius: BorderRadius.circular(999),
      padding: const EdgeInsets.all(4),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: List.generate(tabs.length, (index) {
            final selected = index == selectedIndex;
            return Semantics(
              button: true,
              selected: selected,
              child: InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: () => onSelected(index),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  constraints: const BoxConstraints(
                    minWidth: 88,
                    minHeight: 44,
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selected
                        ? palette.primary.withValues(alpha: 0.16)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(tabs[index], textAlign: TextAlign.center),
                ),
              ),
            );
          }),
        ),
      ),
    );
  }
}

class GlassSearchBar extends StatelessWidget {
  final TextEditingController controller;
  final ValueChanged<String>? onChanged;
  final String hintText;

  const GlassSearchBar({
    super.key,
    required this.controller,
    this.onChanged,
    this.hintText = 'Search',
  });

  @override
  Widget build(BuildContext context) {
    return GlassContainer(
      blurSigma: 0,
      borderRadius: BorderRadius.circular(999),
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        decoration: InputDecoration(
          prefixIcon: const Icon(Icons.search, size: 20),
          hintText: hintText,
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 14),
        ),
      ),
    );
  }
}

class GlassIconTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final VoidCallback? onTap;

  const GlassIconTile({
    super.key,
    required this.icon,
    required this.title,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    return GlassContainer(
      blurSigma: AppBlur.subtle,
      enableBlur: true,
      borderRadius: BorderRadius.circular(AppRadius.medium),
      onTap: onTap,
      padding: const EdgeInsets.all(AppSpacing.x4),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: [
                  palette.primary.withValues(alpha: 0.2),
                  palette.accent.withValues(alpha: 0.18),
                ],
              ),
            ),
            child: Icon(icon, size: 24, color: palette.primary),
          ),
          const SizedBox(height: AppSpacing.x2),
          Flexible(
            child: Text(
              title,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

class MetricRing extends StatelessWidget {
  final double value;
  final String label;
  final Color? color;

  const MetricRing({
    super.key,
    required this.value,
    required this.label,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    final fraction = value.clamp(0, 100) / 100;
    final ringColor = color ?? palette.primary;
    return Semantics(
      label: '$label, ${value.toStringAsFixed(0)} percent',
      child: SizedBox(
        width: 92,
        height: 92,
        child: Stack(
          alignment: Alignment.center,
          children: [
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: fraction),
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 450),
              curve: Curves.easeOutCubic,
              builder: (context, progress, _) => CircularProgressIndicator(
                value: progress,
                strokeWidth: 8,
                backgroundColor: ringColor.withValues(alpha: 0.14),
                color: ringColor,
                strokeCap: StrokeCap.round,
              ),
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${value.toStringAsFixed(0)}%',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text(label, style: Theme.of(context).textTheme.labelSmall),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class PulsingMicButton extends StatefulWidget {
  final bool listening;
  final VoidCallback onPressed;
  const PulsingMicButton({
    super.key,
    required this.listening,
    required this.onPressed,
  });

  @override
  State<PulsingMicButton> createState() => _PulsingMicButtonState();
}

class _PulsingMicButtonState extends State<PulsingMicButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 850),
    );
  }

  @override
  void didUpdateWidget(covariant PulsingMicButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.listening && !oldWidget.listening) {
      _controller.repeat(reverse: true);
    } else if (!widget.listening) {
      _controller.stop();
      _controller.value = 0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    final disabledMotion = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      button: true,
      label: widget.listening
          ? 'Stop voice recording'
          : 'Start voice recording',
      child: GestureDetector(
        onTap: widget.onPressed,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final pulse = widget.listening && !disabledMotion
                ? 1 + (_controller.value * 0.08)
                : 1.0;
            return Transform.scale(
              scale: pulse,
              child: Container(
                width: 112,
                height: 112,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [palette.primary, palette.accent],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: palette.primary.withValues(
                        alpha: widget.listening ? 0.38 : 0.22,
                      ),
                      blurRadius: widget.listening ? 32 : 20,
                      spreadRadius: widget.listening ? 4 : 0,
                    ),
                  ],
                ),
                child: Icon(
                  widget.listening ? Icons.stop : Icons.mic,
                  color: AppColors.surface,
                  size: 40,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class VoiceWaveform extends StatefulWidget {
  final bool active;
  const VoiceWaveform({super.key, required this.active});

  @override
  State<VoiceWaveform> createState() => _VoiceWaveformState();
}

class _VoiceWaveformState extends State<VoiceWaveform>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
  }

  @override
  void didUpdateWidget(covariant VoiceWaveform oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active) {
      _controller.repeat(reverse: true);
    } else {
      _controller.stop();
      _controller.value = 0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    return SizedBox(
      height: 48,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(24, (index) {
            final base = 8 + ((index * 7) % 18);
            final active =
                widget.active && !MediaQuery.disableAnimationsOf(context);
            final wave = active
                ? math.sin((_controller.value * math.pi * 2) + index) * 10
                : 0.0;
            return Container(
              width: 3,
              height: (base + wave).clamp(4, 42),
              margin: const EdgeInsets.symmetric(horizontal: 2),
              decoration: BoxDecoration(
                color: palette.primary.withValues(alpha: 0.75),
                borderRadius: BorderRadius.circular(99),
              ),
            );
          }),
        ),
      ),
    );
  }
}

class ScanLineOverlay extends StatefulWidget {
  final bool active;
  const ScanLineOverlay({super.key, this.active = true});

  @override
  State<ScanLineOverlay> createState() => _ScanLineOverlayState();
}

class _ScanLineOverlayState extends State<ScanLineOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    );
    if (widget.active) _controller.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(covariant ScanLineOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) {
      _controller.repeat(reverse: true);
    } else if (!widget.active) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => Align(
          alignment: Alignment(0, -0.9 + (_controller.value * 1.8)),
          child: Container(
            height: 2,
            decoration: BoxDecoration(
              color: palette.primary,
              boxShadow: [
                BoxShadow(
                  color: palette.primary.withValues(alpha: 0.5),
                  blurRadius: 10,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
