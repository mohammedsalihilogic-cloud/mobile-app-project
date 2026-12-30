import 'package:flutter/material.dart';
import 'package:shimmer/shimmer.dart';

import '../theme/app_theme.dart';
import 'glass_container.dart';

class LoadingSkeleton extends StatelessWidget {
  final double height;
  final double width;
  final BorderRadius borderRadius;

  const LoadingSkeleton({
    super.key,
    this.height = 72,
    this.width = double.infinity,
    this.borderRadius = const BorderRadius.all(
      Radius.circular(AppRadius.medium),
    ),
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final block = GlassContainer(
      blurSigma: 0,
      borderRadius: borderRadius,
      fillColor: palette.glassFill,
      child: SizedBox(height: height, width: width),
    );
    if (reduceMotion) return block;
    return Shimmer.fromColors(
      baseColor: palette.textSecondary.withValues(alpha: 0.12),
      highlightColor: palette.surface.withValues(alpha: 0.72),
      child: block,
    );
  }
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.x6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 78,
                height: 78,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: palette.primary.withValues(alpha: 0.08),
                  border: Border.all(
                    color: palette.primary.withValues(alpha: 0.16),
                  ),
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Container(
                      width: 54,
                      height: 54,
                      decoration: BoxDecoration(
                        color: palette.glassFill,
                        shape: BoxShape.circle,
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x160049E6),
                            blurRadius: 14,
                            offset: Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Icon(icon, size: 28, color: palette.primary),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.x4),
              Text(
                title,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: AppSpacing.x2),
              Text(
                message,
                textAlign: TextAlign.center,
                style: TextStyle(color: palette.textSecondary),
              ),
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
}

class ErrorState extends StatelessWidget {
  final Object error;
  final VoidCallback onRetry;
  const ErrorState({super.key, required this.error, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final palette = context.appPalette;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.x6),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 76,
                height: 76,
                decoration: BoxDecoration(
                  color: palette.danger.withValues(alpha: 0.08),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: palette.danger.withValues(alpha: 0.16),
                  ),
                ),
                child: Icon(Icons.cloud_off, size: 38, color: palette.danger),
              ),
              const SizedBox(height: AppSpacing.x3),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 180),
                child: SingleChildScrollView(
                  child: SelectableText(
                    error.toString().trim().isEmpty
                        ? 'We couldn\'t load this content. Check your connection and try again.'
                        : error.toString(),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: palette.textPrimary),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.x4),
              FilledButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
