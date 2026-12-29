// distance_formatter.dart
//
// Turns a distance in metres into short text that is easy to read.

/// Helpers for showing distances to the user.
///
/// The private constructor stops anyone from creating an object of this
/// class; the method is used directly, e.g. `DistanceFormatter.format(350)`.
class DistanceFormatter {
  DistanceFormatter._();

  /// Formats [metres] as "350 m" below 1000 metres, or "1.2 km" from 1000
  /// metres up.
  ///
  /// Examples: 349.6 -> "350 m", 1234 -> "1.2 km".
  static String format(double metres) {
    // Round first, so 999.6 becomes 1000 and is shown as "1.0 km", not
    // "1000 m".
    final int rounded = metres.round();
    if (rounded < 1000) {
      return '$rounded m';
    }
    return '${(metres / 1000).toStringAsFixed(1)} km';
  }
}
