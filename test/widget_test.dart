import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ilogic_mobile_app/main.dart';
import 'package:ilogic_mobile_app/services/api_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Login screen is shown first', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 800);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const IlogicApp());

    expect(find.text('iLOGIC TECH'), findsOneWidget);
    expect(find.text('LOGIN'), findsOneWidget);
    expect(find.text('Username'), findsOneWidget);
    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.text('USERNAME'), findsOneWidget);
    expect(find.text('PASSWORD'), findsOneWidget);
    const configuredApiBaseUrl = String.fromEnvironment('API_BASE_URL');
    expect(
      ApiService.baseUrl,
      configuredApiBaseUrl.isEmpty
          ? 'http://10.0.2.2:8000/api'
          : configuredApiBaseUrl,
    );
    expect(tester.takeException(), isNull);
  });
}
