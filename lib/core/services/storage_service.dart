// storage_service.dart
//
// The one place in the app that saves data to the phone and reads it back,
// using the shared_preferences package. Screens will call this class instead
// of talking to the package directly, so storage code stays in one file.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show TimeOfDay;
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/profile/models/student_profile.dart';
import '../constants/storage_keys.dart';
import '../models/app_settings.dart';

/// Saves and loads the student profile, settings and launch count.
///
/// Every method is wrapped in try-catch, so a storage problem (for example a
/// full disk) never crashes the app. When something goes wrong, methods
/// print a debug message and return a safe default value.
class StorageService {
  /// Creates the service.
  ///
  /// You can pass your own [prefs] object (useful for testing); otherwise a
  /// new [SharedPreferencesAsync] is created the first time it is needed.
  StorageService({SharedPreferencesAsync? prefs}) : _givenPrefs = prefs;

  /// The reminder time used when the student has not chosen one: 8:00 AM.
  static const TimeOfDay defaultReminderTime = TimeOfDay(hour: 8, minute: 0);

  // The prefs object given to the constructor, or null.
  final SharedPreferencesAsync? _givenPrefs;

  // The object that talks to the phone's storage. Every call on it is async
  // (it returns a Future), so we always use `await`.
  //
  // `late final` means it is created the first time it is used, not when the
  // service is created. This keeps the service safe to create on screens in
  // tests, where no phone storage exists. The first use happens inside a
  // try-catch in every method, so a problem here never crashes the app.
  late final SharedPreferencesAsync _prefs =
      _givenPrefs ?? SharedPreferencesAsync();

  /// Saves the student's profile and marks the student as registered.
  ///
  /// Returns true if everything was saved, or false if something failed.
  /// The `is_registered` flag is written last, so a half-saved profile is
  /// never treated as a complete one.
  Future<bool> saveProfile(StudentProfile profile) async {
    try {
      await _prefs.setString(StorageKeys.studentName, profile.name);
      await _prefs.setString(StorageKeys.rollNumber, profile.rollNumber);
      await _prefs.setString(StorageKeys.universityEmail, profile.email);
      await _prefs.setString(StorageKeys.mobileNumber, profile.mobile);
      // Department and emergency contact are saved as plain text.
      await _prefs.setString(StorageKeys.department, profile.department);
      await _prefs.setString(
        StorageKeys.emergencyContact,
        profile.emergencyContact,
      );
      await _prefs.setString(StorageKeys.residency, profile.residency);
      await _prefs.setStringList(StorageKeys.interests, profile.interests);
      await _prefs.setBool(StorageKeys.isRegistered, true);
      return true;
    } catch (error) {
      debugPrint('StorageService.saveProfile failed: $error');
      return false;
    }
  }

  /// Loads the saved profile.
  ///
  /// Returns null when no profile has been saved yet, or when reading fails.
  /// A missing text value becomes an empty string and a missing interests
  /// list becomes an empty list.
  Future<StudentProfile?> loadProfile() async {
    try {
      final bool isRegistered =
          await _prefs.getBool(StorageKeys.isRegistered) ?? false;
      if (!isRegistered) {
        return null;
      }

      return StudentProfile(
        name: await _prefs.getString(StorageKeys.studentName) ?? '',
        rollNumber: await _prefs.getString(StorageKeys.rollNumber) ?? '',
        email: await _prefs.getString(StorageKeys.universityEmail) ?? '',
        mobile: await _prefs.getString(StorageKeys.mobileNumber) ?? '',
        // If these were never saved (for example by an older version of the
        // app), they safely become empty text instead of null.
        department: await _prefs.getString(StorageKeys.department) ?? '',
        emergencyContact:
            await _prefs.getString(StorageKeys.emergencyContact) ?? '',
        residency: await _prefs.getString(StorageKeys.residency) ?? '',
        interests: List<String>.of(
          await _prefs.getStringList(StorageKeys.interests) ?? <String>[],
        ),
      );
    } catch (error) {
      debugPrint('StorageService.loadProfile failed: $error');
      return null;
    }
  }

  /// Saves the user's app settings (dark mode and the two notification
  /// switches).
  ///
  /// Returns true if saved, or false if something failed.
  Future<bool> saveSettings(AppSettings settings) async {
    try {
      await _prefs.setBool(StorageKeys.darkMode, settings.darkMode);
      await _prefs.setBool(StorageKeys.remindersOn, settings.remindersOn);
      await _prefs.setBool(StorageKeys.emailNoticesOn, settings.emailNoticesOn);
      return true;
    } catch (error) {
      debugPrint('StorageService.saveSettings failed: $error');
      return false;
    }
  }

  /// Loads the saved settings.
  ///
  /// Any missing value falls back to "off". If reading fails, the default
  /// settings are returned, so the caller always gets a usable object.
  Future<AppSettings> loadSettings() async {
    try {
      return AppSettings(
        darkMode: await _prefs.getBool(StorageKeys.darkMode) ?? false,
        remindersOn: await _prefs.getBool(StorageKeys.remindersOn) ?? false,
        emailNoticesOn:
            await _prefs.getBool(StorageKeys.emailNoticesOn) ?? false,
      );
    } catch (error) {
      debugPrint('StorageService.loadSettings failed: $error');
      return const AppSettings.defaults();
    }
  }

  /// Saves the time of the daily class reminder.
  ///
  /// [hour] is 0 to 23 (24-hour clock) and [minute] is 0 to 59.
  /// Returns true if saved, or false if the values are invalid or saving
  /// failed.
  Future<bool> saveReminderTime(int hour, int minute) async {
    try {
      if (hour < 0 || hour > 23 || minute < 0 || minute > 59) {
        return false;
      }
      await _prefs.setInt(StorageKeys.reminderHour, hour);
      await _prefs.setInt(StorageKeys.reminderMinute, minute);
      return true;
    } catch (error) {
      debugPrint('StorageService.saveReminderTime failed: $error');
      return false;
    }
  }

  /// Reads the time of the daily class reminder.
  ///
  /// Returns 8:00 AM when nothing is saved, when a saved value is outside
  /// the valid range, or when reading fails.
  Future<TimeOfDay> loadReminderTime() async {
    try {
      final int? hour = await _prefs.getInt(StorageKeys.reminderHour);
      final int? minute = await _prefs.getInt(StorageKeys.reminderMinute);

      final bool isValid = hour != null &&
          minute != null &&
          hour >= 0 &&
          hour <= 23 &&
          minute >= 0 &&
          minute <= 59;

      if (!isValid) {
        return defaultReminderTime;
      }
      return TimeOfDay(hour: hour, minute: minute);
    } catch (error) {
      debugPrint('StorageService.loadReminderTime failed: $error');
      return defaultReminderTime;
    }
  }

  /// Saves whether the student allows the app to use their location.
  ///
  /// Only this yes/no choice is saved. The student's position is NEVER
  /// saved. Returns true if saved, or false if something failed.
  Future<bool> saveUseLocation(bool value) async {
    try {
      await _prefs.setBool(StorageKeys.useLocation, value);
      return true;
    } catch (error) {
      debugPrint('StorageService.saveUseLocation failed: $error');
      return false;
    }
  }

  /// Reads whether the student allows the app to use their location.
  ///
  /// Returns false (the private choice) when nothing is saved or when
  /// reading fails.
  Future<bool> loadUseLocation() async {
    try {
      return await _prefs.getBool(StorageKeys.useLocation) ?? false;
    } catch (error) {
      debugPrint('StorageService.loadUseLocation failed: $error');
      return false;
    }
  }

  /// Reads the ids of the places the student marked as favourites.
  ///
  /// Returns an empty list when nothing is saved or when reading fails.
  Future<List<String>> getFavouriteIds() async {
    try {
      final List<String>? ids =
          await _prefs.getStringList(StorageKeys.favouritePlaceIds);
      // `List.of` makes a normal list that can be changed safely.
      return List<String>.of(ids ?? <String>[]);
    } catch (error) {
      debugPrint('StorageService.getFavouriteIds failed: $error');
      return <String>[];
    }
  }

  /// Saves the ids of the favourite places, replacing the old list.
  ///
  /// Returns true if saved, or false if something failed.
  Future<bool> setFavouriteIds(List<String> ids) async {
    try {
      await _prefs.setStringList(StorageKeys.favouritePlaceIds, ids);
      return true;
    } catch (error) {
      debugPrint('StorageService.setFavouriteIds failed: $error');
      return false;
    }
  }

  /// Deletes the saved favourite place ids.
  ///
  /// Returns true if they were deleted (or there was nothing to delete), or
  /// false if something failed.
  Future<bool> clearFavouriteIds() async {
    try {
      await _prefs.remove(StorageKeys.favouritePlaceIds);
      return true;
    } catch (error) {
      debugPrint('StorageService.clearFavouriteIds failed: $error');
      return false;
    }
  }

  /// Adds 1 to the saved launch count and returns the new number.
  ///
  /// The first launch returns 1. If storage fails, it returns 0 so the
  /// caller knows the count could not be updated.
  Future<int> incrementLaunchCount() async {
    try {
      final int current = await _prefs.getInt(StorageKeys.launchCount) ?? 0;
      final int next = current + 1;
      await _prefs.setInt(StorageKeys.launchCount, next);
      return next;
    } catch (error) {
      debugPrint('StorageService.incrementLaunchCount failed: $error');
      return 0;
    }
  }

  /// Saves the current date and time as the "last visit".
  ///
  /// `toIso8601String()` turns a date into text like
  /// "2026-12-26T15:05:00.000", which is easy to store and read back.
  /// Returns true if saved, or false if something failed.
  Future<bool> saveLastVisit() async {
    try {
      await _prefs.setString(
        StorageKeys.lastVisit,
        DateTime.now().toIso8601String(),
      );
      return true;
    } catch (error) {
      debugPrint('StorageService.saveLastVisit failed: $error');
      return false;
    }
  }

  /// Reads the saved last visit.
  ///
  /// Returns null when nothing is saved, when the saved text is not a valid
  /// date (`tryParse` gives null instead of crashing), or when reading fails.
  Future<DateTime?> loadLastVisit() async {
    try {
      final String? text = await _prefs.getString(StorageKeys.lastVisit);
      if (text == null) {
        return null;
      }
      return DateTime.tryParse(text);
    } catch (error) {
      debugPrint('StorageService.loadLastVisit failed: $error');
      return null;
    }
  }

  /// Reads how many times the app has been opened.
  ///
  /// Returns 0 if nothing has been saved yet or if reading fails.
  Future<int> loadLaunchCount() async {
    try {
      return await _prefs.getInt(StorageKeys.launchCount) ?? 0;
    } catch (error) {
      debugPrint('StorageService.loadLaunchCount failed: $error');
      return 0;
    }
  }

  /// Deletes everything this app has saved (profile, settings and launch
  /// count).
  ///
  /// It only removes our own keys, listed in [StorageKeys.all].
  /// Returns true if the data was deleted, or false if something failed.
  Future<bool> clearAll() async {
    try {
      await _prefs.clear(allowList: StorageKeys.all);
      return true;
    } catch (error) {
      debugPrint('StorageService.clearAll failed: $error');
      return false;
    }
  }
}
