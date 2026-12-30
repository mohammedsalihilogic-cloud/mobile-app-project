import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'glass_container.dart';

Future<T?> showGlassDialog<T>(
  BuildContext context, {
  required String title,
  required Widget content,
  required List<Widget> actions,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Dialog',
    barrierColor: AppColors.text.withValues(alpha: 0.54),
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (_, _, _) => const SizedBox.shrink(),
    transitionBuilder: (context, animation, _, _) {
      final child = AlertDialog(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        contentPadding: EdgeInsets.zero,
        content: GlassContainer(
          borderRadius: BorderRadius.circular(AppRadius.extraLarge),
          padding: const EdgeInsets.all(AppSpacing.x6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: AppSpacing.x4),
              content,
              const SizedBox(height: AppSpacing.x4),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: AppSpacing.x2,
                runSpacing: AppSpacing.x2,
                children: actions,
              ),
            ],
          ),
        ),
      );
      return ScaleTransition(
        scale: Tween(begin: 0.96, end: 1.0).animate(
          CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
        ),
        child: FadeTransition(opacity: animation, child: child),
      );
    },
  );
}

Future<T?> showGlassBottomSheet<T>(
  BuildContext context, {
  required Widget child,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: GlassContainer(
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(AppRadius.extraLarge),
          ),
          padding: const EdgeInsets.all(AppSpacing.x6),
          child: child,
        ),
      ),
    ),
  );
}

void showGlassSnackbar(
  BuildContext context, {
  required String message,
  Color? backgroundColor,
  IconData? icon,
}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        behavior: SnackBarBehavior.floating,
        content: GlassContainer(
          blurSigma: AppBlur.subtle,
          fillColor: backgroundColor ?? context.appPalette.glassFill,
          borderRadius: BorderRadius.circular(AppRadius.medium),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.x4,
            vertical: AppSpacing.x3,
          ),
          child: Row(
            children: [
              if (icon != null) ...[
                Icon(icon),
                const SizedBox(width: AppSpacing.x2),
              ],
              Expanded(child: Text(message)),
            ],
          ),
        ),
      ),
    );
}
