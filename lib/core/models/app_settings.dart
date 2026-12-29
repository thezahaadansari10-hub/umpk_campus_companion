// app_settings.dart
//
// A simple data class for the user's app preferences (not their profile).

/// The user's saved app settings.
class AppSettings {
  /// Creates settings with the given values.
  const AppSettings({
    required this.darkMode,
    required this.remindersOn,
    required this.emailNoticesOn,
  });

  /// Safe starting values, used when nothing has been saved yet or when
  /// reading from storage fails.
  const AppSettings.defaults()
      : darkMode = false,
        remindersOn = false,
        emailNoticesOn = false;

  /// Whether the app should use the dark theme.
  final bool darkMode;

  /// Whether class reminders are switched on.
  final bool remindersOn;

  /// Whether university notices should be sent by email.
  final bool emailNoticesOn;
}
