import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilogic_mobile_app/main.dart';

void main() {
  for (final width in [360.0, 320.0]) {
    testWidgets('employee skill fields fit a $width px phone', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 800);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(const MaterialApp(home: EmployeeFormPage()));
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Add Employee'), findsOneWidget);
      for (var i = 0; i < 5; i++) {
        await tester.drag(find.byType(ListView).first, const Offset(0, -1200));
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('intern skill fields fit a $width px phone', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 800);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(const MaterialApp(home: InternFormPage()));
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Add Intern'), findsOneWidget);
      for (var i = 0; i < 5; i++) {
        await tester.drag(find.byType(ListView).first, const Offset(0, -1200));
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(tester.takeException(), isNull);
    });
  }
}
