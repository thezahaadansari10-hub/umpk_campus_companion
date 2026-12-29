// date_formatter.dart
//
// Turns a DateTime into short, readable text for the screen.
// (We write this by hand because the app uses no extra packages.)

/// Helpers for showing dates and times to the user.
///
/// The private constructor stops anyone from creating an object of this
/// class; the method is used directly, e.g. `DateFormatter.dateTime(date)`.
class DateFormatter {
  DateFormatter._();

  // Short month names, in order. January is index 0.
  static const List<String> _months = <String>[
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  /// Formats a date and time like "26 Dec 2026, 3:05 PM".
  ///
  /// Example: DateTime(2026, 12, 26, 15, 5) -> "26 Dec 2026, 3:05 PM"
  static String dateTime(DateTime value) {
    // Convert the 24-hour clock to 12-hour: 0 -> 12, 13 -> 1, and so on.
    final int hour12 = value.hour % 12 == 0 ? 12 : value.hour % 12;
    // Always show two digits for minutes (5 -> "05").
    final String minute = value.minute.toString().padLeft(2, '0');
    final String period = value.hour < 12 ? 'AM' : 'PM';
    final String month = _months[value.month - 1];

    return '${value.day} $month ${value.year}, $hour12:$minute $period';
  }
}
