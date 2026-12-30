import 'package:flutter/material.dart';

import '../app_icons.dart';
import '../theme/app_theme.dart';
import 'brand_widgets.dart';
import 'glass_container.dart';

class GlassAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final List<Widget>? actions;
  const GlassAppBar({super.key, required this.title, this.actions});

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight + 12);

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.x4,
          AppSpacing.x2,
          AppSpacing.x4,
          4,
        ),
        child: GlassContainer(
          blurSigma: AppBlur.subtle,
          borderRadius: BorderRadius.circular(AppRadius.extraLarge),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.x3),
          child: SizedBox(
            height: kToolbarHeight,
            child: Row(
              children: [
                if (Navigator.of(context).canPop())
                  IconButton(
                    tooltip: 'Back',
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: Icon(AppIcons.back),
                  ),
                const BrandWordmark(width: 112, height: 44),
                const SizedBox(width: AppSpacing.x2),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      title,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                ),
                ...?actions,
              ],
            ),
          ),
        ),
      ),
    );
  }
}
