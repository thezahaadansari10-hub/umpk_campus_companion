// notification_service.dart
//
// Shows and schedules notifications on the phone using the
// flutter_local_notifications package. All notification code lives here, so
// screens only call simple methods like `NotificationService.showNow(...)`.

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

/// Helper methods for local notifications.
///
/// Every method is wrapped in try-catch, so a notification problem never
/// crashes the app. The methods return true or false (or do nothing) and
/// print a debug message when something goes wrong.
///
/// The private constructor stops anyone from creating an object of this
/// class; the methods are used directly, e.g. `NotificationService.init()`.
class NotificationService {
  NotificationService._();

  // The id of the single Android notification channel. Android groups
  // notifications into "channels" that the user can control in Settings.
  static const String _channelId = 'class_reminders';

  // The channel name the user sees in the phone's notification settings.
  static const String _channelName = 'Class Reminders';

  // A short explanation of the channel, also shown in the phone's settings.
  static const String _channelDescription = 'Reminders about your classes';

  // Fixed id of the daily reminder. Scheduling again with the same id
  // REPLACES the old reminder, so there is never more than one.
  static const int _dailyReminderId = 100;

  // Fixed id of the 10-second test reminder.
  static const int _testReminderId = 101;

  // How a notification looks on each platform. Shared by every method below.
  static const NotificationDetails _details = NotificationDetails(
    android: AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: _channelDescription,
      // "max" makes the notification pop up on screen (heads-up).
      importance: Importance.max,
      priority: Priority.high,
    ),
    iOS: DarwinNotificationDetails(),
  );

  // The one plugin object that does the real work. It is created once and
  // shared, because the plugin must only be initialised one time.
  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  // True after init() has finished successfully.
  static bool _initialized = false;

  // True after the time zone database has been loaded (this only needs to
  // happen once per app run).
  static bool _timeZoneDataLoaded = false;

  // The id given to the next "show now" notification. Notifications with the
  // same id replace each other, so each new one gets a new number.
  static int _nextId = 0;

  /// Prepares the plugin. Call it once when the app starts.
  ///
  /// This does NOT ask for permission. The permission question is asked
  /// later, by [requestPermission], when the student first uses a
  /// notification feature.
  static Future<void> init() async {
    if (_initialized) {
      return;
    }

    try {
      // The small icon shown in the Android status bar. We reuse the app's
      // launcher icon, which every Flutter project already has.
      const AndroidInitializationSettings androidSettings =
          AndroidInitializationSettings('@mipmap/ic_launcher');

      // On iPhone the plugin would ask for permission during start-up by
      // default. We switch that off so we can ask at a better moment.
      const DarwinInitializationSettings iosSettings =
          DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      );

      const InitializationSettings settings = InitializationSettings(
        android: androidSettings,
        iOS: iosSettings,
      );

      await _plugin.initialize(settings: settings);
      _initialized = true;
    } catch (error) {
      debugPrint('NotificationService.init failed: $error');
    }
  }

  /// Asks the user for permission to show notifications.
  ///
  /// Returns true if notifications are allowed, or false if the user said no
  /// (or something failed). Call this only when the student first uses a
  /// notification feature, not at app start.
  ///
  /// Android 13 and newer show a system pop-up. Older Android versions need
  /// no permission. iPhone always shows a pop-up the first time.
  static Future<bool> requestPermission() async {
    try {
      if (!_initialized) {
        await init();
      }

      switch (defaultTargetPlatform) {
        case TargetPlatform.android:
          final AndroidFlutterLocalNotificationsPlugin? android =
              _plugin.resolvePlatformSpecificImplementation<
                  AndroidFlutterLocalNotificationsPlugin>();
          // A null answer means "unknown", which we treat as "not allowed".
          return await android?.requestNotificationsPermission() ?? false;
        case TargetPlatform.iOS:
          final IOSFlutterLocalNotificationsPlugin? ios =
              _plugin.resolvePlatformSpecificImplementation<
                  IOSFlutterLocalNotificationsPlugin>();
          return await ios?.requestPermissions(
                alert: true,
                badge: true,
                sound: true,
              ) ??
              false;
        default:
          // Other platforms are not supported by this app.
          return false;
      }
    } catch (error) {
      debugPrint('NotificationService.requestPermission failed: $error');
      return false;
    }
  }

  /// Shows a notification right now with the given [title] and [body].
  ///
  /// Returns true if the notification was handed to the phone, or false if
  /// something failed. It does not check permission: call
  /// [requestPermission] first.
  static Future<bool> showNow(String title, String body) async {
    try {
      if (!_initialized) {
        await init();
      }
      if (!_initialized) {
        return false;
      }

      await _plugin.show(
        id: _nextId++,
        title: title,
        body: body,
        notificationDetails: _details,
      );
      return true;
    } catch (error) {
      debugPrint('NotificationService.showNow failed: $error');
      return false;
    }
  }

  /// Schedules a reminder that repeats EVERY DAY at [hour]:[minute]
  /// (24-hour clock, e.g. 8 and 0 mean 8:00 AM).
  ///
  /// Returns true if it was scheduled, or false if something failed. It does
  /// not check permission: call [requestPermission] first.
  ///
  /// Calling it again replaces the earlier daily reminder, so it is safe to
  /// call every time the app starts.
  static Future<bool> scheduleDailyReminder(int hour, int minute) async {
    try {
      if (!_initialized) {
        await init();
      }
      if (!_initialized) {
        return false;
      }
      // Without the phone's time zone we cannot know what "8:00 AM" means,
      // so we refuse to schedule rather than risk the wrong time.
      if (!await _setUpTimeZone()) {
        return false;
      }

      // Work out the NEXT time it is [hour]:[minute] in the phone's zone.
      final tz.TZDateTime now = tz.TZDateTime.now(tz.local);
      tz.TZDateTime firstTime = tz.TZDateTime(
        tz.local,
        now.year,
        now.month,
        now.day,
        hour,
        minute,
      );
      // If that time has already passed today, start tomorrow instead.
      // (The constructor handles month ends, e.g. day 32 becomes the 1st.)
      if (!firstTime.isAfter(now)) {
        firstTime = tz.TZDateTime(
          tz.local,
          now.year,
          now.month,
          now.day + 1,
          hour,
          minute,
        );
      }

      await _plugin.zonedSchedule(
        id: _dailyReminderId,
        title: 'Class reminder',
        body: 'Time to get ready for your classes!',
        scheduledDate: firstTime,
        notificationDetails: _details,
        // WHY "inexact": exact alarms need a special permission
        // (SCHEDULE_EXACT_ALARM) that the user must switch on by hand in the
        // phone's settings, and Android 14 turns it off by default. An
        // inexact alarm needs no extra permission. The system may deliver it
        // a little late (usually seconds, sometimes a few minutes) to save
        // battery, which is fine for a daily reminder. "AllowWhileIdle"
        // makes sure it still arrives when the phone is in battery-saving
        // sleep. The package documentation asks for nothing more than the
        // receivers already added to AndroidManifest.xml.
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        // "time" means: repeat every day at this clock time.
        matchDateTimeComponents: DateTimeComponents.time,
      );
      return true;
    } catch (error) {
      debugPrint('NotificationService.scheduleDailyReminder failed: $error');
      return false;
    }
  }

  /// Schedules ONE notification a few seconds from now, for testing.
  ///
  /// By default it appears after 10 seconds. It uses the same inexact mode as
  /// the daily reminder, so on some phones it may arrive a little later than
  /// asked. Returns true if it was scheduled, or false if something failed.
  static Future<bool> scheduleTestReminder({
    Duration delay = const Duration(seconds: 10),
  }) async {
    try {
      if (!_initialized) {
        await init();
      }
      if (!_initialized) {
        return false;
      }
      if (!await _setUpTimeZone()) {
        return false;
      }

      await _plugin.zonedSchedule(
        id: _testReminderId,
        title: 'Test reminder',
        body: 'This reminder was scheduled a few seconds ago.',
        scheduledDate: tz.TZDateTime.now(tz.local).add(delay),
        notificationDetails: _details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        // No "matchDateTimeComponents": this one fires only once.
      );
      return true;
    } catch (error) {
      debugPrint('NotificationService.scheduleTestReminder failed: $error');
      return false;
    }
  }

  /// Removes every notification that this app has shown or scheduled,
  /// including the daily reminder.
  static Future<void> cancelAll() async {
    try {
      await _plugin.cancelAll();
    } catch (error) {
      debugPrint('NotificationService.cancelAll failed: $error');
    }
  }

  /// Teaches the timezone package which time zone the phone is in.
  ///
  /// Scheduling needs real local times ("8:00 AM where the student is"). The
  /// timezone package holds the list of zones, and flutter_timezone tells us
  /// which one the phone uses. We ask again on every call, because the phone's
  /// zone can change (for example when travelling).
  ///
  /// Returns true if the local time zone is ready.
  static Future<bool> _setUpTimeZone() async {
    try {
      if (!_timeZoneDataLoaded) {
        tz_data.initializeTimeZones();
        _timeZoneDataLoaded = true;
      }

      final TimezoneInfo info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
      return true;
    } catch (error) {
      debugPrint('NotificationService._setUpTimeZone failed: $error');
      return false;
    }
  }
}
