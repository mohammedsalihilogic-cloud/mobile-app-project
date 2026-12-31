import 'dart:async';
import 'package:skeletonizer/skeletonizer.dart';
import 'dart:convert';

import 'package:animations/animations.dart';
import 'package:flutter/services.dart';
import 'features/ai_phase7_page.dart';
import 'features/ai_workspace/voice_navigation.dart';
import 'features/ai_workspace/voice_confirmation.dart';
import 'services/api_service.dart';
import 'services/ai_service.dart';
import 'widgets/glass_ui.dart';
import 'core/ui/index.dart';
import 'core/ui/theme/app_theme_controller.dart';
import 'core/ui/showcase/glass_showcase_page.dart';
import 'package:flutter/foundation.dart' show kIsWeb, kReleaseMode;
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:share_plus/share_plus.dart';

part 'widgets/app_helpers.dart';
part 'models/record_item.dart';
part 'models/employee.dart';
part 'models/customer.dart';
part 'models/intern.dart';
part 'screens/login_screen.dart';
part 'screens/dashboard_screen.dart';
part 'screens/employee_screens.dart';
part 'screens/client_screens.dart';
part 'screens/intern_screens.dart';
part 'screens/alerts_screen.dart';

void main() => runApp(const IlogicApp());

String initialsFor(String name) {
  final parts = name
      .trim()
      .split(RegExp(r'\s+'))
      .where((part) => part.isNotEmpty)
      .toList();
  if (parts.isEmpty) return '?';
  return parts
      .take(2)
      .map((part) => part.characters.first.toUpperCase())
      .join();
}

Route<T> sharedAxisRoute<T>(Widget page) => PageRouteBuilder<T>(
  pageBuilder: (_, _, _) => page,
  transitionDuration: const Duration(milliseconds: 250),
  reverseTransitionDuration: const Duration(milliseconds: 250),
  transitionsBuilder: (context, animation, secondaryAnimation, child) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return SharedAxisTransition(
      animation: animation,
      secondaryAnimation: secondaryAnimation,
      transitionType: SharedAxisTransitionType.horizontal,
      child: child,
    );
  },
);

const primary = Color(0xFF2457D6);

// ==================================================
// APP
// ==================================================

class IlogicApp extends StatefulWidget {
  const IlogicApp({super.key});

  @override
  State<IlogicApp> createState() => _IlogicAppState();
}

class _IlogicAppState extends State<IlogicApp> {
  final _themeController = AppThemeController();

  @override
  void initState() {
    super.initState();
    unawaited(_themeController.load());
  }

  @override
  void dispose() {
    _themeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _themeController,
      builder: (context, _) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'iLOGIC TECH',
        themeMode: _themeController.themeMode,
        themeAnimationDuration: const Duration(milliseconds: 320),
        themeAnimationCurve: Curves.easeInOutCubic,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        builder: (context, child) => AppThemeScope(
          controller: _themeController,
          child: AppBackground(child: child ?? const SizedBox.shrink()),
        ),
        routes: {
          if (!kReleaseMode) '/ui-showcase': (_) => const GlassShowcasePage(),
        },
        home: const LoginPage(),
      ),
    );
  }
}

// ==================================================
