import 'package:flutter/foundation.dart'
    show LicenseEntry, LicenseEntryWithLineBreaks, LicenseRegistry;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:google_fonts/google_fonts.dart';
import 'package:learning_pwa/config/brand_config.dart';
import 'package:learning_pwa/theme/contrast.dart';
import 'package:learning_pwa/theme/design_tokens.dart';
import 'package:learning_pwa/theme/semantic_colors.dart';
import 'package:learning_pwa/theme/reading_path_colors.dart';

class AppTheme {
  // ============== DARK THEME COLORS ==============
  static const Color _darkSurface = Color(0xFF0D0E12);           // Deeper base
  static const Color _darkSurfaceContainer = Color(0xFF1A1C24);   // Card backgrounds
  static const Color _darkSurfaceContainerHigh = Color(0xFF232530); // Elevated elements
  static const Color _darkPrimary = Color(0xFF4FC3F7);            // Brighter cyan
  static const Color _darkTertiary = Color(0xFFFFB74D);           // Warm accent
  static const Color _darkCardBorder = Color(0xFF2A2D38);         // Decorative card borders
  // Control boundaries (inputs, outlined buttons) need 3:1 on every dark
  // surface (WCAG 1.4.11); see docs/ui/accessibility/contrast-audit.md.
  static const Color _darkOutline = Color(0xFF7A7E8C);
  
  /// Primary is used for button labels, links and white-on-primary fills.
  /// Brand colors below 4.5:1 against light cards (and so against white and
  /// the page background) are darkened just enough to pass.
  static Color accessibleLightPrimary(Color brand) {
    final seeded = ColorScheme.fromSeed(
      seedColor: brand,
      brightness: Brightness.light,
    );
    return ensureContrast(brand, seeded.surfaceContainerLow, 4.5);
  }

  static ThemeData lightTheme([Color? primary, Color? secondary]) {
    final effectivePrimary =
        accessibleLightPrimary(primary ?? BrandConfig.primaryColor);
    final effectiveSecondary = secondary ?? BrandConfig.secondaryColor;
    final colorScheme = ColorScheme.fromSeed(
      seedColor: primary ?? BrandConfig.primaryColor,
      brightness: Brightness.light,
      primary: effectivePrimary,
      secondary: effectiveSecondary,
    );
    
    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      extensions: const <ThemeExtension<dynamic>>[
        SemanticColors.light,
        ReadingPathColors.light,
      ],
      textTheme: _buildTextTheme(ThemeData.light().textTheme),
      appBarTheme: const AppBarTheme(
        centerTitle: false,
        elevation: 0,
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DesignTokens.radiusLg),
          side: BorderSide(color: Colors.grey.shade200),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          elevation: 0,
          padding: const EdgeInsets.symmetric(
            horizontal: DesignTokens.space5,
            vertical: DesignTokens.space3,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(DesignTokens.radiusMd),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.grey.withValues(alpha: 0.08),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(DesignTokens.radiusMd),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(DesignTokens.radiusMd),
          borderSide: BorderSide(color: colorScheme.outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(DesignTokens.radiusMd),
          borderSide: BorderSide(color: colorScheme.primary, width: 2),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: DesignTokens.space4,
          vertical: DesignTokens.space4,
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: colorScheme.surfaceContainerHigh,
        selectedColor: colorScheme.primaryContainer,
        labelStyle: TextStyle(
          fontSize: 13,
          color: colorScheme.onSurface,
        ),
        secondaryLabelStyle: TextStyle(
          fontSize: 13,
          color: colorScheme.onPrimaryContainer,
        ),
        side: BorderSide(color: colorScheme.outlineVariant),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DesignTokens.radiusSm),
        ),
      ),
    );
  }

  static ThemeData darkTheme([Color? primary, Color? secondary]) {
    final effectivePrimary = primary ?? BrandConfig.darkPrimaryColor;
    final effectiveSecondary = secondary ?? BrandConfig.darkSecondaryColor;
    final colorScheme = ColorScheme.fromSeed(
      seedColor: effectivePrimary,
      brightness: Brightness.dark,
      surface: _darkSurface,
      surfaceContainerLowest: _darkSurface,
      surfaceContainerLow: _darkSurfaceContainer,
      surfaceContainer: _darkSurfaceContainer,
      surfaceContainerHigh: _darkSurfaceContainerHigh,
      surfaceContainerHighest: _darkSurfaceContainerHigh,
      primary: effectivePrimary,
      secondary: effectiveSecondary,
      tertiary: _darkTertiary,
      onPrimary: Colors.black,
      onSecondary: Colors.black,
      onTertiary: Colors.black,
      onSurface: Colors.white,
      onSurfaceVariant: Colors.white70,
      outline: _darkOutline,
      outlineVariant: const Color(0xFF3A3D48),
    );
    
    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      extensions: const <ThemeExtension<dynamic>>[
        SemanticColors.dark,
        ReadingPathColors.dark,
      ],
      scaffoldBackgroundColor: _darkSurface,
      textTheme: _buildTextTheme(ThemeData.dark().textTheme),
      appBarTheme: AppBarTheme(
        centerTitle: false,
        elevation: 0,
        backgroundColor: _darkSurface,
        surfaceTintColor: Colors.transparent,
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: _darkSurfaceContainer,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DesignTokens.radiusLg),
          side: const BorderSide(color: _darkCardBorder, width: 1),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          elevation: 0,
          backgroundColor: _darkPrimary,
          foregroundColor: Colors.black,
          padding: const EdgeInsets.symmetric(
            horizontal: DesignTokens.space5,
            vertical: DesignTokens.space3,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(DesignTokens.radiusMd),
          ),
        ),
      ),
      // No colours here on purpose: this theme also styles FilledButton.tonal.
      // Material's defaults give filled buttons primary/onPrimary (the accent,
      // as docs/ui/visual/colors.md requires) and tonal buttons
      // secondaryContainer/onSecondaryContainer. A grey override here made
      // the main button on Learn look disabled.
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          padding: const EdgeInsets.symmetric(
            horizontal: DesignTokens.space5,
            vertical: DesignTokens.space3,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(DesignTokens.radiusMd),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: _darkPrimary,
          side: const BorderSide(color: _darkPrimary),
          padding: const EdgeInsets.symmetric(
            horizontal: DesignTokens.space5,
            vertical: DesignTokens.space3,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(DesignTokens.radiusMd),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: _darkSurfaceContainerHigh,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(DesignTokens.radiusMd),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(DesignTokens.radiusMd),
          borderSide: const BorderSide(color: _darkOutline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(DesignTokens.radiusMd),
          borderSide: const BorderSide(color: _darkPrimary, width: 2),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: DesignTokens.space4,
          vertical: DesignTokens.space4,
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: _darkCardBorder,
        thickness: 1,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: _darkSurfaceContainerHigh,
        selectedColor: _darkPrimary,
        labelStyle: TextStyle(
          fontSize: 13,
          color: colorScheme.onSurface,
        ),
        secondaryLabelStyle: TextStyle(
          fontSize: 13,
          color: colorScheme.onPrimary,
        ),
        side: const BorderSide(color: _darkCardBorder),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DesignTokens.radiusSm),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: _darkSurfaceContainerHigh,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DesignTokens.radiusMd),
          side: const BorderSide(color: _darkCardBorder),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: _darkSurfaceContainer,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DesignTokens.radiusLg),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: _darkSurfaceContainerHigh,
        contentTextStyle: const TextStyle(color: Colors.white),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DesignTokens.radiusSm),
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
  
  /// Widget tests that need the real theme colours (for example the
  /// accessibility guideline checks) set this to false: the web fonts
  /// cannot be fetched in tests, and font family does not change contrast.
  @visibleForTesting
  static bool useWebFonts = true;

  /// Starts loading the theme's Inter (400/500/600) and Poppins (400/600).
  ///
  /// The files are bundled under `assets/fonts/` (Latin + Greek subsets),
  /// so `google_fonts` loads them from the app's own origin instead of
  /// fonts.gstatic.com. Never throws and never waits more than 3 s: a slow or
  /// failed load only means the first frame uses the fallback font.
  static Future<void> preloadFonts() async {
    // Every family/weight the app requests is bundled under assets/fonts
    // (guarded by test/theme/bundled_fonts_test.dart), so the app never
    // contacts Google's font servers.
    GoogleFonts.config.allowRuntimeFetching = false;
    if (!useWebFonts) return;
    LicenseRegistry.addLicense(_bundledFontLicenses);
    try {
      GoogleFonts.inter();
      GoogleFonts.inter(fontWeight: FontWeight.w500);
      GoogleFonts.inter(fontWeight: FontWeight.w600);
      GoogleFonts.poppins();
      GoogleFonts.poppins(fontWeight: FontWeight.w600);
      await GoogleFonts.pendingFonts()
          .timeout(const Duration(seconds: 3), onTimeout: () => const []);
    } catch (error) {
      debugPrint('Theme fonts not preloaded: $error');
    }
  }

  static Stream<LicenseEntry> _bundledFontLicenses() async* {
    for (final (family, path) in const [
      ('Inter', 'assets/fonts/inter/OFL.txt'),
      ('Poppins', 'assets/fonts/poppins/OFL.txt'),
      ('Outfit', 'assets/fonts/outfit/OFL.txt'),
      ('JetBrains Mono', 'assets/fonts/jetbrains_mono/OFL.txt'),
      ('Roboto Mono', 'assets/fonts/roboto_mono/LICENSE.txt'),
    ]) {
      yield LicenseEntryWithLineBreaks(
        ['$family font'],
        await rootBundle.loadString(path),
      );
    }
  }

  /// Build a refined text theme with better hierarchy
  static TextTheme _buildTextTheme(TextTheme base) {
    if (!useWebFonts) return base;
    return GoogleFonts.interTextTheme(base).copyWith(
      displayLarge: GoogleFonts.poppins(
        fontSize: 57,
        fontWeight: FontWeight.w400,
        letterSpacing: -0.25,
      ),
      displayMedium: GoogleFonts.poppins(
        fontSize: 45,
        fontWeight: FontWeight.w400,
      ),
      displaySmall: GoogleFonts.poppins(
        fontSize: 36,
        fontWeight: FontWeight.w400,
      ),
      headlineLarge: GoogleFonts.poppins(
        fontSize: 32,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.5,
      ),
      headlineMedium: GoogleFonts.poppins(
        fontSize: 28,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.3,
      ),
      headlineSmall: GoogleFonts.poppins(
        fontSize: 24,
        fontWeight: FontWeight.w600,
      ),
      titleLarge: GoogleFonts.inter(
        fontSize: 22,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
      ),
      titleMedium: GoogleFonts.inter(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.1,
      ),
      titleSmall: GoogleFonts.inter(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.1,
      ),
      bodyLarge: GoogleFonts.inter(
        fontSize: 16,
        fontWeight: FontWeight.w400,
        height: 1.5,
      ),
      bodyMedium: GoogleFonts.inter(
        fontSize: 14,
        fontWeight: FontWeight.w400,
        height: 1.5,
      ),
      bodySmall: GoogleFonts.inter(
        fontSize: 12,
        fontWeight: FontWeight.w400,
        height: 1.4,
      ),
      labelLarge: GoogleFonts.inter(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        letterSpacing: 0.1,
      ),
      labelMedium: GoogleFonts.inter(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        letterSpacing: 0.5,
      ),
      labelSmall: GoogleFonts.inter(
        fontSize: 11,
        fontWeight: FontWeight.w500,
        letterSpacing: 0.5,
      ),
    );
  }

  // ============== LEGACY CONSTANTS (use DesignTokens instead) ==============
  @Deprecated('Use DesignTokens.space1 instead')
  static const double spacing4 = 4;
  @Deprecated('Use DesignTokens.space2 instead')
  static const double spacing8 = 8;
  @Deprecated('Use DesignTokens.space3 instead')
  static const double spacing12 = 12;
  @Deprecated('Use DesignTokens.space4 instead')
  static const double spacing16 = 16;
  @Deprecated('Use DesignTokens.space5 instead')
  static const double spacing24 = 24;
  @Deprecated('Use DesignTokens.space6 instead')
  static const double spacing32 = 32;

  @Deprecated('Use DesignTokens.breakpointMobile instead')
  static const double mobileBreakpoint = 600;
  @Deprecated('Use DesignTokens.breakpointTablet instead')
  static const double tabletBreakpoint = 900;
  
  @Deprecated('Use DesignTokens.maxContentWidth instead')
  static const double maxContentWidth = 1200;
  @Deprecated('Use DesignTokens.radiusLg instead')
  static const double cardRadius = 16;
  @Deprecated('Use DesignTokens.radiusMd instead')
  static const double buttonRadius = 12;
  @Deprecated('Use DesignTokens.radiusMd instead')
  static const double inputRadius = 12;
}
