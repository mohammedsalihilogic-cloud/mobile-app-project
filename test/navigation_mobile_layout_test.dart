import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilogic_mobile_app/main.dart';

void main() {
  testWidgets('employee destination uses a single-line label on phones', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 800);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const MaterialApp(home: DashboardPage()));
    await tester.pump(const Duration(milliseconds: 350));

    final employeeLabel = find.byWidgetPredicate(
      (widget) =>
          widget is Text && widget.data == 'Employees' && widget.maxLines == 1,
    );
    expect(employeeLabel, findsOneWidget);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Customers'), findsOneWidget);
    expect(find.text('Alerts'), findsOneWidget);
    expect(find.text('More'), findsOneWidget);
    expect(
      tester
          .renderObject<RenderParagraph>(employeeLabel)
          .getBoxesForSelection(
            const TextSelection(baseOffset: 0, extentOffset: 9),
          ),
      hasLength(1),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('employee destination keeps its full label on wider screens', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 800);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const MaterialApp(home: DashboardPage()));
    await tester.pump(const Duration(milliseconds: 350));

    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Text &&
            widget.data == 'Employees' &&
            widget.maxLines == 1,
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('desktop width uses NavigationRail at 1.3x text scale', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1000, 800);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(1.3)),
          child: child!,
        ),
        home: const DashboardPage(),
      ),
    );
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.text('Employees'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
