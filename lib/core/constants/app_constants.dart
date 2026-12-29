// app_constants.dart
//
// Fixed values (constants) used across the whole app. Keeping them in one
// place avoids "magic numbers" and means a change here updates everywhere.

import 'package:flutter/material.dart';

/// A container for app-wide constant values.
///
/// The private constructor (`AppConstants._()`) stops anyone from creating an
/// instance; this class is only a labelled box of constants.
class AppConstants {
  AppConstants._();

  /// The display name of the app, used in the AppBar and the OS app switcher.
  static const String appName = 'UMPK Campus Companion';

  /// The base green colour. Material 3 builds a full colour palette from it.
  static const Color seedColor = Color(0xFF2E7D32);

  /// The university website opened by the "Visit University Website" button.
  ///
  /// IMPORTANT: this is a PLACEHOLDER. Replace it with the real address
  /// (it must start with https://).
  static const String universityWebsiteUrl = 'https://www.example.com';

  /// Within this many metres of the first campus place, the student counts
  /// as "on campus".
  static const double onCampusRadiusMetres = 300;

  /// Within this many metres of a place, the student counts as having
  /// "arrived" (used by the arrival alert).
  static const double arrivalRadiusMetres = 50;

  /// Corner radius used for cards, buttons and inputs so they look consistent.
  static const double borderRadius = 16;

  /// Standard spacing values (in logical pixels) for padding and gaps.
  static const double spacingSmall = 8;
  static const double spacingMedium = 16;
  static const double spacingLarge = 24;

  /// The widest a form is allowed to grow. On big screens the form stays
  /// centred and readable instead of stretching edge to edge.
  static const double maxContentWidth = 600;
}
