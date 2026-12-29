// storage_keys.dart
//
// The names (keys) used to save and load values on the phone.
// Storage works like a dictionary: each value is saved under a key, and we
// need the exact same key to read it back. Keeping every key here prevents
// typos and means a key is only ever written in one place.

/// A container for every storage key used by the app.
///
/// The private constructor stops anyone from creating an object of this
/// class; the keys are used directly, e.g. `StorageKeys.studentName`.
class StorageKeys {
  StorageKeys._();

  /// Key for the student's full name.
  static const String studentName = 'student_name';

  /// Key for the student's roll number.
  static const String rollNumber = 'roll_number';

  /// Key for the student's university email.
  static const String universityEmail = 'university_email';

  /// Key for the student's mobile number.
  static const String mobileNumber = 'mobile_number';

  /// Key for the student's department.
  static const String department = 'department';

  /// Key for the emergency contact number.
  static const String emergencyContact = 'emergency_contact';

  /// Key for the residency choice (Day Scholar or Hostel Resident).
  static const String residency = 'residency';

  /// Key for the list of chosen campus interests.
  static const String interests = 'interests';

  /// Key for the "class reminders" switch.
  static const String remindersOn = 'reminders_on';

  /// Key for the "university notices by email" switch.
  static const String emailNoticesOn = 'email_notices_on';

  /// Key for the hour of the daily class reminder (0 to 23).
  static const String reminderHour = 'reminder_hour';

  /// Key for the minute of the daily class reminder (0 to 59).
  static const String reminderMinute = 'reminder_minute';

  /// Key for the "Use my location" switch.
  static const String useLocation = 'use_location';

  /// Key for the list of favourite place ids (a list of text values).
  static const String favouritePlaceIds = 'favourite_place_ids';

  /// Key for the dark mode setting.
  static const String darkMode = 'dark_mode';

  /// Key for the date and time of the last visit (saved as ISO 8601 text).
  static const String lastVisit = 'last_visit';

  /// Key that says whether the student has completed registration.
  static const String isRegistered = 'is_registered';

  /// Key for how many times the app has been opened.
  static const String launchCount = 'launch_count';

  /// Every key above in one set.
  ///
  /// [StorageService.clearAll] uses this so it removes only our own data.
  static const Set<String> all = <String>{
    studentName,
    rollNumber,
    universityEmail,
    mobileNumber,
    department,
    emergencyContact,
    residency,
    interests,
    remindersOn,
    emailNoticesOn,
    reminderHour,
    reminderMinute,
    useLocation,
    favouritePlaceIds,
    darkMode,
    isRegistered,
    launchCount,
    lastVisit,
  };
}
