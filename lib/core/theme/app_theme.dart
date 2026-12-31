import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

// =============================================================================
// APP COLORS
// All hex values sourced directly from the Luminous Finance Stitch design tokens.
// =============================================================================
class AppColorsExtension extends ThemeExtension<AppColorsExtension> {
  final Color background;
  final Color surface;
  final Color surfaceContainerLowest;
  final Color surfaceContainerLow;
  final Color surfaceContainer;
  final Color surfaceContainerHigh;
  final Color surfaceContainerHighest;
  final Color surfaceVariant;
  final Color surfaceBright;
  final Color primary;
  final Color primaryContainer;
  final Color onPrimaryContainer;
  final Color primaryFixed;
  final Color primaryFixedDim;
  final Color inversePrimary;
  final Color secondary;
  final Color secondaryContainer;
  final Color onSecondary;
  final Color onSecondaryContainer;
  final Color tertiary;
  final Color tertiaryContainer;
  final Color onTertiaryContainer;
  final Color error;
  final Color errorContainer;
  final Color onError;
  final Color onErrorContainer;
  final Color success;
  final Color onSuccess;
  final Color warning;
  final Color onWarning;
  final Color onSurface;
  final Color onBackground;
  final Color onSurfaceVariant;
  final Color inverseSurface;
  final Color inverseOnSurface;
  final Color outline;
  final Color outlineVariant;

  final List<Color> chartPalettes;
  final List<Color> categoryPalettes;

  const AppColorsExtension({
    required this.background,
    required this.surface,
    required this.surfaceContainerLowest,
    required this.surfaceContainerLow,
    required this.surfaceContainer,
    required this.surfaceContainerHigh,
    required this.surfaceContainerHighest,
    required this.surfaceVariant,
    required this.surfaceBright,
    required this.primary,
    required this.primaryContainer,
    required this.onPrimaryContainer,
    required this.primaryFixed,
    required this.primaryFixedDim,
    required this.inversePrimary,
    required this.secondary,
    required this.secondaryContainer,
    required this.onSecondary,
    required this.onSecondaryContainer,
    required this.tertiary,
    required this.tertiaryContainer,
    required this.onTertiaryContainer,
    required this.error,
    required this.errorContainer,
    required this.onError,
    required this.onErrorContainer,
    this.success = const Color(0xFF34D399),
    this.onSuccess = const Color(0xFF022C22),
    this.warning = const Color(0xFFFBBF24),
    this.onWarning = const Color(0xFF451A03),
    required this.onSurface,
    required this.onBackground,
    required this.onSurfaceVariant,
    required this.inverseSurface,
    required this.inverseOnSurface,
    required this.outline,
    required this.outlineVariant,
    this.chartPalettes = const [
      Color(0xFF4F46E5), Color(0xFF6BD8CB), Color(0xFFD0BCFF), Color(0xFFFFB4AB),
      Color(0xFF29A195), Color(0xFFC3C0FF), Color(0xFFE2DFFF), Color(0xFF918FA1),
    ],
    this.categoryPalettes = const [
      Color(0xFF4F46E5), Color(0xFF0D9488), Color(0xFFF59E0B), Color(0xFFE11D48),
      Color(0xFF059669), Color(0xFF2563EB), Color(0xFF7C3AED), Color(0xFFDB2777),
      Color(0xFFD97706), Color(0xFF4B5563),
    ],
  });

  @override
  ThemeExtension<AppColorsExtension> copyWith({
    Color? background,
    Color? surface,
    Color? surfaceContainerLowest,
    Color? surfaceContainerLow,
    Color? surfaceContainer,
    Color? surfaceContainerHigh,
    Color? surfaceContainerHighest,
    Color? surfaceVariant,
    Color? surfaceBright,
    Color? primary,
    Color? primaryContainer,
    Color? onPrimaryContainer,
    Color? primaryFixed,
    Color? primaryFixedDim,
    Color? inversePrimary,
    Color? secondary,
    Color? secondaryContainer,
    Color? onSecondary,
    Color? onSecondaryContainer,
    Color? tertiary,
    Color? tertiaryContainer,
    Color? onTertiaryContainer,
    Color? error,
    Color? errorContainer,
    Color? onError,
    Color? onErrorContainer,
    Color? success,
    Color? onSuccess,
    Color? warning,
    Color? onWarning,
    Color? onSurface,
    Color? onBackground,
    Color? onSurfaceVariant,
    Color? inverseSurface,
    Color? inverseOnSurface,
    Color? outline,
    Color? outlineVariant,
    List<Color>? chartPalettes,
    List<Color>? categoryPalettes,
  }) {
    return AppColorsExtension(
      background: background ?? this.background,
      surface: surface ?? this.surface,
      surfaceContainerLowest: surfaceContainerLowest ?? this.surfaceContainerLowest,
      surfaceContainerLow: surfaceContainerLow ?? this.surfaceContainerLow,
      surfaceContainer: surfaceContainer ?? this.surfaceContainer,
      surfaceContainerHigh: surfaceContainerHigh ?? this.surfaceContainerHigh,
      surfaceContainerHighest: surfaceContainerHighest ?? this.surfaceContainerHighest,
      surfaceVariant: surfaceVariant ?? this.surfaceVariant,
      surfaceBright: surfaceBright ?? this.surfaceBright,
      primary: primary ?? this.primary,
      primaryContainer: primaryContainer ?? this.primaryContainer,
      onPrimaryContainer: onPrimaryContainer ?? this.onPrimaryContainer,
      primaryFixed: primaryFixed ?? this.primaryFixed,
      primaryFixedDim: primaryFixedDim ?? this.primaryFixedDim,
      inversePrimary: inversePrimary ?? this.inversePrimary,
      secondary: secondary ?? this.secondary,
      secondaryContainer: secondaryContainer ?? this.secondaryContainer,
      onSecondary: onSecondary ?? this.onSecondary,
      onSecondaryContainer: onSecondaryContainer ?? this.onSecondaryContainer,
      tertiary: tertiary ?? this.tertiary,
      tertiaryContainer: tertiaryContainer ?? this.tertiaryContainer,
      onTertiaryContainer: onTertiaryContainer ?? this.onTertiaryContainer,
      error: error ?? this.error,
      errorContainer: errorContainer ?? this.errorContainer,
      onError: onError ?? this.onError,
      onErrorContainer: onErrorContainer ?? this.onErrorContainer,
      success: success ?? this.success,
      onSuccess: onSuccess ?? this.onSuccess,
      warning: warning ?? this.warning,
      onWarning: onWarning ?? this.onWarning,
      onSurface: onSurface ?? this.onSurface,
      onBackground: onBackground ?? this.onBackground,
      onSurfaceVariant: onSurfaceVariant ?? this.onSurfaceVariant,
      inverseSurface: inverseSurface ?? this.inverseSurface,
      inverseOnSurface: inverseOnSurface ?? this.inverseOnSurface,
      outline: outline ?? this.outline,
      outlineVariant: outlineVariant ?? this.outlineVariant,
      chartPalettes: chartPalettes ?? this.chartPalettes,
      categoryPalettes: categoryPalettes ?? this.categoryPalettes,
    );
  }

  @override
  ThemeExtension<AppColorsExtension> lerp(ThemeExtension<AppColorsExtension>? other, double t) {
    if (other is! AppColorsExtension) return this;
    return AppColorsExtension(
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceContainerLowest: Color.lerp(surfaceContainerLowest, other.surfaceContainerLowest, t)!,
      surfaceContainerLow: Color.lerp(surfaceContainerLow, other.surfaceContainerLow, t)!,
      surfaceContainer: Color.lerp(surfaceContainer, other.surfaceContainer, t)!,
      surfaceContainerHigh: Color.lerp(surfaceContainerHigh, other.surfaceContainerHigh, t)!,
      surfaceContainerHighest: Color.lerp(surfaceContainerHighest, other.surfaceContainerHighest, t)!,
      surfaceVariant: Color.lerp(surfaceVariant, other.surfaceVariant, t)!,
      surfaceBright: Color.lerp(surfaceBright, other.surfaceBright, t)!,
      primary: Color.lerp(primary, other.primary, t)!,
      primaryContainer: Color.lerp(primaryContainer, other.primaryContainer, t)!,
      onPrimaryContainer: Color.lerp(onPrimaryContainer, other.onPrimaryContainer, t)!,
      primaryFixed: Color.lerp(primaryFixed, other.primaryFixed, t)!,
      primaryFixedDim: Color.lerp(primaryFixedDim, other.primaryFixedDim, t)!,
      inversePrimary: Color.lerp(inversePrimary, other.inversePrimary, t)!,
      secondary: Color.lerp(secondary, other.secondary, t)!,
      secondaryContainer: Color.lerp(secondaryContainer, other.secondaryContainer, t)!,
      onSecondary: Color.lerp(onSecondary, other.onSecondary, t)!,
      onSecondaryContainer: Color.lerp(onSecondaryContainer, other.onSecondaryContainer, t)!,
      tertiary: Color.lerp(tertiary, other.tertiary, t)!,
      tertiaryContainer: Color.lerp(tertiaryContainer, other.tertiaryContainer, t)!,
      onTertiaryContainer: Color.lerp(onTertiaryContainer, other.onTertiaryContainer, t)!,
      error: Color.lerp(error, other.error, t)!,
      errorContainer: Color.lerp(errorContainer, other.errorContainer, t)!,
      onError: Color.lerp(onError, other.onError, t)!,
      onErrorContainer: Color.lerp(onErrorContainer, other.onErrorContainer, t)!,
      success: Color.lerp(success, other.success, t)!,
      onSuccess: Color.lerp(onSuccess, other.onSuccess, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      onWarning: Color.lerp(onWarning, other.onWarning, t)!,
      onSurface: Color.lerp(onSurface, other.onSurface, t)!,
      onBackground: Color.lerp(onBackground, other.onBackground, t)!,
      onSurfaceVariant: Color.lerp(onSurfaceVariant, other.onSurfaceVariant, t)!,
      inverseSurface: Color.lerp(inverseSurface, other.inverseSurface, t)!,
      inverseOnSurface: Color.lerp(inverseOnSurface, other.inverseOnSurface, t)!,
      outline: Color.lerp(outline, other.outline, t)!,
      outlineVariant: Color.lerp(outlineVariant, other.outlineVariant, t)!,
      chartPalettes: t < 0.5 ? chartPalettes : other.chartPalettes,
      categoryPalettes: t < 0.5 ? categoryPalettes : other.categoryPalettes,
    );
  }

  // Derived properties
  Color get income => secondary;
  Color get expense => error;
  Color get safeZone => secondary;

  Color get cardBorder => outlineVariant.withValues(alpha: 0.30);
  Color get inputBorder => outlineVariant.withValues(alpha: 0.50);
  Color get inputFocusBorder => primaryContainer;
  Color get inputFocusGlow => primaryContainer.withValues(alpha: 0.40);
  Color get indigoGlow => primaryContainer.withValues(alpha: 0.40);
  Color get bottomNavShadow => primaryContainer.withValues(alpha: 0.08);
  Color get chartFillStart => primaryContainer.withValues(alpha: 0.30);
  Color get chartPointGlow => primaryContainer.withValues(alpha: 0.80);
}

extension AppColorsExtensionCtx on BuildContext {
  AppColorsExtension get appColors => Theme.of(this).extension<AppColorsExtension>()!;
}

// Light theme colors based on devkumarpatel.vercel.app (WCAG 2.2 AA tuned)
const lightColors = AppColorsExtension(
  background: Color(0xFFF8FAFC), // slate-50
  surface: Color(0xFFFFFFFF),
  surfaceContainerLowest: Color(0xFFFFFFFF),
  surfaceContainerLow: Color(0xFFF1F5F9), // slate-100
  surfaceContainer: Color(0xFFFFFFFF),
  surfaceContainerHigh: Color(0xFFE2E8F0), // slate-200
  surfaceContainerHighest: Color(0xFFCBD5E1), // slate-300
  surfaceVariant: Color(0xFFE2E8F0),
  surfaceBright: Color(0xFFF8FAFC),
  primary: Color(0xFF2563EB), // blue-600
  primaryContainer: Color(0xFF2563EB),
  onPrimaryContainer: Color(0xFFFFFFFF),
  primaryFixed: Color(0xFF54A2FF), // blue-400
  primaryFixedDim: Color(0xFF2563EB),
  inversePrimary: Color(0xFFE2E8F0),
  secondary: Color(0xFF0E7490), // cyan-700
  secondaryContainer: Color(0xFF0E7490),
  onSecondary: Color(0xFFFFFFFF),
  onSecondaryContainer: Color(0xFFFFFFFF),
  tertiary: Color(0xFF7C3AED), // violet-600
  tertiaryContainer: Color(0xFF7C3AED),
  onTertiaryContainer: Color(0xFFFFFFFF),
  error: Color(0xFFC2410C), // orange-700
  errorContainer: Color(0xFFC2410C),
  onError: Color(0xFFFFFFFF),
  onErrorContainer: Color(0xFFFFFFFF),
  success: Color(0xFF047857), // emerald-700
  onSuccess: Color(0xFFFFFFFF),
  warning: Color(0xFFB45309), // amber-700
  onWarning: Color(0xFFFFFFFF),
  onSurface: Color(0xFF020617), // slate-950
  onBackground: Color(0xFF020617),
  onSurfaceVariant: Color(0xFF475569), // slate-600
  inverseSurface: Color(0xFF020617),
  inverseOnSurface: Color(0xFFF8FAFC),
  outline: Color(0xFF94A3B8), // slate-400
  outlineVariant: Color(0xFFCBD5E1), // slate-300
);

// Dark theme colors (Luminous Finance original + devkumarpatel accents where applicable)
const darkColors = AppColorsExtension(
  background: Color(0xFF13121B),
  surface: Color(0xFF13121B),
  surfaceContainerLowest: Color(0xFF0E0D16),
  surfaceContainerLow: Color(0xFF1B1B24),
  surfaceContainer: Color(0xFF1F1F28),
  surfaceContainerHigh: Color(0xFF2A2933),
  surfaceContainerHighest: Color(0xFF35343E),
  surfaceVariant: Color(0xFF35343E),
  surfaceBright: Color(0xFF393842),
  primary: Color(0xFFC3C0FF),
  primaryContainer: Color(0xFF4F46E5),
  onPrimaryContainer: Color(0xFFECEBFF),
  primaryFixed: Color(0xFFE2DFFF),
  primaryFixedDim: Color(0xFFC3C0FF),
  inversePrimary: Color(0xFF4D44E3),
  secondary: Color(0xFF6BD8CB),
  secondaryContainer: Color(0xFF29A195),
  onSecondary: Color(0xFF003732),
  onSecondaryContainer: Color(0xFF00302B),
  tertiary: Color(0xFFD0BCFF),
  tertiaryContainer: Color(0xFF6F3DD9),
  onTertiaryContainer: Color(0xFFE3D5FF),
  error: Color(0xFFFFB4AB),
  errorContainer: Color(0xFF93000A),
  onError: Color(0xFF690005),
  onErrorContainer: Color(0xFFFFDAD6),
  success: Color(0xFF34D399),
  onSuccess: Color(0xFF022C22),
  warning: Color(0xFFFBBF24),
  onWarning: Color(0xFF451A03),
  onSurface: Color(0xFFE4E1EE),
  onBackground: Color(0xFFE4E1EE),
  onSurfaceVariant: Color(0xFFC7C4D8),
  inverseSurface: Color(0xFFE4E1EE),
  inverseOnSurface: Color(0xFF302F39),
  outline: Color(0xFF918FA1),
  outlineVariant: Color(0xFF464555),
);

/// Pure OLED pitch-black theme for AMOLED and Super Retina displays.
const oledDarkColors = AppColorsExtension(
  background: Color(0xFF000000),
  surface: Color(0xFF000000),
  surfaceContainerLowest: Color(0xFF000000),
  surfaceContainerLow: Color(0xFF0D0D12),
  surfaceContainer: Color(0xFF15141D),
  surfaceContainerHigh: Color(0xFF201F2A),
  surfaceContainerHighest: Color(0xFF2C2B37),
  surfaceVariant: Color(0xFF2C2B37),
  surfaceBright: Color(0xFF353441),
  primary: Color(0xFFC3C0FF),
  primaryContainer: Color(0xFF4F46E5),
  onPrimaryContainer: Color(0xFFECEBFF),
  primaryFixed: Color(0xFFE2DFFF),
  primaryFixedDim: Color(0xFFC3C0FF),
  inversePrimary: Color(0xFF4D44E3),
  secondary: Color(0xFF6BD8CB),
  secondaryContainer: Color(0xFF29A195),
  onSecondary: Color(0xFF003732),
  onSecondaryContainer: Color(0xFF00302B),
  tertiary: Color(0xFFD0BCFF),
  tertiaryContainer: Color(0xFF6F3DD9),
  onTertiaryContainer: Color(0xFFE3D5FF),
  error: Color(0xFFFFB4AB),
  errorContainer: Color(0xFF93000A),
  onError: Color(0xFF690005),
  onErrorContainer: Color(0xFFFFDAD6),
  success: Color(0xFF34D399),
  onSuccess: Color(0xFF022C22),
  warning: Color(0xFFFBBF24),
  onWarning: Color(0xFF451A03),
  onSurface: Color(0xFFE4E1EE),
  onBackground: Color(0xFFE4E1EE),
  onSurfaceVariant: Color(0xFFC7C4D8),
  inverseSurface: Color(0xFFE4E1EE),
  inverseOnSurface: Color(0xFF302F39),
  outline: Color(0xFF918FA1),
  outlineVariant: Color(0xFF464555),
);

// Backward compatibility redirect - DO NOT USE IN NEW CODE!
// We keep this temporarily so the app still compiles before we replace everything.
// It uses dark colors by default (so app looks exactly the same).
abstract final class AppColors {
  static Color background = const Color(0xFF13121B);
  static Color surface = const Color(0xFF13121B);
  static Color surfaceContainerLowest = const Color(0xFF0E0D16);
  static Color surfaceContainerLow = const Color(0xFF1B1B24);
  static Color surfaceContainer = const Color(0xFF1F1F28);
  static Color surfaceContainerHigh = const Color(0xFF2A2933);
  static Color surfaceContainerHighest = const Color(0xFF35343E);
  static Color surfaceVariant = const Color(0xFF35343E);
  static Color surfaceBright = const Color(0xFF393842);
  static Color primary = const Color(0xFFC3C0FF);
  static Color primaryContainer = const Color(0xFF4F46E5);
  static Color onPrimaryContainer = const Color(0xFFDAD7FF);
  static Color primaryFixed = const Color(0xFFE2DFFF);
  static Color primaryFixedDim = const Color(0xFFC3C0FF);
  static Color inversePrimary = const Color(0xFF4D44E3);
  static Color secondary = const Color(0xFF6BD8CB);
  static Color secondaryContainer = const Color(0xFF29A195);
  static Color onSecondary = const Color(0xFF003732);
  static Color onSecondaryContainer = const Color(0xFF00302B);
  static Color tertiary = const Color(0xFFD0BCFF);
  static Color tertiaryContainer = const Color(0xFF6F3DD9);
  static Color onTertiaryContainer = const Color(0xFFE3D5FF);
  static Color error = const Color(0xFFFFB4AB);
  static Color errorContainer = const Color(0xFF93000A);
  static Color onError = const Color(0xFF690005);
  static Color onErrorContainer = const Color(0xFFFFDAD6);
  static Color onSurface = const Color(0xFFE4E1EE);
  static Color onBackground = const Color(0xFFE4E1EE);
  static Color onSurfaceVariant = const Color(0xFFC7C4D8);
  static Color inverseSurface = const Color(0xFFE4E1EE);
  static Color inverseOnSurface = const Color(0xFF302F39);
  static Color outline = const Color(0xFF918FA1);
  static Color outlineVariant = const Color(0xFF464555);

  static Color income = secondary;
  static Color expense = error;
  static Color safeZone = secondary;

  static Color get cardBorder => outlineVariant.withValues(alpha: 0.30);
  static Color get inputBorder => outlineVariant.withValues(alpha: 0.50);
  static Color get inputFocusBorder => primaryContainer;
  static Color get inputFocusGlow => primaryContainer.withValues(alpha: 0.40);
  static Color get indigoGlow => primaryContainer.withValues(alpha: 0.40);
  static Color get bottomNavShadow => primaryContainer.withValues(alpha: 0.08);
  static Color get chartFillStart => primaryContainer.withValues(alpha: 0.30);
  static Color get chartPointGlow => primaryContainer.withValues(alpha: 0.80);
}

// =============================================================================
// APP SPACING
// All values are multiples of 8px, per the design system.
// =============================================================================
abstract final class AppSpacing {
  /// Base unit — 8px.
  static const double unit = 8.0;

  /// Mobile screen edge padding — 16px.
  static const double containerMobile = 16.0;

  /// Desktop screen edge padding — 40px.
  static const double containerDesktop = 40.0;

  /// Vertical gap between major card sections — 24px.
  static const double stackGap = 24.0;

  /// Grid gutter between cells (category cards etc.) — 20px.
  static const double gridGutter = 20.0;

  /// Minimum interactive touch target height — 44px.
  static const double touchTarget = 44.0;

  // Convenience
  static const double xs = 4.0;   // 0.5× unit
  static const double sm = 8.0;   // 1× unit
  static const double md = 16.0;  // 2× unit
  static const double lg = 24.0;  // 3× unit
  static const double xl = 32.0;  // 4× unit
  static const double xxl = 40.0; // 5× unit
}

// =============================================================================
// APP RADIUS
// Corner radius values from the Luminous Finance shape language.
// =============================================================================
abstract final class AppRadius {
  /// Tooltips, tags — 4px.
  static const double xsValue = 4.0;
  static const double smValue = 8.0;
  static const double mdValue = 12.0;
  static const double lgValue = 16.0;

  /// Input fields, standard buttons, nav items — 8px.
  static Radius sm = const Radius.circular(8.0);
  static BorderRadius smAll = BorderRadius.all(sm);

  /// Inline buttons (12px).
  static Radius md = const Radius.circular(12.0);
  static BorderRadius mdAll = BorderRadius.all(md);

  /// Standard cards, transaction containers — 16px.
  static Radius lg = const Radius.circular(16.0);
  static BorderRadius lgAll = BorderRadius.all(lg);

  /// Full pill — FAB, date picker, bottom nav active indicator.
  static Radius full = const Radius.circular(9999.0);
  static BorderRadius fullAll = BorderRadius.all(full);

  // Semantic aliases
  static BorderRadius card = lgAll;
  static BorderRadius button = smAll;
  static BorderRadius buttonLarge = mdAll;
  static BorderRadius input = smAll;
  static BorderRadius chip = mdAll;
  static BorderRadius pill = fullAll;
  static BorderRadius categoryIcon = smAll;
  static BorderRadius categoryIconCircle = fullAll;
}

// =============================================================================
// APP TEXT STYLES
// All type styles from the design system.
// Inter for all UI text; JetBrains Mono ONLY for currency/numeric data.
// =============================================================================
abstract final class AppTextStyles {
  // ---------------------------------------------------------------------------
  // Inter — UI text
  // ---------------------------------------------------------------------------

  /// 48/56, weight 700, tracking -0.02em.
  /// Used for: hero total spend amount, large balance figures.
  static TextStyle displayLg({Color? color}) => GoogleFonts.inter(
        fontSize: 48,
        fontWeight: FontWeight.w700,
        height: 56 / 48,
        letterSpacing: -0.96, // -0.02em * 48px
        color: color,
      );

  /// 32/40, weight 600, tracking -0.01em.
  /// Used for: desktop screen titles, "Create Account" heading.
  static TextStyle headlineLg({Color? color}) => GoogleFonts.inter(
        fontSize: 32,
        fontWeight: FontWeight.w600,
        height: 40 / 32,
        letterSpacing: -0.32, // -0.01em * 32px
        color: color,
      );

  /// 24/32, weight 600.
  /// Used for: mobile app bar titles, mobile H1.
  static TextStyle headlineLgMobile({Color? color}) => GoogleFonts.inter(
        fontSize: 24,
        fontWeight: FontWeight.w600,
        height: 32 / 24,
        color: color,
      );

  /// 20/28, weight 600.
  /// Used for: section headers, category card amounts, month card titles.
  static TextStyle titleLg({Color? color}) => GoogleFonts.inter(
        fontSize: 22,
        fontWeight: FontWeight.w600,
        height: 28 / 22,
        color: color,
      );

  static TextStyle titleMd({Color? color}) => GoogleFonts.inter(
        fontSize: 20,
        fontWeight: FontWeight.w600,
        height: 28 / 20,
        color: color,
      );

  static TextStyle titleSm({Color? color}) => GoogleFonts.inter(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        height: 24 / 16,
        color: color,
      );

  static TextStyle labelLg({Color? color}) => GoogleFonts.inter(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        height: 20 / 15,
        color: color,
      );

  /// 16/24, weight 400.
  /// Used for: transaction merchant names, input text, body copy.
  static TextStyle bodyLg({Color? color}) => GoogleFonts.inter(
        fontSize: 16,
        fontWeight: FontWeight.w400,
        height: 24 / 16,
        color: color,
      );

  /// 15/22, weight 500.
  /// Used for: prominent body items, buttons, speed dial labels.
  static TextStyle bodyMd({Color? color}) => GoogleFonts.inter(
        fontSize: 15,
        fontWeight: FontWeight.w500,
        height: 22 / 15,
        color: color,
      );

  /// 14/20, weight 400.
  /// Used for: transaction sub-labels, footnotes, footer links.
  static TextStyle bodySm({Color? color}) => GoogleFonts.inter(
        fontSize: 14,
        fontWeight: FontWeight.w400,
        height: 20 / 14,
        color: color,
      );

  /// 12/16, weight 400.
  /// Used for: captions, secondary timestamps, subtitles.
  static TextStyle bodyXs({Color? color}) => GoogleFonts.inter(
        fontSize: 12,
        fontWeight: FontWeight.w400,
        height: 16 / 12,
        color: color,
      );

  /// 12/16, weight 600, tracking +0.05em — ALWAYS UPPERCASE in the UI.
  /// Used for: section labels ("TOTAL SPENT", "CATEGORY"), nav tab labels,
  /// date group headers, some button text.
  static TextStyle labelCaps({Color? color}) => GoogleFonts.inter(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        height: 16 / 12,
        letterSpacing: 0.6, // 0.05em * 12px
        color: color,
      );

  // ---------------------------------------------------------------------------
  // JetBrains Mono — Financial / numeric data ONLY with Tabular Figures
  // ---------------------------------------------------------------------------

  /// 14/20, weight 500 with Tabular Figures.
  /// Used for: ALL currency strings (-$5.50, $2,450.80), transaction amounts,
  /// donut chart center total, budget progress figures, ledger row totals.
  static TextStyle dataMono({Color? color}) => GoogleFonts.jetBrainsMono(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        height: 20 / 14,
        color: color,
        fontFeatures: const [FontFeature.tabularFigures()],
      );

  static TextStyle dataMonoHeadline({Color? color}) => GoogleFonts.jetBrainsMono(
        fontSize: 18,
        fontWeight: FontWeight.w600,
        height: 24 / 18,
        color: color,
        fontFeatures: const [FontFeature.tabularFigures()],
      );

  /// 24/32, weight 600 with Tabular Figures for mid-size balances and headers.
  static TextStyle dataMonoLg({Color? color}) => GoogleFonts.jetBrainsMono(
        fontSize: 24,
        fontWeight: FontWeight.w600,
        height: 32 / 24,
        letterSpacing: -0.5,
        color: color,
        fontFeatures: const [FontFeature.tabularFigures()],
      );

  /// Larger data-mono variant for hero amounts with Tabular Figures.
  static TextStyle dataMonoHero({Color? color}) => GoogleFonts.jetBrainsMono(
        fontSize: 48,
        fontWeight: FontWeight.w700,
        height: 56 / 48,
        letterSpacing: -0.96,
        color: color,
        fontFeatures: const [FontFeature.tabularFigures()],
      );
}

// =============================================================================
// APP THEME
// Single factory that produces the app's ThemeData.
// Usage: MaterialApp(theme: AppTheme.buildTheme())
// =============================================================================
abstract final class AppTheme {
  static ThemeData buildTheme({
    Brightness brightness = Brightness.dark,
    bool isOled = false,
  }) {
    final AppColorsExtension colors = brightness == Brightness.light
        ? lightColors
        : (isOled ? oledDarkColors : darkColors);
    // ignore: prefer_const_constructors
    final colorScheme = ColorScheme(
      brightness: brightness,

      // Primary
      primary: colors.primary,
      onPrimary: colors.onPrimaryContainer,
      primaryContainer: colors.primaryContainer,
      onPrimaryContainer: colors.onPrimaryContainer,

      // Secondary (Teal — income / growth)
      secondary: colors.secondary,
      onSecondary: colors.onSecondary,
      secondaryContainer: colors.secondaryContainer,
      onSecondaryContainer: colors.onSecondaryContainer,

      // Tertiary (Purple — shopping / entertainment)
      tertiary: colors.tertiary,
      onTertiary: const Color(0xFF3C0091),
      tertiaryContainer: colors.tertiaryContainer,
      onTertiaryContainer: colors.onTertiaryContainer,

      // Error (Negative / expense semantic)
      error: colors.error,
      onError: colors.onError,
      errorContainer: colors.errorContainer,
      onErrorContainer: colors.onErrorContainer,

      // Surfaces
      surface: colors.surface,
      onSurface: colors.onSurface,
      surfaceContainerLowest: colors.surfaceContainerLowest,
      surfaceContainerLow: colors.surfaceContainerLow,
      surfaceContainer: colors.surfaceContainer,
      surfaceContainerHigh: colors.surfaceContainerHigh,
      surfaceContainerHighest: colors.surfaceContainerHighest,
      onSurfaceVariant: colors.onSurfaceVariant,

      // Outline
      outline: colors.outline,
      outlineVariant: colors.outlineVariant,

      // Inverse
      inverseSurface: colors.inverseSurface,
      onInverseSurface: colors.inverseOnSurface,
      inversePrimary: colors.inversePrimary,

      // Surface tint
      surfaceTint: colors.primary,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      extensions: [colors],
      scaffoldBackgroundColor: colors.background,

      // -----------------------------------------------------------------------
      // Typography
      // -----------------------------------------------------------------------
      textTheme: TextTheme(
        displayLarge: AppTextStyles.displayLg(color: colors.onSurface),
        headlineLarge: AppTextStyles.headlineLg(color: colors.onSurface),
        headlineMedium: AppTextStyles.headlineLgMobile(color: colors.onSurface),
        titleLarge: AppTextStyles.titleMd(color: colors.onSurface),
        bodyLarge: AppTextStyles.bodyLg(color: colors.onSurface),
        bodyMedium: AppTextStyles.bodySm(color: colors.onSurfaceVariant),
        labelSmall: AppTextStyles.labelCaps(color: colors.onSurfaceVariant),
        labelMedium: AppTextStyles.dataMono(color: colors.onSurface),
      ),

      // -----------------------------------------------------------------------
      // App Bar (glassmorphism blur handled per-screen)
      // -----------------------------------------------------------------------
      appBarTheme: AppBarTheme(
        backgroundColor: colors.background.withValues(alpha: 0.70),
        foregroundColor: colors.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        titleTextStyle: AppTextStyles.headlineLgMobile(color: colors.primary),
        iconTheme: IconThemeData(color: colors.onSurfaceVariant),
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
      ),

      // -----------------------------------------------------------------------
      // Card (16px radius, outline-variant/30 border, no shadow)
      // -----------------------------------------------------------------------
      cardTheme: CardThemeData(
        color: colors.surfaceContainer,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.card,
          side: BorderSide(color: colors.cardBorder, width: 1),
        ),
        margin: EdgeInsets.zero,
      ),

      // -----------------------------------------------------------------------
      // Elevated Button → Primary CTA (solid indigo fill, 8px radius)
      // -----------------------------------------------------------------------
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: colors.primaryContainer,
          foregroundColor: colors.onPrimaryContainer,
          elevation: 0,
          shadowColor: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: AppRadius.button),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: 12,
          ),
          minimumSize: const Size(0, AppSpacing.touchTarget),
          textStyle: AppTextStyles.labelLg(),
        ).copyWith(
          overlayColor: WidgetStateProperty.resolveWith<Color?>((states) {
            if (states.contains(WidgetState.pressed)) {
              return colors.onPrimaryContainer.withValues(alpha: 0.12);
            }
            if (states.contains(WidgetState.hovered)) {
              return colors.onPrimaryContainer.withValues(alpha: 0.08);
            }
            return null;
          }),
        ),
      ),

      // -----------------------------------------------------------------------
      // Filled Button → Full-width footer CTA (12px radius + glow)
      // -----------------------------------------------------------------------
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: colors.primaryContainer,
          foregroundColor: colors.onPrimaryContainer,
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: AppRadius.buttonLarge),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.md,
          ),
          minimumSize: const Size(double.infinity, AppSpacing.touchTarget),
          textStyle: AppTextStyles.labelLg(),
        ),
      ),

      // -----------------------------------------------------------------------
      // Outlined Button → Ghost / secondary CTA
      // -----------------------------------------------------------------------
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: colors.primary,
          side: BorderSide(color: colors.primary, width: 1),
          shape: RoundedRectangleBorder(borderRadius: AppRadius.button),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: 12,
          ),
          minimumSize: const Size(0, AppSpacing.touchTarget),
          textStyle: AppTextStyles.labelCaps(),
        ).copyWith(
          overlayColor: WidgetStateProperty.all(
            colors.primary.withValues(alpha: 0.10),
          ),
        ),
      ),

      // -----------------------------------------------------------------------
      // Text Button → Link-style
      // -----------------------------------------------------------------------
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: colors.primary,
          textStyle: AppTextStyles.labelCaps(),
          shape: RoundedRectangleBorder(borderRadius: AppRadius.button),
        ),
      ),

      // -----------------------------------------------------------------------
      // Input Decoration
      // Default: surfaceContainerLowest fill, outline-variant/50 border.
      // Focused: primary-container border + glow.
      // -----------------------------------------------------------------------
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.surfaceContainerLowest,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: 12,
        ),
        border: OutlineInputBorder(
          borderRadius: AppRadius.input,
          borderSide: BorderSide(color: colors.inputBorder, width: 1),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: AppRadius.input,
          borderSide: BorderSide(color: colors.inputBorder, width: 1),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: AppRadius.input,
          borderSide: BorderSide(color: colors.inputFocusBorder, width: 1),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: AppRadius.input,
          borderSide: BorderSide(color: colors.error, width: 1),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: AppRadius.input,
          borderSide: BorderSide(color: colors.error, width: 2),
        ),
        labelStyle: AppTextStyles.labelCaps(color: colors.onSurfaceVariant),
        hintStyle: AppTextStyles.bodyLg(
          color: colors.onSurfaceVariant.withValues(alpha: 0.50),
        ),
        prefixIconColor: colors.onSurfaceVariant,
        suffixIconColor: colors.onSurfaceVariant,
        floatingLabelStyle: AppTextStyles.labelCaps(color: colors.primary),
      ),

      // -----------------------------------------------------------------------
      // Bottom Navigation Bar
      // -----------------------------------------------------------------------
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: colors.surfaceContainerLow.withValues(alpha: 0.80),
        selectedItemColor: colors.onPrimaryContainer,
        unselectedItemColor: colors.outline,
        selectedLabelStyle: AppTextStyles.labelCaps(),
        unselectedLabelStyle: AppTextStyles.labelCaps(),
        showSelectedLabels: true,
        showUnselectedLabels: true,
        type: BottomNavigationBarType.fixed,
        elevation: 0,
      ),

      // -----------------------------------------------------------------------
      // Navigation Bar (Material 3 — used for bottom nav shell)
      // -----------------------------------------------------------------------
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: colors.surfaceContainerLow.withValues(alpha: 0.80),
        indicatorColor: colors.primaryContainer,
        iconTheme: WidgetStateProperty.resolveWith<IconThemeData>((states) {
          if (states.contains(WidgetState.selected)) {
            return IconThemeData(
              color: colors.onPrimaryContainer,
              size: 24,
            );
          }
          return IconThemeData(color: colors.outline, size: 24);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith<TextStyle>((states) {
          final base = AppTextStyles.labelCaps();
          if (states.contains(WidgetState.selected)) {
            return base.copyWith(color: colors.onPrimaryContainer);
          }
          return base.copyWith(color: colors.outline);
        }),
        indicatorShape: const StadiumBorder(),
        elevation: 0,
        shadowColor: colors.bottomNavShadow,
        surfaceTintColor: Colors.transparent,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      ),

      // -----------------------------------------------------------------------
      // Divider
      // -----------------------------------------------------------------------
      dividerTheme: DividerThemeData(
        color: colors.outlineVariant.withValues(alpha: 0.20),
        thickness: 1,
        space: 1,
      ),

      // -----------------------------------------------------------------------
      // Icon
      // -----------------------------------------------------------------------
      iconTheme: IconThemeData(
        color: colors.onSurfaceVariant,
        size: 24,
      ),

      // -----------------------------------------------------------------------
      // Chip (category filter chips)
      // -----------------------------------------------------------------------
      chipTheme: ChipThemeData(
        backgroundColor: colors.surfaceContainerHigh,
        selectedColor: colors.primaryContainer,
        labelStyle: AppTextStyles.bodySm(color: colors.onSurfaceVariant),
        secondaryLabelStyle:
            AppTextStyles.bodySm(color: colors.onPrimaryContainer),
        side: BorderSide(
          color: colors.outlineVariant.withValues(alpha: 0.30),
          width: 1,
        ),
        shape: RoundedRectangleBorder(borderRadius: AppRadius.chip),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.xs,
        ),
      ),

      // -----------------------------------------------------------------------
      // List Tile (transaction rows)
      // -----------------------------------------------------------------------
      listTileTheme: ListTileThemeData(
        selectedTileColor: colors.surfaceVariant.withValues(alpha: 0.30),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        minVerticalPadding: AppSpacing.sm,
        iconColor: colors.onSurfaceVariant,
        textColor: colors.onSurface,
        subtitleTextStyle:
            AppTextStyles.bodySm(color: colors.onSurfaceVariant),
        titleTextStyle: AppTextStyles.bodyLg(color: colors.onSurface),
        shape: const Border(
          bottom: BorderSide(
            color: Color(0x1A464555), // outlineVariant at 10%
            width: 1,
          ),
        ),
      ),

      // -----------------------------------------------------------------------
      // Floating Action Button
      // -----------------------------------------------------------------------
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: colors.primaryContainer,
        foregroundColor: colors.onPrimaryContainer,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: AppRadius.pill),
      ),

      // -----------------------------------------------------------------------
      // Dialog
      // -----------------------------------------------------------------------
      dialogTheme: DialogThemeData(
        backgroundColor: colors.surfaceContainerHigh,
        shape: RoundedRectangleBorder(borderRadius: AppRadius.card),
        titleTextStyle: AppTextStyles.titleMd(color: colors.onSurface),
        contentTextStyle:
            AppTextStyles.bodyLg(color: colors.onSurfaceVariant),
        elevation: 0,
      ),

      // -----------------------------------------------------------------------
      // Bottom Sheet
      // -----------------------------------------------------------------------
      // ignore: prefer_const_constructors
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colors.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.only(
            topLeft: AppRadius.lg,
            topRight: AppRadius.lg,
          ),
        ),
        elevation: 0,
        dragHandleColor: colors.outlineVariant,
      ),

      // -----------------------------------------------------------------------
      // Progress Indicator (budget bars)
      // -----------------------------------------------------------------------
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: colors.primaryContainer,
        linearTrackColor: colors.surfaceVariant,
        linearMinHeight: 8.0,
        circularTrackColor: colors.surfaceVariant,
      ),

      // -----------------------------------------------------------------------
      // Snack Bar
      // -----------------------------------------------------------------------
      snackBarTheme: SnackBarThemeData(
        backgroundColor: colors.surfaceContainerHighest,
        contentTextStyle: AppTextStyles.bodyLg(color: colors.onSurface),
        actionTextColor: colors.primary,
        shape: RoundedRectangleBorder(borderRadius: AppRadius.button),
        behavior: SnackBarBehavior.floating,
        elevation: 0,
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Box Shadow helpers (use in custom widgets — cannot live in ThemeData)
  // ---------------------------------------------------------------------------

  // Context-aware Box Shadow helpers (prefer these over static getters)
  // ---------------------------------------------------------------------------

  /// Theme-aware primary glow for primary CTA buttons and FABs.
  static List<BoxShadow> indigoGlowFor(AppColorsExtension colors) => [
        BoxShadow(
          color: colors.indigoGlow,
          blurRadius: 14,
          offset: const Offset(0, 4),
        ),
      ];

  /// Theme-aware chart data-point radial glow.
  static List<BoxShadow> chartPointShadowFor(AppColorsExtension colors) => [
        BoxShadow(
          color: colors.chartPointGlow,
          blurRadius: 8,
        ),
      ];

  /// Theme-aware bottom nav top shadow.
  static List<BoxShadow> bottomNavShadowFor(AppColorsExtension colors) => [
        BoxShadow(
          color: colors.bottomNavShadow,
          blurRadius: 12,
          offset: const Offset(0, -4),
        ),
      ];

  /// Theme-aware card drop shadow (softer in light mode).
  static List<BoxShadow> cardShadowFor(AppColorsExtension colors) {
    final isLight = colors.background.computeLuminance() > 0.5;
    return [
      BoxShadow(
        color: Colors.black.withValues(alpha: isLight ? 0.08 : 0.40),
        blurRadius: isLight ? 20 : 32,
        offset: const Offset(0, 8),
      ),
    ];
  }

  /// Theme-aware auth card shadow.
  static List<BoxShadow> authCardShadowFor(AppColorsExtension colors) {
    final isLight = colors.background.computeLuminance() > 0.5;
    return [
      BoxShadow(
        color: Colors.black.withValues(alpha: isLight ? 0.10 : 0.50),
        blurRadius: isLight ? 24 : 32,
        offset: const Offset(0, 8),
      ),
    ];
  }

  // Legacy static shadow getters (kept until Phase 2 migrates all call sites).
  static List<BoxShadow> get indigoGlowShadow => [
        BoxShadow(
          color: AppColors.indigoGlow,
          blurRadius: 14,
          offset: const Offset(0, 4),
        ),
      ];

  /// Chart data-point radial glow.
  static List<BoxShadow> get chartPointShadow => [
        BoxShadow(
          color: AppColors.chartPointGlow,
          blurRadius: 8,
        ),
      ];

  /// Bottom nav top shadow (subtle indigo).
  static List<BoxShadow> get bottomNavShadow => [
        BoxShadow(
          color: AppColors.bottomNavShadow,
          blurRadius: 12,
          offset: const Offset(0, -4),
        ),
      ];

  /// Standard card drop shadow.
  static List<BoxShadow> get cardShadow => [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.40),
          blurRadius: 32,
          offset: const Offset(0, 8),
        ),
      ];

  /// Auth card deep shadow.
  static List<BoxShadow> get authCardShadow => [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.50),
          blurRadius: 32,
          offset: const Offset(0, 8),
        ),
      ];
}
