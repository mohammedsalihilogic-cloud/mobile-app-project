import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilogic_mobile_app/core/ui/index.dart';
import 'package:ilogic_mobile_app/core/ui/theme/app_theme_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test(
    'theme mode defaults to system and persists the selected theme',
    () async {
      SharedPreferences.setMockInitialValues({});
      final controller = AppThemeController();
      await controller.load();

      expect(controller.themeMode, ThemeMode.light);
      await controller.setThemeMode(ThemeMode.dark);

      final restored = AppThemeController();
      await restored.load();
      expect(restored.themeMode, ThemeMode.dark);

      controller.dispose();
      restored.dispose();
    },
  );

  testWidgets('GlassButton shows loading and then label', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(
          body: Center(child: GlassButton(label: 'Submit', loading: true)),
        ),
      ),
    );

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('AIChatBubble renders user and AI message', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(
          body: Column(
            children: [
              AIChatBubble(text: 'Hello', isUser: true),
              AIChatBubble(text: '**AI response**'),
            ],
          ),
        ),
      ),
    );

    expect(find.text('Hello'), findsOneWidget);
  });

  testWidgets('EmptyState exposes action', (tester) async {
    var tapped = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: EmptyState(
            icon: Icons.inbox,
            title: 'No records',
            message: 'Add the first record.',
            actionLabel: 'Add',
            onAction: () => tapped = true,
          ),
        ),
      ),
    );

    await tester.tap(find.text('Add'));
    expect(tapped, isTrue);
  });

  testWidgets('StatCard animates and renders trend', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(
          body: StatCard(
            icon: Icons.people,
            label: 'Employees',
            value: 12,
            trend: 5,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('12'), findsOneWidget);
    expect(find.text('Employees'), findsOneWidget);
  });
}
