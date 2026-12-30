import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../index.dart';

/// Debug-only visual catalog for the reusable glass design system.
class GlassShowcasePage extends StatelessWidget {
  const GlassShowcasePage({super.key});

  @override
  Widget build(BuildContext context) {
    assert(!kReleaseMode, 'GlassShowcasePage is intended for debug builds');

    return ScreenScaffold(
      title: 'Glass UI Showcase',
      actions: [
        IconButton(
          tooltip: 'Showcase icon button',
          onPressed: () {},
          icon: Icon(AppIcons.aiAssistant),
        ),
      ],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(title: 'Theme'),
          const SizedBox(height: AppSpacing.x3),
          Wrap(
            spacing: AppSpacing.x2,
            runSpacing: AppSpacing.x2,
            children: [
              GlassChip(label: 'Light', selected: true),
              GlassChip(label: 'Dark'),
              GlassBadge(text: 'NEW'),
            ],
          ),
          const SizedBox(height: AppSpacing.x6),
          SectionHeader(title: 'Stats'),
          const SizedBox(height: AppSpacing.x3),
          DashboardGrid(
            children: const [
              StatCard(
                icon: Icons.people,
                label: 'Employees',
                value: 128,
                trend: 8,
              ),
              StatCard(
                icon: Icons.currency_rupee,
                label: 'Pending',
                value: 4250,
                trend: -3,
                prefix: '₹',
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.x6),
          SectionHeader(title: 'Buttons and fields'),
          const SizedBox(height: AppSpacing.x3),
          const GlassTextField(
            labelText: 'Search',
            hintText: 'Search employees',
            prefixIcon: Icons.search,
          ),
          const SizedBox(height: AppSpacing.x3),
          Wrap(
            spacing: AppSpacing.x3,
            runSpacing: AppSpacing.x3,
            children: [
              GlassButton(
                label: 'Primary',
                icon: AppIcons.send,
                onPressed: null,
              ),
              const GlassButton(label: 'Loading', loading: true),
              GlassButton(
                icon: AppIcons.voice,
                style: GlassButtonStyle.icon,
                onPressed: () {},
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.x6),
          SectionHeader(title: 'AI chat'),
          const SizedBox(height: AppSpacing.x3),
          const AIChatBubble(text: 'Hello! How can I help?', isUser: false),
          const SizedBox(height: AppSpacing.x2),
          const AIChatBubble(
            text: 'Show today’s employee summary',
            isUser: true,
          ),
          const SizedBox(height: AppSpacing.x2),
          const AIChatBubble(text: '', isTyping: true),
          const SizedBox(height: AppSpacing.x6),
          SectionHeader(title: 'Processing'),
          const SizedBox(height: AppSpacing.x3),
          const Center(child: AIProcessingIndicator()),
          const SizedBox(height: AppSpacing.x6),
          SectionHeader(title: 'States'),
          const SizedBox(height: AppSpacing.x3),
          const SizedBox(
            height: 220,
            child: EmptyState(
              icon: Icons.inbox_outlined,
              title: 'Nothing here yet',
              message: 'Add data or use the retry action.',
              actionLabel: 'Add item',
            ),
          ),
          const SizedBox(height: AppSpacing.x4),
          LoadingSkeleton(height: 82),
        ],
      ),
    );
  }
}
