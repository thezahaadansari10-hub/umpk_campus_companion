// speed_formatter.dart
//
// Turns a speed from the phone's GPS into short text that is easy to read.
// The GPS gives the speed in metres per second (m/s); people usually think
// in kilometres per hour (km/h).

/// Helpers for showing speeds to the user.
///
/// The private constructor stops anyone from creating an object of this
/// class; the methods are used directly, e.g. `SpeedFormatter.format(1.4)`.
class SpeedFormatter {
  SpeedFormatter._();

  // One metre per second is 3.6 kilometres per hour:
  // 1 m/s = 3600 m per hour = 3.6 km per hour.
  static const double _metresPerSecondToKmPerHour = 3.6;

  /// Converts [metresPerSecond] to kilometres per hour.
  ///
  /// Returns null if the value cannot be trusted: a negative number (some
  /// phones use -1 for "speed unknown"), "not a number" or infinity. Zero is
  /// a normal answer and means "standing still".
  ///
  /// Examples: 1.4 -> 5.04, 0 -> 0.0, -1 -> null.
  static double? toKmPerHour(double metresPerSecond) {
    if (!metresPerSecond.isFinite || metresPerSecond < 0) {
      return null;
    }
    return metresPerSecond * _metresPerSecondToKmPerHour;
  }

  /// Formats [metresPerSecond] as text such as "4.8 km/h" or "12 km/h".
  ///
  /// Returns null if the speed cannot be trusted (see [toKmPerHour]).
  /// Speeds under 1 km/h are shown as "0 km/h", because a standing phone
  /// still reports tiny speeds from GPS noise. Below 10 km/h one decimal is
  /// shown (walking speeds); from 10 km/h up it is rounded to a whole number.
  static String? format(double metresPerSecond) {
    final double? kmPerHour = toKmPerHour(metresPerSecond);
    if (kmPerHour == null) {
      return null;
    }
    if (kmPerHour < 1) {
      return '0 km/h';
    }
    if (kmPerHour < 10) {
      return '${kmPerHour.toStringAsFixed(1)} km/h';
    }
    return '${kmPerHour.round()} km/h';
  }
}
