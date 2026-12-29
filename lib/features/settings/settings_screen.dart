// settings_screen.dart
//
// The Settings screen. It has three switches (Dark mode, Class reminders and
// Email notices). Each change is applied and saved to the phone immediately,
// and the saved values are loaded again whenever the screen opens.

import 'package:flutter/material.dart';

import '../../core/constants/app_constants.dart';
import '../../core/models/app_settings.dart';
import '../../core/services/location_service.dart';
import '../../core/services/notification_service.dart';
import '../../core/services/storage_service.dart';
import '../../core/theme/theme_controller.dart';
import '../../shared/widgets/form_section.dart';

/// The settings screen.
///
/// It is a [StatefulWidget] because the switch values change while the user
/// interacts with the screen.
class SettingsScreen extends StatefulWidget {
  /// Creates the settings screen.
  const SettingsScreen({super.key});

  /// Creates the object that stores this screen's changing data.
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

/// Holds the switch values and builds the settings screen.
class _SettingsScreenState extends State<SettingsScreen> {
  // The service that saves and loads data on the phone.
  final StorageService _storage = StorageService();

  // The current switch values. Starts with safe defaults until loading ends.
  AppSettings _settings = const AppSettings.defaults();

  // True while the saved values are being loaded (shows a spinner).
  bool _isLoading = true;

  // True while a change is being saved. Extra taps are ignored until the
  // save finishes, so two saves can never overlap.
  bool _isSaving = false;

  // How many times the app has been opened (shown in the About section).
  int _launchCount = 0;

  // True while the user's data is being deleted. Disables the delete button.
  bool _isClearing = false;

  // True while a test notification or test reminder is being prepared.
  // Disables both test buttons.
  bool _isSendingTest = false;

  // Whether the student allows the app to use their location. Only this
  // yes/no choice is saved, never the position itself.
  bool _useLocation = false;

  // The time of the daily class reminder (8:00 AM unless saved otherwise).
  TimeOfDay _reminderTime = StorageService.defaultReminderTime;

  /// Runs once when the screen opens: start loading the saved values.
  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  /// Reads the saved switch values and launch count and shows them on screen.
  Future<void> _loadSettings() async {
    final AppSettings saved = await _storage.loadSettings();
    final int launchCount = await _storage.loadLaunchCount();
    final TimeOfDay reminderTime = await _storage.loadReminderTime();
    final bool useLocation = await _storage.loadUseLocation();

    // Check `mounted` after every `await`. The user may have left this screen
    // while we were loading, and calling setState on a closed screen is an
    // error.
    if (!mounted) {
      return;
    }
    setState(() {
      _settings = saved;
      _launchCount = launchCount;
      _reminderTime = reminderTime;
      _useLocation = useLocation;
      _isLoading = false;
    });
  }

  /// Applies and saves a new set of settings.
  ///
  /// Order of events: update the screen -> apply the theme (if it changed)
  /// -> save to the phone. If saving fails, everything is put back and the
  /// user is told.
  Future<void> _updateSettings(AppSettings updated) async {
    if (_isSaving) {
      return;
    }
    _isSaving = true;

    final AppSettings previous = _settings;
    final bool themeChanged = updated.darkMode != previous.darkMode;

    // 1. Show the new switch position straight away.
    setState(() => _settings = updated);

    // 2. Change the whole app's theme instantly.
    if (themeChanged) {
      ThemeController.setDarkMode(updated.darkMode);
    }

    // 3. Save to the phone and wait for the result.
    final bool saved = await _storage.saveSettings(updated);
    _isSaving = false;

    // `mounted` check again after the `await` (see _loadSettings).
    if (!mounted) {
      return;
    }

    if (!saved) {
      // Saving failed, so undo the change to keep the screen honest.
      setState(() => _settings = previous);
      if (themeChanged) {
        ThemeController.setDarkMode(previous.darkMode);
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not save your setting. Please try again.'),
        ),
      );
    }
  }

  /// Shows a short message at the bottom of the screen.
  void _showMessage(String text) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text)),
    );
  }

  /// Explains how to turn notifications on after the user refused them.
  ///
  /// Once the user has refused, Android and iPhone usually will not ask
  /// again, so the only way is the phone's own settings.
  void _showPermissionHelp() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        duration: Duration(seconds: 8),
        content: Text(
          'Notifications are turned off for this app. To turn them on, '
          "open your phone's Settings, find UMPK Campus Companion, tap "
          'Notifications and allow them.',
        ),
      ),
    );
  }

  /// Explains why "Use my location" could not be turned on.
  ///
  /// When the permission is blocked for good, the message also has an
  /// "Open settings" button, because that is the only way to fix it.
  void _showLocationProblem(LocationFailure problem) {
    String text;
    switch (problem.reason) {
      case LocationFailureReason.denied:
        text = 'Location permission was refused, so "Use my location" stays '
            'off. You can try again any time.';
      case LocationFailureReason.deniedForever:
        text = 'Location permission is blocked. Open your phone Settings, '
            'find UMPK Campus Companion and allow Location, then turn this '
            'on again.';
      case LocationFailureReason.servicesOff:
      case LocationFailureReason.unavailable:
        text = 'Could not check the location permission. Please try again.';
    }

    final bool canOpenSettings =
        problem.reason == LocationFailureReason.deniedForever;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 8),
          content: Text(text),
          action: canOpenSettings
              ? SnackBarAction(
                  label: 'Open settings',
                  onPressed: () => LocationService.openAppSettings(),
                )
              : null,
        ),
      );
  }

  /// Runs when the "Use my location" switch is changed.
  ///
  /// Turning ON:  ask for the permission -> save the choice.
  /// Turning OFF: save the choice.
  /// If a step fails, the switch goes back and the student is told why.
  /// Nothing about the student's position is read or saved here.
  Future<void> _onUseLocationChanged(bool turnOn) async {
    if (_isSaving) {
      return;
    }
    _isSaving = true;

    final bool previous = _useLocation;

    // 1. Move the switch straight away.
    setState(() => _useLocation = turnOn);

    try {
      if (turnOn) {
        // 2. Ask for the permission. This is where the pop-up appears.
        final LocationFailure? problem = await LocationService.ensurePermission();

        // Check `mounted` after every `await` (the screen may have closed).
        if (!mounted) {
          return;
        }
        if (problem != null) {
          // Refused: turn the switch off again and explain why.
          setState(() => _useLocation = previous);
          _showLocationProblem(problem);
          return;
        }
      }

      // 3. Save the yes/no choice.
      final bool saved = await _storage.saveUseLocation(turnOn);
      if (!mounted) {
        return;
      }
      if (!saved) {
        setState(() => _useLocation = previous);
        _showMessage('Could not save your setting. Please try again.');
      }
    } finally {
      // Always allow the next change, whatever happened above.
      _isSaving = false;
    }
  }

  /// Puts the "Class reminders" switch back to its old position.
  void _undoReminderChange(AppSettings previous) {
    setState(() => _settings = previous);
  }

  /// Runs when the "Class reminders" switch is changed.
  ///
  /// Turning ON:  permission -> save the setting -> schedule the reminder.
  /// Turning OFF: cancel all notifications -> save the setting.
  /// If any step fails, the switch goes back to where it was and the user is
  /// told why.
  Future<void> _onRemindersChanged(bool turnOn) async {
    if (_isSaving) {
      return;
    }
    _isSaving = true;

    final AppSettings previous = _settings;
    final AppSettings updated = AppSettings(
      darkMode: previous.darkMode,
      remindersOn: turnOn,
      emailNoticesOn: previous.emailNoticesOn,
    );

    // 1. Move the switch straight away so the screen feels responsive.
    setState(() => _settings = updated);

    try {
      if (turnOn) {
        // 2. Ask for permission. This is the first time the student uses a
        //    notification feature, so the system pop-up appears now.
        final bool allowed = await NotificationService.requestPermission();

        // Check `mounted` after every `await` (the screen may have closed).
        if (!mounted) {
          return;
        }
        if (!allowed) {
          // Refused: turn the switch off again and explain why.
          _undoReminderChange(previous);
          _showPermissionHelp();
          return;
        }

        // 3. Save the setting.
        final bool saved = await _storage.saveSettings(updated);
        if (!mounted) {
          return;
        }
        if (!saved) {
          _undoReminderChange(previous);
          _showMessage('Could not save your setting. Please try again.');
          return;
        }

        // 4. Schedule the daily reminder at the saved time.
        final bool scheduled = await NotificationService.scheduleDailyReminder(
          _reminderTime.hour,
          _reminderTime.minute,
        );
        if (!mounted) {
          return;
        }
        if (!scheduled) {
          // Scheduling failed, so also undo the saved "on" value.
          await _storage.saveSettings(previous);
          if (!mounted) {
            return;
          }
          _undoReminderChange(previous);
          _showMessage('Could not set the reminder. Please try again.');
        }
      } else {
        // Turning off: remove the scheduled reminder first...
        await NotificationService.cancelAll();
        if (!mounted) {
          return;
        }

        // ...then save the new setting.
        final bool saved = await _storage.saveSettings(updated);
        if (!mounted) {
          return;
        }
        if (!saved) {
          // The saved value still says "on", so bring the reminder back to
          // match it and put the switch back.
          await NotificationService.scheduleDailyReminder(
            _reminderTime.hour,
            _reminderTime.minute,
          );
          if (!mounted) {
            return;
          }
          _undoReminderChange(previous);
          _showMessage('Could not save your setting. Please try again.');
        }
      }
    } finally {
      // Always allow the next change, whatever happened above.
      _isSaving = false;
    }
  }

  /// Runs when the "Reminder time" row is tapped.
  ///
  /// Steps: show the time picker -> save the chosen time -> if reminders are
  /// on, schedule the daily reminder again at the new time. Scheduling uses
  /// the same id as before, so the new time REPLACES the old reminder.
  /// If saving or scheduling fails, the old time is put back.
  Future<void> _onPickReminderTime() async {
    if (_isSaving) {
      return;
    }

    // The picker follows the phone's 12-hour or 24-hour style on its own.
    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: _reminderTime,
      helpText: 'Choose reminder time',
    );

    // Check `mounted` after every `await` (the screen may have closed).
    if (!mounted) {
      return;
    }
    // `null` means the user cancelled. Same time means nothing to do.
    if (picked == null || picked == _reminderTime) {
      return;
    }

    _isSaving = true;
    final TimeOfDay previous = _reminderTime;

    // 1. Show the new time straight away.
    setState(() => _reminderTime = picked);

    try {
      // 2. Save the new hour and minute.
      final bool saved = await _storage.saveReminderTime(
        picked.hour,
        picked.minute,
      );
      if (!mounted) {
        return;
      }
      if (!saved) {
        setState(() => _reminderTime = previous);
        _showMessage('Could not save the time. Please try again.');
        return;
      }

      // 3. Reminders are off: the time is saved and will be used later.
      if (!_settings.remindersOn) {
        _showMessage(
          'Reminder time saved. It will be used when you turn on '
          'Class reminders.',
        );
        return;
      }

      // 4. Reminders are on: schedule again at the new time.
      final bool scheduled = await NotificationService.scheduleDailyReminder(
        picked.hour,
        picked.minute,
      );
      if (!mounted) {
        return;
      }
      if (!scheduled) {
        // Go back to the old time in storage and in the schedule.
        await _storage.saveReminderTime(previous.hour, previous.minute);
        await NotificationService.scheduleDailyReminder(
          previous.hour,
          previous.minute,
        );
        if (!mounted) {
          return;
        }
        setState(() => _reminderTime = previous);
        _showMessage('Could not change the reminder time. Please try again.');
        return;
      }

      _showMessage('Daily reminder set for ${picked.format(context)}');
    } finally {
      // Always allow the next change, whatever happened above.
      _isSaving = false;
    }
  }

  /// Runs when "Send test notification" is tapped.
  ///
  /// Steps: ask for permission (the first time) -> if refused, explain how
  /// to turn notifications on -> otherwise show a test notification.
  Future<void> _onSendTestNotification() async {
    if (_isSendingTest) {
      return;
    }
    setState(() => _isSendingTest = true);

    final bool allowed = await NotificationService.requestPermission();

    // Check `mounted` after every `await` (the screen may have closed).
    if (!mounted) {
      return;
    }

    if (!allowed) {
      setState(() => _isSendingTest = false);
      _showPermissionHelp();
      return;
    }

    final bool shown = await NotificationService.showNow(
      'UMPK Campus Companion',
      'Test notification: your reminders are working!',
    );

    if (!mounted) {
      return;
    }
    setState(() => _isSendingTest = false);

    if (!shown) {
      _showMessage('Could not show the notification. Please try again.');
    }
  }

  /// Runs when "Test reminder in 10 seconds" is tapped.
  ///
  /// It schedules one notification 10 seconds from now. You can leave the
  /// app (or lock the phone) and check that the reminder still arrives.
  Future<void> _onTestReminderPressed() async {
    if (_isSendingTest) {
      return;
    }
    setState(() => _isSendingTest = true);

    final bool allowed = await NotificationService.requestPermission();
    if (!mounted) {
      return;
    }

    if (!allowed) {
      setState(() => _isSendingTest = false);
      _showPermissionHelp();
      return;
    }

    final bool scheduled = await NotificationService.scheduleTestReminder();
    if (!mounted) {
      return;
    }
    setState(() => _isSendingTest = false);

    _showMessage(
      scheduled
          ? 'Test reminder set. It should appear in about 10 seconds '
              '(on some phones it may take a little longer).'
          : 'Could not set the test reminder. Please try again.',
    );
  }

  /// Asks the user to confirm deleting their data.
  ///
  /// Returns true only if the user taps Delete. Cancel, or tapping outside
  /// the dialog, returns false.
  Future<bool> _confirmDelete() async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        final ColorScheme colors = Theme.of(dialogContext).colorScheme;
        return AlertDialog(
          title: const Text('Clear My Data'),
          content: const Text(
            'This will delete your saved profile and settings. Continue?',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            // Red button so the user notices this action can't be undone.
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: FilledButton.styleFrom(
                backgroundColor: colors.error,
                foregroundColor: colors.onError,
              ),
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );
    // A null result (dialog dismissed) counts as "do not delete".
    return confirmed ?? false;
  }

  /// Runs when "Clear My Data" is tapped.
  ///
  /// Steps: confirm -> delete everything -> reset the theme -> go back to
  /// the HomeScreen, which then shows "Create Profile" again.
  Future<void> _onClearDataPressed() async {
    if (_isClearing) {
      return;
    }

    final bool confirmed = await _confirmDelete();

    // Check `mounted` after every `await` (the screen may have closed).
    if (!mounted) {
      return;
    }
    if (!confirmed) {
      return;
    }

    setState(() => _isClearing = true);
    final bool cleared = await _storage.clearAll();
    if (!mounted) {
      return;
    }

    if (!cleared) {
      // Deleting failed: stay here so the user can try again.
      setState(() => _isClearing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not delete your data. Please try again.'),
        ),
      );
      return;
    }

    // The saved settings are gone, so the daily reminder must go too.
    // Otherwise the phone would keep showing it with the switch "off".
    await NotificationService.cancelAll();
    if (!mounted) {
      return;
    }

    // The saved dark-mode choice is gone, so show the default theme again.
    ThemeController.reset();

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Your data has been deleted')),
    );

    // Go back to the first screen (HomeScreen).
    Navigator.of(context).popUntil((Route<dynamic> route) => route.isFirst);
  }

  /// Builds the screen: a spinner while loading, then the three switches.
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: SafeArea(
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : _buildSettingsList(),
      ),
    );
  }

  /// Builds the scrollable list holding the switch groups.
  Widget _buildSettingsList() {
    final ColorScheme colors = Theme.of(context).colorScheme;
    // "time" for 1, "times" for everything else.
    final String timesWord = _launchCount == 1 ? 'time' : 'times';
    // The reminder time in the phone's own 12-hour or 24-hour style.
    final String reminderText = _reminderTime.format(context);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppConstants.spacingMedium),
      // Centre the content and keep it from getting too wide on big screens.
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: AppConstants.maxContentWidth,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              FormSection(
                title: 'Appearance',
                child: SwitchListTile(
                  title: const Text('Dark mode'),
                  subtitle: const Text('Use a dark colour theme'),
                  value: _settings.darkMode,
                  onChanged: (bool value) => _updateSettings(
                    AppSettings(
                      darkMode: value,
                      remindersOn: _settings.remindersOn,
                      emailNoticesOn: _settings.emailNoticesOn,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AppConstants.spacingLarge),
              FormSection(
                title: 'Notifications',
                child: Column(
                  children: <Widget>[
                    SwitchListTile(
                      title: const Text('Class reminders'),
                      subtitle: Text(
                        _settings.remindersOn
                            ? 'Daily at $reminderText'
                            : 'Remind me daily at $reminderText',
                      ),
                      value: _settings.remindersOn,
                      onChanged: _onRemindersChanged,
                    ),
                    // Tap to choose the time of the daily reminder.
                    ListTile(
                      leading: const Icon(Icons.access_time),
                      title: const Text('Reminder time'),
                      subtitle: Text(reminderText),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: _onPickReminderTime,
                    ),
                    SwitchListTile(
                      title: const Text('Email notices'),
                      subtitle: const Text('Receive university notices by email'),
                      value: _settings.emailNoticesOn,
                      onChanged: (bool value) => _updateSettings(
                        AppSettings(
                          darkMode: _settings.darkMode,
                          remindersOn: _settings.remindersOn,
                          emailNoticesOn: value,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppConstants.spacingLarge),
              FormSection(
                title: 'Privacy',
                child: SwitchListTile(
                  title: const Text('Use my location'),
                  subtitle: const Text(
                    'Shows distances to campus places. Your position is '
                    'never saved or sent anywhere.',
                  ),
                  value: _useLocation,
                  onChanged: _onUseLocationChanged,
                ),
              ),
              const SizedBox(height: AppConstants.spacingSmall),
              // A short tip about battery use, right under the switch.
              const Card(
                child: ListTile(
                  leading: Icon(Icons.battery_saver_outlined),
                  title: Text(
                    'Live tracking uses more battery. Turn Follow me off '
                    'when you do not need it.',
                  ),
                ),
              ),
              const SizedBox(height: AppConstants.spacingLarge),
              // Sends a notification so the student can check that it works.
              FilledButton.tonalIcon(
                onPressed: _isSendingTest ? null : _onSendTestNotification,
                icon: const Icon(Icons.notifications_active_outlined),
                label: const Text('Send test notification'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
              ),
              const SizedBox(height: AppConstants.spacingMedium),
              // Schedules one notification 10 seconds from now, to check that
              // scheduled reminders work even when the app is in the background.
              FilledButton.tonalIcon(
                onPressed: _isSendingTest ? null : _onTestReminderPressed,
                icon: const Icon(Icons.alarm),
                label: const Text('Test reminder in 10 seconds'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
              ),
              const SizedBox(height: AppConstants.spacingLarge),
              FormSection(
                title: 'About',
                child: ListTile(
                  leading: const Icon(Icons.info_outline),
                  title: Text('You have opened the app $_launchCount $timesWord'),
                ),
              ),
              const SizedBox(height: AppConstants.spacingLarge),
              // Delete button: red text and outline warn about a risky action.
              OutlinedButton.icon(
                onPressed: _isClearing ? null : _onClearDataPressed,
                icon: const Icon(Icons.delete_outline),
                label: const Text('Clear My Data'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: colors.error,
                  side: BorderSide(color: colors.error),
                  minimumSize: const Size.fromHeight(52),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
