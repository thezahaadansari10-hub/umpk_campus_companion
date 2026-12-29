// theme_controller.dart
//
// Holds the app's current theme mode (light or dark) in one shared place.
// Because it is a ValueNotifier, any widget listening to it is rebuilt
// automatically the moment the value changes. That is how switching Dark
// mode in Settings changes the whole app instantly.

import 'package:flutter/material.dart';

/// A shared, app-wide controller for the theme mode.
///
/// The private constructor stops anyone from creating an object of this
/// class; everything is used directly, e.g. `ThemeController.themeMode`.
class ThemeController {
  ThemeController._();

  /// The theme used when the student has not chosen one (light).
  static const ThemeMode defaultMode = ThemeMode.light;

  /// The current theme mode.
  ///
  /// `MaterialApp` listens to this value (through a ValueListenableBuilder),
  /// so changing it redraws the entire app with the new theme.
  static final ValueNotifier<ThemeMode> themeMode =
      ValueNotifier<ThemeMode>(defaultMode);

  /// Puts the app back to the default theme (used after deleting data).
  static void reset() {
    themeMode.value = defaultMode;
  }

  /// Switches the whole app to dark mode ([isDark] true) or light mode.
  static void setDarkMode(bool isDark) {
    themeMode.value = isDark ? ThemeMode.dark : ThemeMode.light;
  }
}
