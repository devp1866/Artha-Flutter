import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

// =============================================================================
// APP COLORS
// All hex values sourced directly from the Luminous Finance Stitch design tokens.
// =============================================================================
abstract final class AppColors {
  // ---------------------------------------------------------------------------
  // Background / Surface Tonal Layers (darkest → brightest)
  // ---------------------------------------------------------------------------

  /// Deepest layer — app scaffold background. #13121b
  static const Color background = Color(0xFF13121B);

  /// Alias: same as background. #13121b
  static const Color surface = Color(0xFF13121B);

  /// Dimmest inset — input field fill. #0e0d16
  static const Color surfaceContainerLowest = Color(0xFF0E0D16);

  /// Auth card, bottom nav bar background. #1b1b24
  static const Color surfaceContainerLow = Color(0xFF1B1B24);

  /// Standard cards, transaction list container. #1f1f28
  static const Color surfaceContainer = Color(0xFF1F1F28);

  /// Card section headers, sidebar, elevated surfaces. #2a2933
  static const Color surfaceContainerHigh = Color(0xFF2A2933);

  /// Progress bar tracks, dividers, surface-variant. #35343e
  static const Color surfaceContainerHighest = Color(0xFF35343E);

  /// Alias for surface-variant. #35343e
  static const Color surfaceVariant = Color(0xFF35343E);

  /// Sidebar nav item hover. #393842
  static const Color surfaceBright = Color(0xFF393842);

  // ---------------------------------------------------------------------------
  // Brand — Primary (Indigo)
  // ---------------------------------------------------------------------------

  /// Text-level primary: app bar titles, link text, icon tints. #c3c0ff
  static const Color primary = Color(0xFFC3C0FF);

  /// Solid-fill primary: CTA buttons, FAB, bottom nav active pill,
  /// chart line, progress bar fill. #4f46e5
  static const Color primaryContainer = Color(0xFF4F46E5);

  /// Text/icon on primaryContainer surfaces. #dad7ff
  static const Color onPrimaryContainer = Color(0xFFDAD7FF);

  /// Lighter primary for floating labels. #e2dfff
  static const Color primaryFixed = Color(0xFFE2DFFF);

  /// Dimmed primary fixed. #c3c0ff (same as primary in dark mode)
  static const Color primaryFixedDim = Color(0xFFC3C0FF);

  /// Used for inverse/light-mode primary. #4d44e3
  static const Color inversePrimary = Color(0xFF4D44E3);

  // ---------------------------------------------------------------------------
  // Brand — Secondary (Teal) — also the POSITIVE/INCOME semantic color
  // ---------------------------------------------------------------------------

  /// Teal text/icon: income amounts, savings, growth indicators. #6bd8cb
  static const Color secondary = Color(0xFF6BD8CB);

  /// Teal container: success icon rings, category icon backgrounds. #29a195
  static const Color secondaryContainer = Color(0xFF29A195);

  /// Text on secondary: dark teal. #003732
  static const Color onSecondary = Color(0xFF003732);

  /// Text on secondaryContainer. #00302b
  static const Color onSecondaryContainer = Color(0xFF00302B);

  // ---------------------------------------------------------------------------
  // Brand — Tertiary (Purple) — shopping / entertainment category color
  // ---------------------------------------------------------------------------

  /// Purple text/icon: shopping category. #d0bcff
  static const Color tertiary = Color(0xFFD0BCFF);

  /// Purple container: active sidebar nav item. #6f3dd9
  static const Color tertiaryContainer = Color(0xFF6F3DD9);

  /// Text on tertiaryContainer. #e3d5ff
  static const Color onTertiaryContainer = Color(0xFFE3D5FF);

  // ---------------------------------------------------------------------------
  // Semantic — Error / Negative amounts
  // ---------------------------------------------------------------------------

  /// Negative amounts, spending trend up indicator, error icon tints.
  /// Dark-mode optimised warm salmon. #ffb4ab
  static const Color error = Color(0xFFFFB4AB);

  /// Error container background. #93000a
  static const Color errorContainer = Color(0xFF93000A);

  /// Text on error surfaces. #690005
  static const Color onError = Color(0xFF690005);

  /// Text on errorContainer. #ffdad6
  static const Color onErrorContainer = Color(0xFFFFDAD6);

  // ---------------------------------------------------------------------------
  // On-Surface / Text hierarchy
  // ---------------------------------------------------------------------------

  /// Primary text: merchant names, headings, input text. #e4e1ee
  static const Color onSurface = Color(0xFFE4E1EE);

  /// Alias. #e4e1ee
  static const Color onBackground = Color(0xFFE4E1EE);

  /// Secondary text: subtitles, labels, placeholders. #c7c4d8
  static const Color onSurfaceVariant = Color(0xFFC7C4D8);

  /// Inverse surface (light). #e4e1ee
  static const Color inverseSurface = Color(0xFFE4E1EE);

  /// Text on inverse surface. #302f39
  static const Color inverseOnSurface = Color(0xFF302F39);

  // ---------------------------------------------------------------------------
  // Outline / Borders
  // ---------------------------------------------------------------------------

  /// Tertiary text, inactive nav icons. #918fa1
  static const Color outline = Color(0xFF918FA1);

  /// Card/input borders (used at reduced opacity). #464555
  static const Color outlineVariant = Color(0xFF464555);

  // ---------------------------------------------------------------------------
  // Convenience semantic aliases (use these in widgets for clarity)
  // ---------------------------------------------------------------------------

  /// Income / positive amounts → secondary teal.
  static const Color income = secondary;

  /// Expense / negative amounts → error salmon.
  static const Color expense = error;

  /// Safe zone / budget ok indicator → secondary teal.
  static const Color safeZone = secondary;

  // ---------------------------------------------------------------------------
  // Opacity helpers — commonly used in the design
  // ---------------------------------------------------------------------------

  /// Card border: outlineVariant at 30%.
  static Color get cardBorder => outlineVariant.withValues(alpha: 0.30);

  /// Input border: outlineVariant at 50%.
  static Color get inputBorder => outlineVariant.withValues(alpha: 0.50);

  /// Input focus border: primary-container (full opacity).
  static Color get inputFocusBorder => primaryContainer;

  /// Input focus glow.
  static Color get inputFocusGlow => primaryContainer.withValues(alpha: 0.40);

  /// FAB / button indigo glow shadow.
  static Color get indigoGlow => primaryContainer.withValues(alpha: 0.40);

  /// Bottom nav indigo shadow.
  static Color get bottomNavShadow => primaryContainer.withValues(alpha: 0.08);

  /// Chart area-fill start.
  static Color get chartFillStart => primaryContainer.withValues(alpha: 0.30);

  /// Chart data-point glow.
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

  /// Input fields, standard buttons, nav items — 8px.
  static const Radius sm = Radius.circular(8.0);
  static const BorderRadius smAll = BorderRadius.all(sm);

  /// Inline buttons (12px).
  static const Radius md = Radius.circular(12.0);
  static const BorderRadius mdAll = BorderRadius.all(md);

  /// Standard cards, transaction containers — 16px.
  static const Radius lg = Radius.circular(16.0);
  static const BorderRadius lgAll = BorderRadius.all(lg);

  /// Full pill — FAB, date picker, bottom nav active indicator.
  static const Radius full = Radius.circular(9999.0);
  static const BorderRadius fullAll = BorderRadius.all(full);

  // Semantic aliases
  static const BorderRadius card = lgAll;
  static const BorderRadius button = smAll;
  static const BorderRadius buttonLarge = mdAll;
  static const BorderRadius input = smAll;
  static const BorderRadius chip = mdAll;
  static const BorderRadius pill = fullAll;
  static const BorderRadius categoryIcon = smAll;
  static const BorderRadius categoryIconCircle = fullAll;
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
  static TextStyle titleMd({Color? color}) => GoogleFonts.inter(
        fontSize: 20,
        fontWeight: FontWeight.w600,
        height: 28 / 20,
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

  /// 14/20, weight 400.
  /// Used for: transaction sub-labels, footnotes, footer links.
  static TextStyle bodySm({Color? color}) => GoogleFonts.inter(
        fontSize: 14,
        fontWeight: FontWeight.w400,
        height: 20 / 14,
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
  // JetBrains Mono — Financial / numeric data ONLY
  // ---------------------------------------------------------------------------

  /// 14/20, weight 500.
  /// Used for: ALL currency strings (-$5.50, $2,450.80), transaction amounts,
  /// donut chart center total, budget progress figures, ledger row totals.
  static TextStyle dataMono({Color? color}) => GoogleFonts.jetBrainsMono(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        height: 20 / 14,
        color: color,
      );

  /// Larger data-mono variant for hero amounts.
  static TextStyle dataMonoHero({Color? color}) => GoogleFonts.jetBrainsMono(
        fontSize: 48,
        fontWeight: FontWeight.w700,
        height: 56 / 48,
        letterSpacing: -0.96,
        color: color,
      );
}

// =============================================================================
// APP THEME
// Single factory that produces the app's ThemeData.
// Usage: MaterialApp(theme: AppTheme.buildTheme())
// =============================================================================
abstract final class AppTheme {
  static ThemeData buildTheme() {
    // ignore: prefer_const_constructors
    final colorScheme = ColorScheme(
      brightness: Brightness.dark,

      // Primary
      primary: AppColors.primary,
      onPrimary: AppColors.onPrimaryContainer,
      primaryContainer: AppColors.primaryContainer,
      onPrimaryContainer: AppColors.onPrimaryContainer,

      // Secondary (Teal — income / growth)
      secondary: AppColors.secondary,
      onSecondary: AppColors.onSecondary,
      secondaryContainer: AppColors.secondaryContainer,
      onSecondaryContainer: AppColors.onSecondaryContainer,

      // Tertiary (Purple — shopping / entertainment)
      tertiary: AppColors.tertiary,
      onTertiary: const Color(0xFF3C0091),
      tertiaryContainer: AppColors.tertiaryContainer,
      onTertiaryContainer: AppColors.onTertiaryContainer,

      // Error (Negative / expense semantic)
      error: AppColors.error,
      onError: AppColors.onError,
      errorContainer: AppColors.errorContainer,
      onErrorContainer: AppColors.onErrorContainer,

      // Surfaces
      surface: AppColors.surface,
      onSurface: AppColors.onSurface,
      surfaceContainerLowest: AppColors.surfaceContainerLowest,
      surfaceContainerLow: AppColors.surfaceContainerLow,
      surfaceContainer: AppColors.surfaceContainer,
      surfaceContainerHigh: AppColors.surfaceContainerHigh,
      surfaceContainerHighest: AppColors.surfaceContainerHighest,
      onSurfaceVariant: AppColors.onSurfaceVariant,

      // Outline
      outline: AppColors.outline,
      outlineVariant: AppColors.outlineVariant,

      // Inverse
      inverseSurface: AppColors.inverseSurface,
      onInverseSurface: AppColors.inverseOnSurface,
      inversePrimary: AppColors.inversePrimary,

      // Surface tint
      surfaceTint: AppColors.primary,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: AppColors.background,

      // -----------------------------------------------------------------------
      // Typography
      // -----------------------------------------------------------------------
      textTheme: TextTheme(
        displayLarge: AppTextStyles.displayLg(color: AppColors.onSurface),
        headlineLarge: AppTextStyles.headlineLg(color: AppColors.onSurface),
        headlineMedium: AppTextStyles.headlineLgMobile(color: AppColors.onSurface),
        titleLarge: AppTextStyles.titleMd(color: AppColors.onSurface),
        bodyLarge: AppTextStyles.bodyLg(color: AppColors.onSurface),
        bodyMedium: AppTextStyles.bodySm(color: AppColors.onSurfaceVariant),
        labelSmall: AppTextStyles.labelCaps(color: AppColors.onSurfaceVariant),
        labelMedium: AppTextStyles.dataMono(color: AppColors.onSurface),
      ),

      // -----------------------------------------------------------------------
      // App Bar (glassmorphism blur handled per-screen)
      // -----------------------------------------------------------------------
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.background.withValues(alpha: 0.70),
        foregroundColor: AppColors.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        titleTextStyle: AppTextStyles.headlineLgMobile(color: AppColors.primary),
        iconTheme: const IconThemeData(color: AppColors.onSurfaceVariant),
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
      ),

      // -----------------------------------------------------------------------
      // Card (16px radius, outline-variant/30 border, no shadow)
      // -----------------------------------------------------------------------
      cardTheme: CardThemeData(
        color: AppColors.surfaceContainer,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.card,
          side: BorderSide(color: AppColors.cardBorder, width: 1),
        ),
        margin: EdgeInsets.zero,
      ),

      // -----------------------------------------------------------------------
      // Elevated Button → Primary CTA (solid indigo fill, 8px radius)
      // -----------------------------------------------------------------------
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primaryContainer,
          foregroundColor: AppColors.onPrimaryContainer,
          elevation: 0,
          shadowColor: Colors.transparent,
          shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: 12,
          ),
          minimumSize: const Size(0, AppSpacing.touchTarget),
          textStyle: AppTextStyles.titleMd(),
        ).copyWith(
          overlayColor: WidgetStateProperty.resolveWith<Color?>((states) {
            if (states.contains(WidgetState.pressed)) {
              return AppColors.onPrimaryContainer.withValues(alpha: 0.12);
            }
            if (states.contains(WidgetState.hovered)) {
              return AppColors.onPrimaryContainer.withValues(alpha: 0.08);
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
          backgroundColor: AppColors.primaryContainer,
          foregroundColor: AppColors.onPrimaryContainer,
          elevation: 0,
          shape: const RoundedRectangleBorder(borderRadius: AppRadius.buttonLarge),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.md,
          ),
          minimumSize: const Size(double.infinity, AppSpacing.touchTarget),
          textStyle: AppTextStyles.titleMd(),
        ),
      ),

      // -----------------------------------------------------------------------
      // Outlined Button → Ghost / secondary CTA
      // -----------------------------------------------------------------------
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.primary,
          side: const BorderSide(color: AppColors.primary, width: 1),
          shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: 12,
          ),
          minimumSize: const Size(0, AppSpacing.touchTarget),
          textStyle: AppTextStyles.labelCaps(),
        ).copyWith(
          overlayColor: WidgetStateProperty.all(
            AppColors.primary.withValues(alpha: 0.10),
          ),
        ),
      ),

      // -----------------------------------------------------------------------
      // Text Button → Link-style
      // -----------------------------------------------------------------------
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.primary,
          textStyle: AppTextStyles.labelCaps(),
          shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
        ),
      ),

      // -----------------------------------------------------------------------
      // Input Decoration
      // Default: surfaceContainerLowest fill, outline-variant/50 border.
      // Focused: primary-container border + glow.
      // -----------------------------------------------------------------------
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surfaceContainerLowest,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: 12,
        ),
        border: OutlineInputBorder(
          borderRadius: AppRadius.input,
          borderSide: BorderSide(color: AppColors.inputBorder, width: 1),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: AppRadius.input,
          borderSide: BorderSide(color: AppColors.inputBorder, width: 1),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: AppRadius.input,
          borderSide: BorderSide(color: AppColors.inputFocusBorder, width: 1),
        ),
        errorBorder: const OutlineInputBorder(
          borderRadius: AppRadius.input,
          borderSide: BorderSide(color: AppColors.error, width: 1),
        ),
        focusedErrorBorder: const OutlineInputBorder(
          borderRadius: AppRadius.input,
          borderSide: BorderSide(color: AppColors.error, width: 2),
        ),
        labelStyle: AppTextStyles.labelCaps(color: AppColors.onSurfaceVariant),
        hintStyle: AppTextStyles.bodyLg(
          color: AppColors.onSurfaceVariant.withValues(alpha: 0.50),
        ),
        prefixIconColor: AppColors.onSurfaceVariant,
        suffixIconColor: AppColors.onSurfaceVariant,
        floatingLabelStyle: AppTextStyles.labelCaps(color: AppColors.primary),
      ),

      // -----------------------------------------------------------------------
      // Bottom Navigation Bar
      // -----------------------------------------------------------------------
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: AppColors.surfaceContainerLow.withValues(alpha: 0.80),
        selectedItemColor: AppColors.onPrimaryContainer,
        unselectedItemColor: AppColors.outline,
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
        backgroundColor: AppColors.surfaceContainerLow.withValues(alpha: 0.80),
        indicatorColor: AppColors.primaryContainer,
        iconTheme: WidgetStateProperty.resolveWith<IconThemeData>((states) {
          if (states.contains(WidgetState.selected)) {
            return const IconThemeData(
              color: AppColors.onPrimaryContainer,
              size: 24,
            );
          }
          return const IconThemeData(color: AppColors.outline, size: 24);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith<TextStyle>((states) {
          final base = AppTextStyles.labelCaps();
          if (states.contains(WidgetState.selected)) {
            return base.copyWith(color: AppColors.onPrimaryContainer);
          }
          return base.copyWith(color: AppColors.outline);
        }),
        indicatorShape: const StadiumBorder(),
        elevation: 0,
        shadowColor: AppColors.bottomNavShadow,
        surfaceTintColor: Colors.transparent,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      ),

      // -----------------------------------------------------------------------
      // Divider
      // -----------------------------------------------------------------------
      dividerTheme: DividerThemeData(
        color: AppColors.outlineVariant.withValues(alpha: 0.20),
        thickness: 1,
        space: 1,
      ),

      // -----------------------------------------------------------------------
      // Icon
      // -----------------------------------------------------------------------
      iconTheme: const IconThemeData(
        color: AppColors.onSurfaceVariant,
        size: 24,
      ),

      // -----------------------------------------------------------------------
      // Chip (category filter chips)
      // -----------------------------------------------------------------------
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.surfaceContainerHigh,
        selectedColor: AppColors.primaryContainer,
        labelStyle: AppTextStyles.bodySm(color: AppColors.onSurfaceVariant),
        secondaryLabelStyle:
            AppTextStyles.bodySm(color: AppColors.onPrimaryContainer),
        side: BorderSide(
          color: AppColors.outlineVariant.withValues(alpha: 0.30),
          width: 1,
        ),
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.chip),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.xs,
        ),
      ),

      // -----------------------------------------------------------------------
      // List Tile (transaction rows)
      // -----------------------------------------------------------------------
      listTileTheme: ListTileThemeData(
        tileColor: Colors.transparent,
        selectedTileColor: AppColors.surfaceVariant.withValues(alpha: 0.30),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        minVerticalPadding: AppSpacing.sm,
        iconColor: AppColors.onSurfaceVariant,
        textColor: AppColors.onSurface,
        subtitleTextStyle:
            AppTextStyles.bodySm(color: AppColors.onSurfaceVariant),
        titleTextStyle: AppTextStyles.bodyLg(color: AppColors.onSurface),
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
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: AppColors.primaryContainer,
        foregroundColor: Colors.white,
        elevation: 0,
        shape: CircleBorder(),
      ),

      // -----------------------------------------------------------------------
      // Dialog
      // -----------------------------------------------------------------------
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.surfaceContainerHigh,
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.card),
        titleTextStyle: AppTextStyles.titleMd(color: AppColors.onSurface),
        contentTextStyle:
            AppTextStyles.bodyLg(color: AppColors.onSurfaceVariant),
        elevation: 0,
      ),

      // -----------------------------------------------------------------------
      // Bottom Sheet
      // -----------------------------------------------------------------------
      // ignore: prefer_const_constructors
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: AppColors.surfaceContainerLow,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.only(
            topLeft: AppRadius.lg,
            topRight: AppRadius.lg,
          ),
        ),
        elevation: 0,
        dragHandleColor: AppColors.outlineVariant,
      ),

      // -----------------------------------------------------------------------
      // Progress Indicator (budget bars)
      // -----------------------------------------------------------------------
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: AppColors.primaryContainer,
        linearTrackColor: AppColors.surfaceVariant,
        linearMinHeight: 8.0,
        circularTrackColor: AppColors.surfaceVariant,
      ),

      // -----------------------------------------------------------------------
      // Snack Bar
      // -----------------------------------------------------------------------
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.surfaceContainerHighest,
        contentTextStyle: AppTextStyles.bodyLg(color: AppColors.onSurface),
        actionTextColor: AppColors.primary,
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
        behavior: SnackBarBehavior.floating,
        elevation: 0,
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Box Shadow helpers (use in custom widgets — cannot live in ThemeData)
  // ---------------------------------------------------------------------------

  /// Indigo glow — primary CTA buttons and FAB.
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
