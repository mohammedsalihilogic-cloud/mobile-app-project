import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppThemeController extends ChangeNotifier {
  static const _preferenceKey = 'app_theme_mode';

  ThemeMode _themeMode = ThemeMode.light;
  Future<void>? _loadOperation;

  ThemeMode get themeMode => _themeMode;

  Future<void> load() async {
    final activeLoad = _loadOperation;
    if (activeLoad != null) {
      await activeLoad;
      return;
    }

    final operation = _loadSavedTheme();
    _loadOperation = operation;
    try {
      await operation;
    } catch (_) {
      _loadOperation = null;
      rethrow;
    }
  }

  Future<void> _loadSavedTheme() async {
    final preferences = await SharedPreferences.getInstance();
    final savedMode = preferences.getString(_preferenceKey);
    if (savedMode == null) return;

    final mode = switch (savedMode) {
      'system' => ThemeMode.system,
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => null,
    };
    if (mode == null) {
      await preferences.remove(_preferenceKey);
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: FormatException('Unknown saved theme mode: $savedMode'),
          library: 'iLOGIC theme preferences',
          context: ErrorDescription('while restoring the saved app theme'),
        ),
      );
      return;
    }

    _themeMode = mode;
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    await load();
    if (_themeMode == mode) return;

    final oldMode = _themeMode;
    _themeMode = mode;
    notifyListeners();
    try {
      final preferences = await SharedPreferences.getInstance();
      final saved = await preferences.setString(_preferenceKey, mode.name);
      if (!saved) throw StateError('Theme preference could not be saved.');
    } catch (error, stackTrace) {
      _themeMode = oldMode;
      notifyListeners();
      Error.throwWithStackTrace(error, stackTrace);
    }
  }
}

class AppThemeScope extends InheritedNotifier<AppThemeController> {
  const AppThemeScope({
    super.key,
    required AppThemeController controller,
    required super.child,
  }) : super(notifier: controller);

  static AppThemeController of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppThemeScope>();
    assert(scope != null, 'AppThemeScope is missing from this context.');
    return scope!.notifier!;
  }
}
