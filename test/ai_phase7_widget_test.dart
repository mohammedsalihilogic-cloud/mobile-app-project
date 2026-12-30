import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilogic_mobile_app/features/ai_phase7_page.dart';
import 'package:ilogic_mobile_app/services/api_service.dart';

void main() {
  testWidgets('non-admin cannot see automation history card', (
    WidgetTester tester,
  ) async {
    ApiService.isStaff = true;
    ApiService.isSuperuser = false;

    await tester.pumpWidget(const MaterialApp(home: AiPhase7Hub()));
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('Automation History'), findsNothing);
  });

  testWidgets('admin can see automation history card', (
    WidgetTester tester,
  ) async {
    ApiService.isStaff = true;
    ApiService.isSuperuser = true;

    await tester.pumpWidget(const MaterialApp(home: AiPhase7Hub()));
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('Automation History'), findsOneWidget);
  });

  testWidgets('resume analyzer starts with empty state', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: ResumeAnalyzerScreen()));
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('No resume analysis yet'), findsOneWidget);
  });
}
