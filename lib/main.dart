// main.dart
//
// The entry point of the UMPK Campus Companion app. Flutter starts running
// your code from the `main()` function in this file.
//
// This file stays small on purpose: it only starts the app and wires together
// the theme and the first screen. Real features live in lib/features/.

import 'package:flutter/material.dart';

import 'core/constants/app_constants.dart';
import 'core/models/app_settings.dart';
import 'core/services/notification_service.dart';
import 'core/services/storage_service.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_controller.dart';
import 'features/home/home_screen.dart';

/// Runs when the app starts. `runApp` puts our root widget on the screen.
///
/// It is `async` because we wait for the launch count to be saved first.
Future<void> main() async {
  // Needed before using phone features (like storage) ahead of `runApp`.
  WidgetsFlutterBinding.ensureInitialized();

  // Prepare notifications. This does not ask for permission; that happens
  // later, when the student first uses a notification feature. It never
  // throws, so a notification problem cannot stop the app from starting.
  await NotificationService.init();

  final StorageService storage = StorageService();

  // Count this app launch. This method never throws, so a storage problem
  // cannot stop the app from starting.
  await storage.incrementLaunchCount();

  // Read the PREVIOUS visit first, then record this one. Doing it in this
  // order means the Home screen shows the earlier visit, not "right now".
  final DateTime? lastVisit = await storage.loadLastVisit();
  await storage.saveLastVisit();

  // Load the saved theme choice BEFORE the first screen is drawn, so the app
  // opens in the theme the student chose (no light-to-dark flash).
  final AppSettings settings = await storage.loadSettings();
  ThemeController.setDarkMode(settings.darkMode);

  // Scheduled reminders can be lost (for example after the app is updated or
  // the phone changes time zone), so if the student left "Class reminders"
  // on, schedule the daily reminder again now. Scheduling replaces the old
  // one, so there are no duplicates. We do NOT ask for permission here; that
  // only happens in Settings.
  if (settings.remindersOn) {
    final TimeOfDay reminderTime = await storage.loadReminderTime();
    await NotificationService.scheduleDailyReminder(
      reminderTime.hour,
      reminderTime.minute,
    );
  }

  runApp(UmpkCampusCompanionApp(lastVisit: lastVisit));
}

/// The root widget of the whole app.
///
/// It is a [StatelessWidget] because it holds no changing data. Its only job
/// is to create a [MaterialApp], which provides themes, navigation and the
/// Material 3 look to every screen below it.
class UmpkCampusCompanionApp extends StatelessWidget {
  /// Creates the root app widget. [lastVisit] is the previous visit time.
  const UmpkCampusCompanionApp({super.key, this.lastVisit});

  /// When the app was last opened before this time, or null on a first visit.
  final DateTime? lastVisit;

  /// Describes the widget tree for this widget.
  ///
  /// Flutter calls `build` whenever it needs to draw this widget.
  @override
  Widget build(BuildContext context) {
    // ValueListenableBuilder rebuilds MaterialApp whenever the theme mode
    // changes, so switching Dark mode in Settings applies instantly.
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: ThemeController.themeMode,
      builder: (BuildContext context, ThemeMode mode, Widget? child) {
        return MaterialApp(
          // The name shown by the operating system (e.g. in the app switcher).
          title: AppConstants.appName,
          // Hides the red "DEBUG" banner in the top-right corner.
          debugShowCheckedModeBanner: false,
          // Light and dark themes are defined once in AppTheme.
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          // The student's saved choice, kept up to date by ThemeController.
          themeMode: mode,
          // The first screen the user sees.
          home: HomeScreen(lastVisit: lastVisit),
        );
      },
    );
  }
}
