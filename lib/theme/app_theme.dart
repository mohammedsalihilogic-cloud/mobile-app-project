import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  final Color primary, accent, success, warning, danger;
  final Color gradientStart, gradientEnd;
  final Color glassFill, glassBorder, glassShadow;
  final Color background, surface, textPrimary, textSecondary;

  const AppPalette({
    required this.primary,
    required this.accent,
    required this.gradientStart,
    required this.gradientEnd,
    required this.success,
    required this.warning,
    required this.danger,
    required this.glassFill,
    required this.glassBorder,
    required this.glassShadow,
    required this.background,
    required this.surface,
    required this.textPrimary,
    required this.textSecondary,
  });

  static const light = AppPalette(
    primary: AppColors.primary,
    accent: AppColors.accent,
    gradientStart: AppColors.accent,
    gradientEnd: AppColors.primary,
    success: AppColors.success,
    warning: AppColors.warning,
    danger: AppColors.danger,
    glassFill: Color(0xE0FFFFFF),
    glassBorder: AppColors.border,
    glassShadow: AppColors.shadow,
    background: AppColors.background,
    surface: AppColors.surface,
    textPrimary: AppColors.text,
    textSecondary: AppColors.textSecondary,
  );

  static const dark = AppPalette(
    primary: Color(0xFF287BFF),
    accent: Color(0xFF4595FF),
    gradientStart: Color(0xFF2563EB),
    gradientEnd: Color(0xFF7047FF),
    success: Color(0xFF20D879),
    warning: Color(0xFFFFAA32),
    danger: Color(0xFFFF4D5A),
    glassFill: Color(0xE6171B26),
    glassBorder: Color(0x407F8FB3),
    glassShadow: Color(0x99000000),
    background: Color(0xFF05070D),
    surface: Color(0xFF0B1020),
    textPrimary: Color(0xFFFFFFFF),
    textSecondary: Color(0xFFA7B0C2),
  );

  @override
  AppPalette copyWith({
    Color? primary,
    Color? accent,
    Color? gradientStart,
    Color? gradientEnd,
    Color? success,
    Color? warning,
    Color? danger,
    Color? glassFill,
    Color? glassBorder,
    Color? glassShadow,
    Color? background,
    Color? surface,
    Color? textPrimary,
    Color? textSecondary,
  }) => AppPalette(
    primary: primary ?? this.primary,
    accent: accent ?? this.accent,
    gradientStart: gradientStart ?? this.gradientStart,
    gradientEnd: gradientEnd ?? this.gradientEnd,
    success: success ?? this.success,
    warning: warning ?? this.warning,
    danger: danger ?? this.danger,
    glassFill: glassFill ?? this.glassFill,
    glassBorder: glassBorder ?? this.glassBorder,
    glassShadow: glassShadow ?? this.glassShadow,
    background: background ?? this.background,
    surface: surface ?? this.surface,
    textPrimary: textPrimary ?? this.textPrimary,
    textSecondary: textSecondary ?? this.textSecondary,
  );

  @override
  AppPalette lerp(covariant AppPalette? other, double t) => other == null
      ? this
      : AppPalette(
          primary: Color.lerp(primary, other.primary, t)!,
          accent: Color.lerp(accent, other.accent, t)!,
          gradientStart: Color.lerp(gradientStart, other.gradientStart, t)!,
          gradientEnd: Color.lerp(gradientEnd, other.gradientEnd, t)!,
          success: Color.lerp(success, other.success, t)!,
          warning: Color.lerp(warning, other.warning, t)!,
          danger: Color.lerp(danger, other.danger, t)!,
          glassFill: Color.lerp(glassFill, other.glassFill, t)!,
          glassBorder: Color.lerp(glassBorder, other.glassBorder, t)!,
          glassShadow: Color.lerp(glassShadow, other.glassShadow, t)!,
          background: Color.lerp(background, other.background, t)!,
          surface: Color.lerp(surface, other.surface, t)!,
          textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
          textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
        );
}

@immutable
class GlassConfig extends ThemeExtension<GlassConfig> {
  final bool blurEnabled;
  final bool reduceEffects;
  final bool lowEndDevice;
  final double maxBlurSigma;

  const GlassConfig({
    this.blurEnabled = false,
    this.reduceEffects = false,
    this.lowEndDevice = false,
    this.maxBlurSigma = 20,
  });

  double effectiveBlur(double requested) =>
      blurEnabled ? requested.clamp(0, maxBlurSigma).toDouble() : 0;

  @override
  GlassConfig copyWith({
    bool? blurEnabled,
    bool? reduceEffects,
    bool? lowEndDevice,
    double? maxBlurSigma,
  }) => GlassConfig(
    blurEnabled: blurEnabled ?? this.blurEnabled,
    reduceEffects: reduceEffects ?? this.reduceEffects,
    lowEndDevice: lowEndDevice ?? this.lowEndDevice,
    maxBlurSigma: maxBlurSigma ?? this.maxBlurSigma,
  );

  @override
  GlassConfig lerp(covariant GlassConfig? other, double t) => other == null
      ? this
      : GlassConfig(
          blurEnabled: t < .5 ? blurEnabled : other.blurEnabled,
          reduceEffects: t < .5 ? reduceEffects : other.reduceEffects,
          lowEndDevice: t < .5 ? lowEndDevice : other.lowEndDevice,
          maxBlurSigma: lerpDouble(maxBlurSigma, other.maxBlurSigma, t)!,
        );
}

abstract final class AppSpacing {
  static const x1 = 4.0;
  static const x2 = 8.0;
  static const x3 = 12.0;
  static const x4 = 16.0;
  static const x6 = 24.0;
  static const x8 = 32.0;
}

abstract final class AppRadius {
  static const small = 12.0;
  static const medium = 20.0;
  static const large = 24.0;
  static const extraLarge = 28.0;
}

abstract final class AppColors {
  static const background = Color(0xFFEEF5FF);
  static const surface = Color(0xFFFFFFFF);
  static const surfaceOverlay = Color(0xCCFFFFFF);
  static const surfaceBorderOverlay = Color(0xBFFFFFFF);
  static const textOnPrimaryMuted = Color(0xFFD8E2FF);
  static const border = Color(0xFFDDE8FA);
  static const primary = Color(0xFF0049E6);
  static const primarySoft = Color(0xFFE5F0FF);
  static const accent = Color(0xFF168BFF);
  static const text = Color(0xFF0B1F5C);
  static const textSecondary = Color(0xFF5A6690);
  static const success = Color(0xFF15803D);
  static const warning = Color(0xFFB45309);
  static const danger = Color(0xFFC62828);
  static const shadow = Color(0x20172033);
  static const statBlue = Color(0xFFEAF2FF);
  static const statPurple = Color(0xFFF5EEFF);
  static const statTeal = Color(0xFFE6F7F4);
  static const statOrange = Color(0xFFFFF4E5);
  static const navigationIndicator = Color(0xFFEAF0FF);
  static const teal = Color(0xFF167D6A);
  static const navy = text;
  static const orange = Color(0xFF9A5700);
  static const purple = Color(0xFF7252A5);
  static const blue = primary;
  static const mint = statTeal;
  static const sky = Color(0xFFEAF4FF);
  static const skyLight = Color(0xFFEAF4FF);
  static const cream = surface;
  static const peach = statOrange;
  static const lavender = statPurple;
}

abstract final class AppTints {
  static const all = <Color>[
    AppColors.cream,
    AppColors.peach,
    AppColors.lavender,
    AppColors.sky,
    AppColors.mint,
  ];
}

const appLeafShape = BorderRadius.all(Radius.circular(AppRadius.medium));

abstract final class AppBlur {
  static const subtle = 8.0;
  static const medium = 14.0;
  static const strong = 20.0;
  static const maxBackdropLayersPerScreen = 2;
}

abstract final class AppElevation {
  static const flat = 0.0;
  static const low = 2.0;
  static const raised = 8.0;
}

abstract final class AppTypography {
  static TextTheme textTheme(TextTheme base) {
    final inter = GoogleFonts.interTextTheme(base);
    return inter.copyWith(
      displayLarge: GoogleFonts.inter(
        fontSize: 36,
        fontWeight: FontWeight.w700,
      ),
      displayMedium: GoogleFonts.inter(
        fontSize: 32,
        fontWeight: FontWeight.w700,
      ),
      displaySmall: GoogleFonts.inter(
        fontSize: 28,
        fontWeight: FontWeight.w700,
      ),
      headlineLarge: GoogleFonts.inter(
        fontSize: 26,
        fontWeight: FontWeight.w700,
      ),
      headlineMedium: GoogleFonts.inter(
        fontSize: 22,
        fontWeight: FontWeight.w700,
      ),
      headlineSmall: GoogleFonts.inter(
        fontSize: 20,
        fontWeight: FontWeight.w700,
      ),
      titleLarge: GoogleFonts.inter(fontSize: 18, fontWeight: FontWeight.w700),
      titleMedium: GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w700),
      titleSmall: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w700),
      bodyLarge: GoogleFonts.inter(fontSize: 16),
      bodyMedium: GoogleFonts.inter(fontSize: 14),
      bodySmall: GoogleFonts.inter(fontSize: 12),
      labelLarge: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w700),
      labelMedium: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w700),
      labelSmall: GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w700),
    );
  }
}

class FadeSlidePageTransitionsBuilder extends PageTransitionsBuilder {
  const FadeSlidePageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    final slide = animation.drive(
      Tween<Offset>(
        begin: const Offset(0, .035),
        end: Offset.zero,
      ).chain(CurveTween(curve: Curves.easeOutCubic)),
    );
    return FadeTransition(
      opacity: animation,
      child: SlideTransition(position: slide, child: child),
    );
  }
}

abstract final class AppTheme {
  static final light = _build(Brightness.light);
  static final dark = _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final palette = brightness == Brightness.dark
        ? AppPalette.dark
        : AppPalette.light;
    final isDark = brightness == Brightness.dark;
    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      scaffoldBackgroundColor: Colors.transparent,
      colorScheme:
          ColorScheme.fromSeed(
            seedColor: const Color(0xFF1769FF),
            brightness: brightness,
          ).copyWith(
            primary: palette.primary,
            onPrimary: Colors.white,
            secondary: palette.accent,
            onSecondary: Colors.white,
            surface: palette.surface,
            surfaceContainerLow: palette.surface,
            surfaceContainer: palette.glassFill,
            surfaceContainerHigh: isDark
                ? const Color(0xFF202635)
                : const Color(0xFFF7F9FF),
            surfaceContainerHighest: isDark
                ? const Color(0xFF252C3B)
                : const Color(0xFFEEF2FF),
            onSurface: palette.textPrimary,
            outline: palette.glassBorder,
            error: palette.danger,
          ),
      extensions: [
        palette,
        const GlassConfig(
          blurEnabled: true,
          reduceEffects: false,
          maxBlurSigma: 12,
        ),
      ],
    );
    return base.copyWith(
      textTheme: AppTypography.textTheme(base.textTheme).apply(
        bodyColor: palette.textPrimary,
        displayColor: palette.textPrimary,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: palette.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      cardTheme: CardThemeData(
        color: palette.glassFill,
        elevation: isDark ? 0 : 1,
        shadowColor: palette.glassShadow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.medium),
          side: BorderSide(color: palette.glassBorder),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: palette.surface,
        indicatorColor: isDark
            ? palette.primary.withValues(alpha: .18)
            : AppColors.navigationIndicator,
        height: 68,
        elevation: 0,
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: palette.primary,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(AppRadius.medium)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: palette.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.medium),
          side: BorderSide(color: palette.glassBorder),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: palette.glassFill,
        hintStyle: TextStyle(color: palette.textSecondary),
        labelStyle: TextStyle(color: palette.textSecondary),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.medium),
          borderSide: BorderSide(color: palette.glassBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.medium),
          borderSide: BorderSide(color: palette.glassBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.medium),
          borderSide: BorderSide(color: palette.primary, width: 1.5),
        ),
      ),
      dividerTheme: DividerThemeData(color: palette.glassBorder, thickness: 1),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: isDark
            ? const Color(0xFF202C50)
            : const Color(0xFF16244B),
        contentTextStyle: const TextStyle(color: Colors.white),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.small),
        ),
      ),
    );
  }
}

extension AppThemeContext on BuildContext {
  AppPalette get appPalette =>
      Theme.of(this).extension<AppPalette>() ??
      (Theme.of(this).brightness == Brightness.dark
          ? AppPalette.dark
          : AppPalette.light);

  GlassConfig get glassConfig =>
      Theme.of(this).extension<GlassConfig>() ?? const GlassConfig();
}
