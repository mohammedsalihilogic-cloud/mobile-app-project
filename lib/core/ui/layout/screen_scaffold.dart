import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../../../widgets/app_background.dart';
import '../../../widgets/redesign_shared_widgets.dart';

enum UiBreakpoint { compact, medium, expanded }

UiBreakpoint uiBreakpoint(double width) {
  if (width >= 1024) return UiBreakpoint.expanded;
  if (width >= 600) return UiBreakpoint.medium;
  return UiBreakpoint.compact;
}

class ScreenScaffold extends StatelessWidget {
  final String title;
  final Widget body;
  final List<Widget>? actions;
  final Widget? bottomNavigationBar;
  final bool scrollable;
  final EdgeInsetsGeometry padding;

  const ScreenScaffold({
    super.key,
    required this.title,
    required this.body,
    this.actions,
    this.bottomNavigationBar,
    this.scrollable = true,
    this.padding = const EdgeInsets.all(AppSpacing.x4),
  });

  @override
  Widget build(BuildContext context) {
    final content = scrollable
        ? SingleChildScrollView(
            padding: padding,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: body,
          )
        : Padding(padding: padding, child: body);

    return Scaffold(
      bottomNavigationBar: bottomNavigationBar,
      backgroundColor: Colors.transparent,
      body: AppBackground(
        child: SafeArea(
          top: true,
          child: Column(
            children: [
              HeroHeader(
                title: title,
                subtitle: 'iLOGIC TECH · Office workspace',
                leading: Navigator.of(context).canPop()
                    ? IconButton.filledTonal(
                        tooltip: 'Back',
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: const Icon(Icons.arrow_back_rounded),
                      )
                    : null,
                avatar: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ...?actions,
                    CircleAvatar(
                      radius: 22,
                      backgroundColor: context.appPalette.primary.withValues(
                        alpha: .14,
                      ),
                      child: Icon(
                        Icons.auto_awesome,
                        color: context.appPalette.primary,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: SheetEntrance(
                  child: RoundedSheet(
                    margin: const EdgeInsets.symmetric(horizontal: 8),
                    padding: EdgeInsets.zero,
                    child: content,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class DashboardGrid extends StatelessWidget {
  final List<Widget> children;
  const DashboardGrid({super.key, required this.children});

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final columns = width >= 1024
        ? 4
        : width >= 600
        ? 3
        : 2;
    final compact = uiBreakpoint(width) == UiBreakpoint.compact;
    return GridView.count(
      crossAxisCount: columns,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: AppSpacing.x3,
      mainAxisSpacing: AppSpacing.x3,
      childAspectRatio: compact ? 0.65 : 1.3,
      children: children,
    );
  }
}

class SplitView extends StatelessWidget {
  final Widget master;
  final Widget detail;
  final double masterWidth;

  const SplitView({
    super.key,
    required this.master,
    required this.detail,
    this.masterWidth = 360,
  });

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.sizeOf(context).width < 600) {
      return detail;
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: masterWidth, child: master),
        const SizedBox(width: AppSpacing.x4),
        Expanded(child: detail),
      ],
    );
  }
}
