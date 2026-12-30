import 'package:flutter/material.dart';

import 'app_background.dart';
import '../theme/app_theme.dart';
import '../core/ui/widgets/brand_widgets.dart';

class RichPageHeader extends StatelessWidget {
  final String title;
  final String subtitle;
  final Widget? leading;
  final Widget? trailing;

  const RichPageHeader({
    super.key,
    required this.title,
    required this.subtitle,
    this.leading,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) => SafeArea(
    bottom: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
      child: Row(
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 10)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    color: context.appPalette.textPrimary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: context.appPalette.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    ),
  );
}

class RichCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final BorderRadius borderRadius;

  const RichCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.onLongPress,
    this.borderRadius = const BorderRadius.all(Radius.circular(22)),
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    return Material(
      color: palette.glassFill,
      borderRadius: borderRadius,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: borderRadius,
        child: Container(
          width: double.infinity,
          padding: padding,
          decoration: BoxDecoration(
            color: palette.glassFill,
            borderRadius: borderRadius,
            border: Border.all(color: palette.glassBorder),
            boxShadow: [
              BoxShadow(
                color: palette.glassShadow.withValues(alpha: .28),
                blurRadius: 16,
                offset: const Offset(0, 7),
              ),
            ],
          ),
          child: child,
        ),
      ),
    );
  }
}

typedef AppCard = RichCard;
typedef PageHeader = RichPageHeader;
typedef AppTextField = RichPillField;
typedef GradientButton = RichGradientButton;

class StatusBadge extends StatelessWidget {
  final String label;
  final Color color;
  final IconData? icon;

  const StatusBadge({
    super.key,
    required this.label,
    required this.color,
    this.icon,
  });

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .10),
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: color.withValues(alpha: .16)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 4),
        ],
        Text(
          label,
          style: TextStyle(
            color: color,
            fontSize: 10,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    ),
  );
}

class FilterChips extends StatelessWidget {
  final List<String> values;
  final String selected;
  final ValueChanged<String> onSelected;

  const FilterChips({
    super.key,
    required this.values,
    required this.selected,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      children: [
        for (final value in values)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Text(value),
              selected: selected == value,
              showCheckmark: false,
              selectedColor: context.appPalette.primary.withValues(alpha: .14),
              side: BorderSide(
                color: selected == value
                    ? context.appPalette.primary
                    : context.appPalette.glassBorder,
              ),
              onSelected: (_) => onSelected(value),
            ),
          ),
      ],
    ),
  );
}

class RichPillField extends StatelessWidget {
  final TextEditingController? controller;
  final String hintText;
  final IconData icon;
  final ValueChanged<String>? onChanged;
  final bool obscureText;
  final Widget? suffix;
  final TextInputType? keyboardType;

  const RichPillField({
    super.key,
    this.controller,
    required this.hintText,
    required this.icon,
    this.onChanged,
    this.obscureText = false,
    this.suffix,
    this.keyboardType,
  });

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    onChanged: onChanged,
    obscureText: obscureText,
    keyboardType: keyboardType,
    decoration: InputDecoration(
      hintText: hintText,
      prefixIcon: Icon(icon, size: 20, color: context.appPalette.textSecondary),
      suffixIcon: suffix,
      filled: true,
      fillColor: context.appPalette.glassFill,
      constraints: const BoxConstraints(minHeight: 52),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(999),
        borderSide: BorderSide(color: context.appPalette.glassBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(999),
        borderSide: BorderSide(color: context.appPalette.glassBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(999),
        borderSide: BorderSide(color: context.appPalette.primary, width: 1.5),
      ),
    ),
  );
}

class RichGradientButton extends StatefulWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool busy;

  const RichGradientButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.busy = false,
  });

  @override
  State<RichGradientButton> createState() => _RichGradientButtonState();
}

class _RichGradientButtonState extends State<RichGradientButton> {
  bool pressed = false;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return GestureDetector(
      onTapDown: (_) => setState(() => pressed = true),
      onTapUp: (_) => setState(() => pressed = false),
      onTapCancel: () => setState(() => pressed = false),
      child: AnimatedScale(
        scale: pressed && !reduceMotion ? .98 : 1,
        duration: const Duration(milliseconds: 100),
        child: SizedBox(
          height: 52,
          width: double.infinity,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  context.appPalette.gradientStart,
                  context.appPalette.gradientEnd,
                ],
              ),
              borderRadius: BorderRadius.circular(999),
              boxShadow: [
                BoxShadow(
                  color: context.appPalette.primary.withValues(alpha: .28),
                  blurRadius: 14,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: widget.onPressed,
                borderRadius: BorderRadius.circular(999),
                child: Center(
                  child: widget.busy
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (widget.icon != null) ...[
                              Icon(widget.icon, size: 18, color: Colors.white),
                              const SizedBox(width: 8),
                            ],
                            Text(
                              widget.label,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class StepIndicator extends StatelessWidget {
  final int currentStep;
  final int count;

  const StepIndicator({
    super.key,
    required this.currentStep,
    required this.count,
  });

  @override
  Widget build(BuildContext context) => Row(
    children: List.generate(count, (index) {
      final active = index <= currentStep;
      return Expanded(
        child: Container(
          height: 5,
          margin: EdgeInsets.only(right: index == count - 1 ? 0 : 6),
          decoration: BoxDecoration(
            color: active
                ? context.appPalette.primary
                : context.appPalette.glassBorder,
            borderRadius: BorderRadius.circular(999),
          ),
        ),
      );
    }),
  );
}

/// Shared light header used by redesigned screens.
class HeroHeader extends StatelessWidget {
  final String title;
  final String subtitle;
  final Widget avatar;
  final Widget? leading;
  final EdgeInsetsGeometry padding;

  const HeroHeader({
    super.key,
    required this.title,
    required this.subtitle,
    required this.avatar,
    this.leading,
    this.padding = const EdgeInsets.fromLTRB(24, 20, 20, 44),
  });

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: padding,
    decoration: const BoxDecoration(color: Colors.transparent),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (leading != null) ...[leading!, const SizedBox(width: 12)],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  color: context.appPalette.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: AppSpacing.x1),
              Text(
                subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: context.appPalette.textSecondary,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: AppSpacing.x2),
        const BrandWordmark(width: 88, height: 38),
        const SizedBox(width: AppSpacing.x2),
        avatar,
      ],
    ),
  );
}

/// White content surface that visually overlaps its header by 24 pixels.
class RoundedSheet extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;

  const RoundedSheet({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(20, 24, 20, 24),
    this.margin = EdgeInsets.zero,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: margin,
    child: Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Transform.translate(
        offset: const Offset(0, -24),
        child: Container(
          width: double.infinity,
          padding: padding,
          decoration: BoxDecoration(
            color: context.appPalette.glassFill,
            borderRadius: BorderRadius.circular(22),
            border: Border.fromBorderSide(
              BorderSide(color: context.appPalette.glassBorder),
            ),
            boxShadow: [
              BoxShadow(
                color: context.appPalette.glassShadow.withValues(alpha: .28),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: child,
        ),
      ),
    ),
  );
}

/// Search input with a separate round filter control.
class SearchPill extends StatelessWidget {
  final TextEditingController? controller;
  final ValueChanged<String>? onChanged;
  final VoidCallback onFilter;
  final String hintText;
  final int activeFilterCount;

  const SearchPill({
    super.key,
    this.controller,
    this.onChanged,
    required this.onFilter,
    this.hintText = 'Search',
    this.activeFilterCount = 0,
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
            prefixIcon: const Icon(Icons.search_rounded),
            filled: true,
            fillColor: context.appPalette.glassFill,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(vertical: 14),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(999),
              borderSide: BorderSide(color: context.appPalette.glassBorder),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(999),
              borderSide: BorderSide(color: context.appPalette.glassBorder),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(999),
              borderSide: BorderSide(
                color: context.appPalette.primary,
                width: 1.5,
              ),
            ),
          ),
        ),
      ),
      const SizedBox(width: AppSpacing.x2),
      Badge(
        isLabelVisible: activeFilterCount > 0,
        label: Text('$activeFilterCount'),
        child: IconButton.filledTonal(
          tooltip: 'Filter results',
          onPressed: onFilter,
          style: IconButton.styleFrom(
            backgroundColor: context.appPalette.primary.withValues(alpha: .14),
            foregroundColor: context.appPalette.primary,
            minimumSize: const Size(48, 48),
          ),
          icon: const Icon(Icons.tune_rounded),
        ),
      ),
    ],
  );
}

/// Compact rounded tile for a person or company record.
class ThumbTile extends StatelessWidget {
  final String name;
  final String subtitle;
  final String badge;
  final Widget? photo;
  final String? initials;
  final IconData? badgeIcon;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final String highlightQuery;

  const ThumbTile({
    super.key,
    required this.name,
    required this.subtitle,
    required this.badge,
    this.photo,
    this.initials,
    this.badgeIcon,
    this.onTap,
    this.onLongPress,
    this.highlightQuery = '',
  });

  @override
  Widget build(BuildContext context) => Material(
    color: context.appPalette.glassFill,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(20),
      side: BorderSide(color: context.appPalette.glassBorder),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.x3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SizedBox(
              height: 84,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  photo ??
                      CircleAvatar(
                        radius: 34,
                        backgroundColor: context.appPalette.primary.withValues(
                          alpha: .14,
                        ),
                        child: Text(
                          initials ?? '?',
                          style: Theme.of(context).textTheme.headlineSmall
                              ?.copyWith(
                                color: context.appPalette.primary,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ),
                  Positioned(
                    top: 0,
                    right: 0,
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: context.appPalette.surface,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: context.appPalette.glassBorder,
                        ),
                      ),
                      child: Icon(
                        Icons.arrow_outward_rounded,
                        size: 15,
                        color: context.appPalette.primary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.x2),
            Container(
              constraints: const BoxConstraints(minHeight: 28),
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: context.appPalette.primary.withValues(alpha: .12),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (badgeIcon != null) ...[
                    Icon(
                      badgeIcon,
                      size: 14,
                      color: context.appPalette.primary,
                    ),
                    const SizedBox(width: 4),
                  ],
                  Flexible(
                    child: HighlightedText(
                      badge,
                      query: highlightQuery,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: context.appPalette.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.x2),
            SizedBox(
              width: double.infinity,
              child: HighlightedText(
                name,
                query: highlightQuery,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: context.appPalette.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.x1),
            SizedBox(
              width: double.infinity,
              child: HighlightedText(
                subtitle,
                query: highlightQuery,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: context.appPalette.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class HighlightedText extends StatelessWidget {
  final String text;
  final String query;
  final int maxLines;
  final TextOverflow overflow;
  final TextAlign textAlign;
  final TextStyle? style;

  const HighlightedText(
    this.text, {
    super.key,
    this.query = '',
    this.maxLines = 1,
    this.overflow = TextOverflow.clip,
    this.textAlign = TextAlign.start,
    this.style,
  });

  @override
  Widget build(BuildContext context) {
    final needle = query.trim();
    final base = style ?? DefaultTextStyle.of(context).style;
    if (needle.isEmpty) {
      return Text(
        text,
        maxLines: maxLines,
        overflow: overflow,
        textAlign: textAlign,
        style: base,
      );
    }
    final spans = <TextSpan>[];
    final lower = text.toLowerCase();
    final term = needle.toLowerCase();
    var cursor = 0;
    while (true) {
      final match = lower.indexOf(term, cursor);
      if (match < 0) break;
      if (match > cursor) {
        spans.add(TextSpan(text: text.substring(cursor, match)));
      }
      spans.add(
        TextSpan(
          text: text.substring(match, match + term.length),
          style: base.copyWith(
            backgroundColor: context.appPalette.warning.withValues(alpha: 0.20),
            color: context.appPalette.textPrimary,
            fontWeight: FontWeight.w800,
          ),
        ),
      );
      cursor = match + term.length;
    }
    if (cursor < text.length) spans.add(TextSpan(text: text.substring(cursor)));
    return RichText(
      maxLines: maxLines,
      overflow: overflow,
      textAlign: textAlign,
      text: TextSpan(style: base, children: spans),
    );
  }
}

/// Two action buttons that respect the system reduced motion setting.
class ActionBar extends StatelessWidget {
  final String secondaryLabel;
  final VoidCallback? onSecondary;
  final IconData? secondaryIcon;
  final String primaryLabel;
  final VoidCallback? onPrimary;
  final IconData? primaryIcon;

  const ActionBar({
    super.key,
    required this.secondaryLabel,
    required this.onSecondary,
    required this.primaryLabel,
    required this.onPrimary,
    this.secondaryIcon,
    this.primaryIcon,
  });

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Container(
      decoration: BoxDecoration(
        color: context.appPalette.surface,
        border: Border(top: BorderSide(color: context.appPalette.glassBorder)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      child: Row(
        children: [
          Expanded(
            child: TapScale(
              child: OutlinedButton.icon(
                onPressed: onSecondary,
                icon: Icon(secondaryIcon ?? Icons.call_outlined),
                label: Text(
                  secondaryLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  foregroundColor: context.appPalette.primary,
                  backgroundColor: context.appPalette.primary.withValues(
                    alpha: .14,
                  ),
                  side: BorderSide.none,
                  shape: const StadiumBorder(),
                ),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.x2),
          Expanded(
            child: TapScale(
              child: FilledButton.icon(
                onPressed: onPrimary,
                icon: Icon(primaryIcon ?? Icons.edit_outlined),
                label: Text(
                  primaryLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  backgroundColor: context.appPalette.primary,
                  foregroundColor: Colors.white,
                  shape: const StadiumBorder(),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Pull-to-refresh grid shell shared by the employee, client, and intern lists.
class ResponsiveRecordGrid extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData headerIcon;
  final Widget search;
  final Future<void> Function() onRefresh;
  final bool hasRecords;
  final int itemCount;
  final Widget noRecords;
  final Widget noResults;
  final IndexedWidgetBuilder itemBuilder;
  final Widget? filters;
  final Widget? summary;
  final String? errorMessage;
  final VoidCallback? onRetry;

  const ResponsiveRecordGrid({
    super.key,
    required this.title,
    required this.subtitle,
    required this.headerIcon,
    required this.search,
    required this.onRefresh,
    required this.hasRecords,
    required this.itemCount,
    required this.noRecords,
    required this.noResults,
    required this.itemBuilder,
    this.filters,
    this.summary,
    this.errorMessage,
    this.onRetry,
  });

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      // Two columns keep record cards readable on phone widths; add a third
      // only when the available content width can support it comfortably.
      final columns = constraints.maxWidth < 600 ? 2 : 3;
      final empty = !hasRecords ? noRecords : noResults;
      return Column(
        children: [
          HeroHeader(
            title: title,
            subtitle: subtitle,
            avatar: CircleAvatar(
              radius: 24,
              backgroundColor: context.appPalette.primary.withValues(
                alpha: .14,
              ),
              child: Icon(headerIcon, color: context.appPalette.primary),
            ),
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 36),
          ),
          Expanded(
            child: RoundedSheet(
              margin: const EdgeInsets.symmetric(horizontal: 12),
              padding: EdgeInsets.zero,
              child: RefreshIndicator(
                onRefresh: onRefresh,
                child: CustomScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                      sliver: SliverToBoxAdapter(child: search),
                    ),
                    if (filters != null)
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                        sliver: SliverToBoxAdapter(child: filters),
                      ),
                    if (summary != null)
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                        sliver: SliverToBoxAdapter(child: summary),
                      ),
                    if (errorMessage != null)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: ErrorRetryCard(
                              message: errorMessage!,
                              onRetry: onRetry ?? () => onRefresh(),
                            ),
                          ),
                        ),
                      )
                    else if (itemCount == 0)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: Center(child: empty),
                      )
                    else
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
                        sliver: SliverGrid(
                          delegate: SliverChildBuilderDelegate(
                            itemBuilder,
                            childCount: itemCount,
                          ),
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: columns,
                                crossAxisSpacing: 10,
                                mainAxisSpacing: 10,
                                childAspectRatio: columns == 2 ? 0.72 : 0.78,
                              ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}

/// Shared shell for record details with a top profile header and sticky actions.
class _ProfileActionCircle extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  const _ProfileActionCircle({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: context.appPalette.surface,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: Color(0x1A0049E6),
                blurRadius: 12,
                offset: Offset(0, 5),
              ),
            ],
          ),
          child: Icon(icon, color: context.appPalette.primary, size: 20),
        ),
        const SizedBox(height: 3),
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: context.appPalette.textSecondary,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );
}

class ProfileDetailScaffold extends StatelessWidget {
  final String title;
  final String subtitle;
  final Widget avatar;
  final Widget content;
  final String secondaryLabel;
  final VoidCallback? onSecondary;
  final IconData? secondaryIcon;
  final String primaryLabel;
  final VoidCallback? onPrimary;
  final IconData? primaryIcon;

  const ProfileDetailScaffold({
    super.key,
    required this.title,
    required this.subtitle,
    required this.avatar,
    required this.content,
    required this.secondaryLabel,
    required this.onSecondary,
    required this.primaryLabel,
    required this.onPrimary,
    this.secondaryIcon,
    this.primaryIcon,
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.transparent,
    body: AppBackground(
      child: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            expandedHeight: 250,
            backgroundColor: Colors.transparent,
            foregroundColor: context.appPalette.textPrimary,
            surfaceTintColor: Colors.transparent,
            title: BrandLogoTitle(title: title),
            leading: IconButton.filledTonal(
              tooltip: 'Back',
              onPressed: () => Navigator.of(context).maybePop(),
              icon: const Icon(Icons.arrow_back_rounded),
            ),
            flexibleSpace: FlexibleSpaceBar(
              collapseMode: CollapseMode.parallax,
              background: Container(
                decoration: const BoxDecoration(color: Colors.transparent),
                padding: const EdgeInsets.fromLTRB(20, 64, 20, 48),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Text(
                            subtitle,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(
                                  color: context.appPalette.textSecondary,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: context.appPalette.surface,
                            border: Border.all(
                              color: context.appPalette.primary.withValues(
                                alpha: .18,
                              ),
                            ),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x1A0049E6),
                                blurRadius: 16,
                                offset: Offset(0, 6),
                              ),
                            ],
                          ),
                          child: avatar,
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        _ProfileActionCircle(
                          icon: Icons.call_rounded,
                          label: 'Call',
                          onTap: onSecondary,
                        ),
                        const SizedBox(width: 10),
                        _ProfileActionCircle(
                          icon: Icons.edit_rounded,
                          label: 'Edit',
                          onTap: onPrimary,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: SheetEntrance(
              child: RoundedSheet(
                margin: const EdgeInsets.symmetric(horizontal: 12),
                child: content,
              ),
            ),
          ),
        ],
      ),
    ),
    bottomNavigationBar: ActionBar(
      secondaryLabel: secondaryLabel,
      onSecondary: onSecondary,
      secondaryIcon: secondaryIcon,
      primaryLabel: primaryLabel,
      onPrimary: onPrimary,
      primaryIcon: primaryIcon,
    ),
  );
}

/// One-time sheet entrance that honors the system reduced-motion setting.
class SheetEntrance extends StatelessWidget {
  final Widget child;
  const SheetEntrance({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: reduceMotion ? 1 : 0, end: 1),
      duration: reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      child: child,
      builder: (context, progress, child) => Opacity(
        opacity: progress,
        child: Transform.translate(
          offset: Offset(0, 12 * (1 - progress)),
          child: child,
        ),
      ),
    );
  }
}

/// Press feedback for important actions, without motion when reduced motion is on.
class TapScale extends StatefulWidget {
  final Widget child;
  const TapScale({super.key, required this.child});

  @override
  State<TapScale> createState() => _TapScaleState();
}

class _TapScaleState extends State<TapScale> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Listener(
      onPointerDown: (_) => setState(() => _pressed = true),
      onPointerUp: (_) => setState(() => _pressed = false),
      onPointerCancel: (_) => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed && !reduceMotion ? 0.97 : 1,
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}
