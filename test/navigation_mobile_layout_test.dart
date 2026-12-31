import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilogic_mobile_app/core/ui/widgets/glass_interactions.dart';
import 'package:ilogic_mobile_app/core/ui/theme/app_theme_controller.dart';
import 'package:ilogic_mobile_app/main.dart';
import 'package:ilogic_mobile_app/services/api_service.dart';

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

  testWidgets('Voice tab builds inside Dashboard without exceptions', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(393, 800);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final themeController = AppThemeController();
    addTearDown(themeController.dispose);

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) =>
            AppThemeScope(controller: themeController, child: child!),
        home: const DashboardPage(),
      ),
    );
    await tester.pump(const Duration(milliseconds: 350));

    final dynamic dashboardState = tester.state(find.byType(DashboardPage));
    dashboardState.setState(() {
      dashboardState.loading = false;
      dashboardState.error = null;
      dashboardState.selectedIndex = 5;
    });
    await tester.pump(const Duration(milliseconds: 350));

    tester.widget<GlassTabBar>(find.byType(GlassTabBar)).onSelected(3);
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.text('Voice Assistant'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'voice transcript commands open dashboard pages without Analyze',
    (tester) async {
      final oldStaff = ApiService.isStaff;
      addTearDown(() => ApiService.isStaff = oldStaff);
      ApiService.isStaff = true;
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(393, 800);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final themeController = AppThemeController();
      addTearDown(themeController.dispose);
      final commands = {
        'open employees': 'Search employees',
        'show customers': 'Search customers',
        'employee list kaatu': 'Search employees',
      };

      for (final command in commands.entries) {
        await tester.pumpWidget(
          MaterialApp(
            builder: (context, child) =>
                AppThemeScope(controller: themeController, child: child!),
            home: const DashboardPage(),
          ),
        );
        await tester.pump(const Duration(milliseconds: 350));

        final dynamic dashboardState = tester.state(find.byType(DashboardPage));
        dashboardState.setState(() {
          dashboardState.loading = false;
          dashboardState.error = null;
          dashboardState.selectedIndex = 5;
        });
        await tester.pump(const Duration(milliseconds: 350));

        tester.widget<GlassTabBar>(find.byType(GlassTabBar)).onSelected(3);
        await tester.pump(const Duration(milliseconds: 350));

        final transcriptField = find.byType(TextField).last;
        await tester.enterText(transcriptField, command.key);
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        await tester.ensureVisible(find.text(command.value));
        expect(find.text(command.value), findsOneWidget, reason: command.key);
        expect(
          find.text('Analyze recognized text'),
          findsNothing,
          reason: command.key,
        );
        expect(tester.takeException(), isNull, reason: command.key);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 350));
      }
    },
  );

  testWidgets('voice add commands open existing forms with labeled fields', (
    tester,
  ) async {
    final oldStaff = ApiService.isStaff;
    addTearDown(() => ApiService.isStaff = oldStaff);
    ApiService.isStaff = true;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(393, 800);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final themeController = AppThemeController();
    addTearDown(themeController.dispose);
    final commands = [
      (
        text: 'add employee name Ana Smith phone 9876543210',
        form: EmployeeFormPage,
        nameField: 'Employee Name',
        phoneField: 'Phone Number',
      ),
      (
        text: 'add customer name Acme Ltd phone 9876543210',
        form: CustomerFormPage,
        nameField: 'Company / Client Name',
        phoneField: 'Phone Number',
      ),
    ];

    for (final command in commands) {
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) =>
              AppThemeScope(controller: themeController, child: child!),
          home: const DashboardPage(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 350));
      final dynamic dashboardState = tester.state(find.byType(DashboardPage));
      dashboardState.setState(() {
        dashboardState.loading = false;
        dashboardState.error = null;
        dashboardState.selectedIndex = 5;
      });
      await tester.pump(const Duration(milliseconds: 350));
      tester.widget<GlassTabBar>(find.byType(GlassTabBar)).onSelected(3);
      await tester.pump(const Duration(milliseconds: 350));

      await tester.enterText(find.byType(TextField).last, command.text);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      for (var frame = 0; frame < 5; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(find.byType(command.form), findsOneWidget);
      final dynamic formState = tester.state(find.byType(command.form));
      expect(
        formState.fields[command.nameField].text,
        contains(
          command.nameField == 'Employee Name' ? 'Ana Smith' : 'Acme Ltd',
        ),
      );
      expect(formState.fields[command.phoneField].text, '9876543210');
      expect(formState.fields['Email'].text, isEmpty);
      if (command.nameField == 'Company / Client Name') {
        expect(formState.fields['WhatsApp Number'].text, isEmpty);
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 350));
    }
  });

  testWidgets('voice search opens the matching list with its query', (
    tester,
  ) async {
    final oldStaff = ApiService.isStaff;
    addTearDown(() => ApiService.isStaff = oldStaff);
    ApiService.isStaff = true;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(393, 800);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final themeController = AppThemeController();
    addTearDown(themeController.dispose);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) =>
            AppThemeScope(controller: themeController, child: child!),
        home: const DashboardPage(),
      ),
    );
    await tester.pump(const Duration(milliseconds: 350));
    final dynamic dashboardState = tester.state(find.byType(DashboardPage));
    dashboardState.setState(() {
      dashboardState.loading = false;
      dashboardState.error = null;
      dashboardState.selectedIndex = 5;
    });
    await tester.pump(const Duration(milliseconds: 350));
    tester.widget<GlassTabBar>(find.byType(GlassTabBar)).onSelected(3);
    await tester.pump(const Duration(milliseconds: 350));

    await tester.enterText(
      find.byType(TextField).last,
      'search customers for Acme Ltd',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Search customers'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField).first).controller!.text,
      'Acme Ltd',
    );
    expect(tester.takeException(), isNull);
  });
}
