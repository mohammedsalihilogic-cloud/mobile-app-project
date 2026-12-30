import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'glass_container.dart';

class StatCard extends StatefulWidget {
  final IconData icon;
  final String label;
  final num value;
  final num? trend;
  final String prefix;
  final VoidCallback? onTap;

  const StatCard({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.trend,
    this.prefix = '',
    this.onTap,
  });

  @override
  State<StatCard> createState() => _StatCardState();
}

class _StatCardState extends State<StatCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 450),
    );
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    final positive = (widget.trend ?? 0) >= 0;
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final progress = MediaQuery.disableAnimationsOf(context)
            ? 1.0
            : _controller.value;
        final displayed = (widget.value * progress);
        final valueText = widget.value is int
            ? displayed.round().toString()
            : displayed.toStringAsFixed(1);
        return GlassContainer(
          onTap: widget.onTap,
          blurSigma: 0,
          borderRadius: BorderRadius.circular(AppRadius.medium),
          padding: const EdgeInsets.all(AppSpacing.x4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: palette.primary.withValues(alpha: 0.12),
                child: Icon(widget.icon, color: palette.primary, size: 22),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  '${widget.prefix}$valueText',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.label,
                      overflow: TextOverflow.fade,
                      style: TextStyle(color: palette.textSecondary),
                    ),
                  ),
                  if (widget.trend != null)
                    Icon(
                      positive ? Icons.arrow_upward : Icons.arrow_downward,
                      size: 16,
                      color: positive ? palette.success : palette.danger,
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
