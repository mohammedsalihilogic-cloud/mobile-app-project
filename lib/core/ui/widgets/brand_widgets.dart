import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

Color _tintedSurface(BuildContext context, Color tint) {
  final surface = context.appPalette.surface;
  return Theme.of(context).brightness == Brightness.dark
      ? Color.lerp(surface, AppColors.surface, 0.06)!
      : Color.lerp(surface, tint, 0.82)!;
}

class BrandLogo extends StatelessWidget {
  final double size;

  const BrandLogo({super.key, this.size = 44});

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'iLOGIC TECH company logo',
    image: true,
    child: Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.08),
      decoration: BoxDecoration(
        color: _tintedSurface(context, AppColors.cream),
        borderRadius: BorderRadius.circular(size * 0.20),
        border: Border.all(
          color: context.appPalette.textPrimary.withValues(alpha: 0.10),
        ),
      ),
      child: Image.asset(
        'assets/images/ilogic_logo.webp',
        fit: BoxFit.contain,
        errorBuilder: (context, error, stackTrace) => Icon(
          Icons.business_rounded,
          color: AppColors.teal,
          size: size * 0.68,
        ),
      ),
    ),
  );
}

class BrandWordmark extends StatelessWidget {
  final double width;
  final double height;
  final bool showTile;

  const BrandWordmark({
    super.key,
    this.width = 112,
    this.height = 44,
    this.showTile = true,
  });

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'iLOGIC TECH company logo',
    image: true,
    child: Container(
      width: width,
      height: height,
      padding: EdgeInsets.symmetric(horizontal: showTile ? 8 : 0, vertical: 5),
      decoration: showTile
          ? BoxDecoration(
              color: _tintedSurface(context, context.appPalette.primary),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: context.appPalette.glassBorder),
              boxShadow: [
                BoxShadow(
                  color: context.appPalette.glassShadow.withValues(alpha: .26),
                  blurRadius: 12,
                  offset: Offset(0, 5),
                ),
              ],
            )
          : null,
      child: Image.asset(
        'assets/images/ilogic_logo.webp',
        fit: BoxFit.contain,
        alignment: Alignment.center,
        errorBuilder: (context, error, stackTrace) =>
            Icon(Icons.business_rounded, color: context.appPalette.primary),
      ),
    ),
  );
}

class BrandLogoTitle extends StatelessWidget {
  final String title;
  const BrandLogoTitle({super.key, required this.title});

  @override
  Widget build(BuildContext context) => Row(
    children: [
      const BrandWordmark(width: 112, height: 44),
      const SizedBox(width: 10),
      Expanded(
        child: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
        ),
      ),
    ],
  );
}

/// Reusable leaf-shaped card with a light press response.
class LeafCard extends StatefulWidget {
  final Widget child;
  final Color tint;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final BorderRadius borderRadius;
  final bool animateEntrance;

  const LeafCard({
    super.key,
    required this.child,
    this.tint = AppColors.cream,
    this.padding = const EdgeInsets.all(AppSpacing.x4),
    this.onTap,
    this.borderRadius = appLeafShape,
    this.animateEntrance = false,
  });

  @override
  State<LeafCard> createState() => _LeafCardState();
}

class _LeafCardState extends State<LeafCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final card = AnimatedScale(
      scale: _pressed && !reduceMotion ? 0.97 : 1,
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      child: Material(
        color: _tintedSurface(context, widget.tint),
        shape: RoundedRectangleBorder(
          borderRadius: widget.borderRadius,
          side: BorderSide(color: palette.glassBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.onTap,
          borderRadius: widget.borderRadius,
          onHighlightChanged: (pressed) {
            if (_pressed != pressed) setState(() => _pressed = pressed);
          },
          child: Padding(padding: widget.padding, child: widget.child),
        ),
      ),
    );
    if (!widget.animateEntrance || reduceMotion) return card;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, 14 * (1 - value)),
          child: child,
        ),
      ),
      child: card,
    );
  }
}

class TintIcon extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;
  final String? semanticLabel;

  const TintIcon({
    super.key,
    required this.icon,
    this.color = AppColors.teal,
    this.size = 22,
    this.semanticLabel,
  });

  @override
  Widget build(BuildContext context) => Semantics(
    label: semanticLabel,
    image: true,
    child: Container(
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: _tintedSurface(context, color.withValues(alpha: 0.23)),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Icon(icon, size: size, color: color),
    ),
  );
}

class AnimatedCounter extends StatelessWidget {
  final num value;
  final String prefix;
  final String suffix;
  final TextStyle? style;
  final bool indianGrouping;

  const AnimatedCounter({
    super.key,
    required this.value,
    this.prefix = '',
    this.suffix = '',
    this.style,
    this.indianGrouping = false,
  });

  @override
  Widget build(BuildContext context) {
    String format(double n) {
      if (!indianGrouping) {
        return value is int ? n.round().toString() : n.toStringAsFixed(1);
      }
      final rounded = n.round();
      final isNegative = rounded < 0;
      final digits = rounded.abs().toString();
      if (digits.length <= 3) return '${isNegative ? '-' : ''}$digits';
      final lastThree = digits.substring(digits.length - 3);
      var leading = digits.substring(0, digits.length - 3);
      final groups = <String>[];
      while (leading.length > 2) {
        groups.insert(0, leading.substring(leading.length - 2));
        leading = leading.substring(0, leading.length - 2);
      }
      groups.insert(0, leading);
      return '${isNegative ? '-' : ''}${groups.join(',')},$lastThree';
    }

    if (MediaQuery.disableAnimationsOf(context)) {
      return Text('$prefix${format(value.toDouble())}$suffix', style: style);
    }
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value.toDouble()),
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
      builder: (context, current, _) =>
          Text('$prefix${format(current)}$suffix', style: style),
    );
  }
}

class KpiTile extends StatelessWidget {
  final String label;
  final num value;
  final IconData icon;
  final Color tint;
  final String prefix;
  final VoidCallback? onTap;

  const KpiTile({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.tint = AppColors.mint,
    this.prefix = '',
    this.onTap,
  });

  @override
  Widget build(BuildContext context) => LeafCard(
    tint: tint,
    onTap: onTap,
    animateEntrance: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TintIcon(icon: icon),
        const SizedBox(height: AppSpacing.x3),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: AnimatedCounter(
            value: value,
            prefix: prefix,
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
              color: context.appPalette.textPrimary,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.x1),
        Text(label, maxLines: 2, overflow: TextOverflow.ellipsis),
      ],
    ),
  );
}

class ChartCard extends StatelessWidget {
  final String title;
  final Widget chart;
  final String? subtitle;
  final Color tint;

  const ChartCard({
    super.key,
    required this.title,
    required this.chart,
    this.subtitle,
    this.tint = AppColors.lavender,
  });

  @override
  Widget build(BuildContext context) => LeafCard(
    tint: tint,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleMedium),
        if (subtitle != null) ...[
          const SizedBox(height: AppSpacing.x1),
          Text(subtitle!, style: Theme.of(context).textTheme.bodySmall),
        ],
        const SizedBox(height: AppSpacing.x4),
        chart,
      ],
    ),
  );
}

class DonutChart extends StatelessWidget {
  final double primaryValue;
  final double secondaryValue;
  final Color primaryColor;
  final String centerLabel;

  const DonutChart({
    super.key,
    required this.primaryValue,
    required this.secondaryValue,
    this.primaryColor = AppColors.teal,
    this.centerLabel = '',
  });

  @override
  Widget build(BuildContext context) {
    final total = primaryValue + secondaryValue;
    final fraction = total <= 0 ? 0.0 : primaryValue / total;
    return SizedBox(
      width: 132,
      height: 132,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: fraction),
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
        builder: (context, value, _) => Stack(
          alignment: Alignment.center,
          children: [
            CustomPaint(
              size: const Size.square(132),
              painter: _DonutPainter(
                fraction: value,
                primaryColor: primaryColor,
                trackColor: context.appPalette.textSecondary.withValues(
                  alpha: 0.15,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(28),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  centerLabel,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DonutPainter extends CustomPainter {
  final double fraction;
  final Color primaryColor;
  final Color trackColor;

  const _DonutPainter({
    required this.fraction,
    required this.primaryColor,
    required this.trackColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 15.0;
    final arc = (Offset.zero & size).deflate(stroke / 2);
    final track = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    canvas.drawArc(arc, 0, 2 * 3.141592653589793, false, track);
    final progress = Paint()
      ..color = primaryColor
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = stroke;
    canvas.drawArc(
      arc,
      -3.141592653589793 / 2,
      2 * 3.141592653589793 * fraction,
      false,
      progress,
    );
  }

  @override
  bool shouldRepaint(covariant _DonutPainter oldDelegate) =>
      oldDelegate.fraction != fraction ||
      oldDelegate.primaryColor != primaryColor ||
      oldDelegate.trackColor != trackColor;
}

class MonthlyBars extends StatelessWidget {
  final List<double> values;
  final Color color;

  const MonthlyBars({
    super.key,
    required this.values,
    this.color = AppColors.blue,
  });

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 120,
    width: double.infinity,
    child: TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
      builder: (context, progress, _) => CustomPaint(
        painter: _BarsPainter(
          values: values,
          color: color,
          progress: progress,
          baselineColor: context.appPalette.textSecondary.withValues(
            alpha: 0.2,
          ),
        ),
      ),
    ),
  );
}

class MiniSparkline extends StatelessWidget {
  final List<double> values;
  final Color color;

  const MiniSparkline({
    super.key,
    required this.values,
    this.color = AppColors.orange,
  });

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 52,
    width: double.infinity,
    child: TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 300),
      builder: (context, progress, _) => CustomPaint(
        painter: _SparklinePainter(
          values: values,
          color: color,
          progress: progress,
        ),
      ),
    ),
  );
}

class _SparklinePainter extends CustomPainter {
  final List<double> values;
  final Color color;
  final double progress;

  const _SparklinePainter({
    required this.values,
    required this.color,
    required this.progress,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    final maxValue = values.fold<double>(
      0,
      (max, value) => value > max ? value : max,
    );
    final minValue = values.reduce((a, b) => a < b ? a : b);
    final range = (maxValue - minValue).abs() < 0.001
        ? 1.0
        : maxValue - minValue;
    final path = Path();
    for (var i = 0; i < values.length; i++) {
      final x = size.width * i / (values.length - 1);
      final y =
          size.height -
          6 -
          ((values[i] - minValue) / range) * (size.height - 12);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    final metrics = path.computeMetrics().toList();
    if (metrics.isEmpty) return;
    final animated = metrics.first.extractPath(
      0,
      metrics.first.length * progress,
    );
    canvas.drawPath(
      animated,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _SparklinePainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.values != values;
}

class _BarsPainter extends CustomPainter {
  final List<double> values;
  final Color color;
  final Color baselineColor;
  final double progress;

  const _BarsPainter({
    required this.values,
    required this.color,
    required this.baselineColor,
    required this.progress,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final baseline = size.height - 4;
    canvas.drawLine(
      Offset(0, baseline),
      Offset(size.width, baseline),
      Paint()
        ..color = baselineColor
        ..strokeWidth = 1,
    );
    if (values.isEmpty) return;
    final maxValue = values.fold<double>(
      0,
      (max, value) => value > max ? value : max,
    );
    final gap = 10.0;
    final barWidth = (size.width - gap * (values.length - 1)) / values.length;
    final paint = Paint()..color = color;
    for (var i = 0; i < values.length; i++) {
      final normalized = maxValue <= 0 ? 0.0 : values[i] / maxValue;
      final height = (baseline - 8) * normalized * progress;
      final left = i * (barWidth + gap);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(left, baseline - height, barWidth, height),
          const Radius.circular(8),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _BarsPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.values != values;
}

class ValidationShake extends StatefulWidget {
  final int trigger;
  final Widget child;
  const ValidationShake({
    super.key,
    required this.trigger,
    required this.child,
  });

  @override
  State<ValidationShake> createState() => _ValidationShakeState();
}

class _ValidationShakeState extends State<ValidationShake>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
  );
  late final Animation<double> _offset = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 0, end: -8), weight: 18),
    TweenSequenceItem(tween: Tween(begin: -8, end: 8), weight: 22),
    TweenSequenceItem(tween: Tween(begin: 8, end: -5), weight: 20),
    TweenSequenceItem(tween: Tween(begin: -5, end: 5), weight: 20),
    TweenSequenceItem(tween: Tween(begin: 5, end: 0), weight: 20),
  ]).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOut));

  @override
  void didUpdateWidget(covariant ValidationShake oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.trigger != oldWidget.trigger &&
        !MediaQuery.disableAnimationsOf(context)) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _offset,
    child: widget.child,
    builder: (context, child) =>
        Transform.translate(offset: Offset(_offset.value, 0), child: child),
  );
}

class ErrorRetryCard extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const ErrorRetryCard({
    super.key,
    required this.message,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) => LeafCard(
    tint: AppColors.surface,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TintIcon(
          icon: Icons.cloud_off_outlined,
          color: context.appPalette.danger,
        ),
        const SizedBox(height: 12),
        Text(message, textAlign: TextAlign.center),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: onRetry,
          icon: const Icon(Icons.refresh),
          label: const Text('Retry'),
        ),
      ],
    ),
  );
}

class StatusChip extends StatelessWidget {
  final String label;
  final Color color;
  final IconData? icon;

  const StatusChip({
    super.key,
    required this.label,
    this.color = AppColors.teal,
    this.icon,
  });

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Status: $label',
    child: Container(
      constraints: const BoxConstraints(minHeight: 32),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: _tintedSurface(context, color.withValues(alpha: 0.22)),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.42)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 15, color: color),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: context.appPalette.textPrimary),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Reveals edit/delete affordances while keeping the existing callbacks in charge.
class SwipeActionCard extends StatelessWidget {
  final Key itemKey;
  final Widget child;
  final VoidCallback onEdit;
  final Future<void> Function() onDelete;

  const SwipeActionCard({
    super.key,
    required this.itemKey,
    required this.child,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) => Dismissible(
    key: itemKey,
    direction: DismissDirection.horizontal,
    background: _background(
      color: AppColors.teal,
      icon: Icons.edit_outlined,
      alignment: Alignment.centerLeft,
    ),
    secondaryBackground: _background(
      color: context.appPalette.danger,
      icon: Icons.delete_outline,
      alignment: Alignment.centerRight,
    ),
    confirmDismiss: (direction) async {
      if (direction == DismissDirection.startToEnd) {
        onEdit();
      } else {
        await onDelete();
      }
      return false;
    },
    child: child,
  );

  Widget _background({
    required Color color,
    required IconData icon,
    required Alignment alignment,
  }) => Container(
    alignment: alignment,
    padding: const EdgeInsets.symmetric(horizontal: 22),
    decoration: BoxDecoration(color: color, borderRadius: appLeafShape),
    child: Icon(icon, color: AppColors.surface, size: 25),
  );
}

class PulsingDot extends StatefulWidget {
  final Color color;
  final double size;

  const PulsingDot({super.key, this.color = AppColors.danger, this.size = 10});

  @override
  State<PulsingDot> createState() => _PulsingDotState();
}

class _PulsingDotState extends State<PulsingDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 620),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
      _controller.value = 0;
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return Container(
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(color: widget.color, shape: BoxShape.circle),
      );
    }
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => Transform.scale(
        scale: 0.78 + _controller.value * 0.32,
        child: Container(
          width: widget.size,
          height: widget.size,
          decoration: BoxDecoration(
            color: widget.color,
            shape: BoxShape.circle,
          ),
        ),
      ),
    );
  }
}

class SearchFilterBar extends StatelessWidget {
  final TextEditingController controller;
  final ValueChanged<String>? onChanged;
  final VoidCallback onFilter;
  final int activeFilterCount;
  final String hintText;

  const SearchFilterBar({
    super.key,
    required this.controller,
    required this.onFilter,
    this.onChanged,
    this.activeFilterCount = 0,
    this.hintText = 'Search',
  });

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: TextField(
          controller: controller,
          onChanged: onChanged,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: hintText,
            prefixIcon: const Icon(Icons.search),
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(vertical: 14),
          ),
        ),
      ),
      const SizedBox(width: AppSpacing.x2),
      Badge(
        isLabelVisible: activeFilterCount > 0,
        label: Text('$activeFilterCount'),
        child: IconButton.filled(
          tooltip: 'Filter results',
          onPressed: onFilter,
          style: IconButton.styleFrom(
            backgroundColor: AppColors.orange,
            foregroundColor: AppColors.navy,
            minimumSize: const Size(48, 48),
          ),
          icon: const Icon(Icons.tune),
        ),
      ),
    ],
  );
}

class FilterSheet extends StatefulWidget {
  final List<String> categories;
  final Set<String> selectedCategories;
  final bool sortAscending;
  final void Function(Set<String> categories, bool sortAscending) onApply;

  const FilterSheet({
    super.key,
    required this.categories,
    required this.selectedCategories,
    required this.sortAscending,
    required this.onApply,
  });

  static Future<void> show(
    BuildContext context, {
    required List<String> categories,
    Set<String> selectedCategories = const <String>{},
    bool sortAscending = true,
    required void Function(Set<String>, bool) onApply,
  }) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: context.appPalette.surface,
    builder: (_) => FilterSheet(
      categories: categories,
      selectedCategories: selectedCategories,
      sortAscending: sortAscending,
      onApply: onApply,
    ),
  );

  @override
  State<FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<FilterSheet> {
  late final Set<String> _selected = {...widget.selectedCategories};
  late bool _ascending = widget.sortAscending;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.x4,
        AppSpacing.x2,
        AppSpacing.x4,
        AppSpacing.x4 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Filter by', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: AppSpacing.x3),
          Wrap(
            spacing: AppSpacing.x2,
            runSpacing: AppSpacing.x2,
            children: [
              for (final category in widget.categories)
                FilterChip(
                  label: Text(category),
                  selected: _selected.contains(category),
                  onSelected: (selected) => setState(() {
                    if (selected) {
                      _selected.add(category);
                    } else {
                      _selected.remove(category);
                    }
                  }),
                ),
            ],
          ),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: const Text('Sort A to Z'),
            value: _ascending,
            onChanged: (value) => setState(() => _ascending = value),
          ),
          const SizedBox(height: AppSpacing.x2),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.orange,
                foregroundColor: AppColors.navy,
                minimumSize: const Size.fromHeight(48),
              ),
              onPressed: () {
                widget.onApply(_selected, _ascending);
                Navigator.of(context).pop();
              },
              child: const Text('Apply filters'),
            ),
          ),
        ],
      ),
    ),
  );
}

class ShimmerPlaceholder extends StatefulWidget {
  final double height;
  final double? width;
  final BorderRadius borderRadius;

  const ShimmerPlaceholder({
    super.key,
    this.height = 72,
    this.width,
    this.borderRadius = appLeafShape,
  });

  @override
  State<ShimmerPlaceholder> createState() => _ShimmerPlaceholderState();
}

class _ShimmerPlaceholderState extends State<ShimmerPlaceholder>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
      _controller.value = 0;
    } else if (!_controller.isAnimating) {
      _controller.repeat();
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
    final block = Container(
      height: widget.height,
      width: widget.width,
      decoration: BoxDecoration(
        color: Color.lerp(palette.surface, palette.textSecondary, 0.12),
        borderRadius: widget.borderRadius,
      ),
    );
    if (MediaQuery.disableAnimationsOf(context)) return block;
    return AnimatedBuilder(
      animation: _controller,
      child: block,
      builder: (context, child) => ShaderMask(
        blendMode: BlendMode.srcATop,
        shaderCallback: (bounds) => LinearGradient(
          begin: Alignment(-1.5 + 3 * _controller.value, 0),
          end: Alignment(-0.5 + 3 * _controller.value, 0),
          colors: [
            palette.surface.withValues(alpha: 0),
            palette.surface.withValues(alpha: 0.78),
            palette.surface.withValues(alpha: 0),
          ],
        ).createShader(bounds),
        child: child!,
      ),
    );
  }
}

class BrandEmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  const BrandEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 440),
      child: LeafCard(
        tint: AppColors.sky,
        padding: const EdgeInsets.all(AppSpacing.x6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 104,
              height: 88,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  const Positioned(
                    top: 0,
                    right: 8,
                    child: Icon(Icons.auto_awesome, color: AppColors.orange),
                  ),
                  const Positioned(
                    left: 4,
                    bottom: 2,
                    child: Icon(Icons.circle, size: 18, color: AppColors.mint),
                  ),
                  Icon(icon, size: 52, color: AppColors.teal),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.x3),
            Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: AppSpacing.x2),
            Text(message, textAlign: TextAlign.center),
            if (actionLabel != null) ...[
              const SizedBox(height: AppSpacing.x4),
              FilledButton(onPressed: onAction, child: Text(actionLabel!)),
            ],
          ],
        ),
      ),
    ),
  );
}
