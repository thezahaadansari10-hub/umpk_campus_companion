// app_theme.dart
//
// Defines how the whole app looks: colours, corner shapes and text styles.
// Using one central theme keeps every screen visually consistent.

import 'package:flutter/material.dart';

import '../constants/app_constants.dart';

/// Provides the light and dark [ThemeData] for the app.
///
/// Both themes share the same code ([_build]) and differ only in brightness,
/// so they always stay in sync.
class AppTheme {
  AppTheme._();

  /// The theme used when the phone is in light mode.
  static ThemeData get light => _build(Brightness.light);

  /// The theme used when the phone is in dark mode.
  static ThemeData get dark => _build(Brightness.dark);

  /// Builds a complete Material 3 theme for the given [brightness].
  static ThemeData _build(Brightness brightness) {
    // Generate a full, accessible colour palette from one green seed colour.
    final ColorScheme colorScheme = ColorScheme.fromSeed(
      seedColor: AppConstants.seedColor,
      brightness: brightness,
    );

    // One rounded shape reused by cards, buttons and text fields.
    final RoundedRectangleBorder roundedShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppConstants.borderRadius),
    );

    // Start from Material 3's default text styles (already well sized and
    // readable), then make small tweaks for clarity.
    final TextTheme baseText = ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
    ).textTheme;

    final TextTheme textTheme = baseText.copyWith(
      // Bolder titles stand out from body text.
      headlineSmall: baseText.headlineSmall?.copyWith(
        fontWeight: FontWeight.w600,
      ),
      titleLarge: baseText.titleLarge?.copyWith(fontWeight: FontWeight.w600),
      // Extra line height makes paragraphs easier to read.
      bodyLarge: baseText.bodyLarge?.copyWith(height: 1.5),
      bodyMedium: baseText.bodyMedium?.copyWith(height: 1.5),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      textTheme: textTheme,
      scaffoldBackgroundColor: colorScheme.surface,

      // Top bar: left-aligned title, subtle colour change when content scrolls.
      appBarTheme: AppBarTheme(
        centerTitle: false,
        backgroundColor: colorScheme.surface,
        foregroundColor: colorScheme.onSurface,
        scrolledUnderElevation: 2,
        titleTextStyle: textTheme.titleLarge?.copyWith(
          color: colorScheme.onSurface,
        ),
      ),

      // Cards: flat, tinted background with rounded corners.
      // A soft tinted background plus a thin outline keeps cards visible
      // against the page in both light and dark mode.
      cardTheme: CardThemeData(
        elevation: 0,
        color: colorScheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppConstants.borderRadius),
          side: BorderSide(color: colorScheme.outlineVariant),
        ),
        margin: EdgeInsets.zero,
      ),

      // Buttons: same rounded shape for a consistent feel.
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(shape: roundedShape),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(shape: roundedShape),
      ),

      // Text fields: filled background with rounded borders.
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        // Fields use the page colour so they stand out inside tinted cards.
        fillColor: colorScheme.surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppConstants.borderRadius),
        ),
      ),
    );
  }
}
