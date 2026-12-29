// validators.dart
//
// Reusable form validation rules.
//
// A validator is a function Flutter calls when the form is checked. It returns
// an error message (a String) when the input is wrong, or null when the input
// is fine. Keeping all rules here means screens stay short and the same rule
// can be reused on any form.

/// A collection of static validation methods for form fields.
///
/// The private constructor stops anyone from creating an object of this class;
/// the methods are used directly, e.g. `Validators.email(value)`.
class Validators {
  Validators._();

  // Letters, digits and hyphen only (used for roll numbers).
  static final RegExp _rollNumberPattern = RegExp(r'^[A-Za-z0-9-]+$');

  // Letters and spaces only (used for department names).
  static final RegExp _lettersAndSpacesPattern = RegExp(r'^[A-Za-z ]+$');

  // A simple email shape: something@something.domain
  static final RegExp _emailPattern = RegExp(
    r'^[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}$',
  );

  // Pakistani mobile format: "03" followed by 9 more digits (11 in total).
  static final RegExp _mobilePattern = RegExp(r'^03\d{9}$');

  /// Checks the full name: required, at least 3 characters.
  ///
  /// Valid:   "Ayesha Khan"
  /// Invalid: "" (empty), "Al" (too short)
  static String? fullName(String? value) {
    final String text = value?.trim() ?? '';
    if (text.isEmpty) return 'Full name is required';
    if (text.length < 3) return 'Full name must be at least 3 characters';
    return null;
  }

  /// Checks the roll number: required, 4 to 15 characters, and only letters,
  /// digits and hyphens.
  ///
  /// Valid:   "21-CS-042", "FA21BCS007"
  /// Invalid: "" (empty), "A-1" (too short), "21_CS_042" (underscore not
  ///          allowed), "21-CS-042-LONG-ROLL" (too long)
  static String? rollNumber(String? value) {
    final String text = value?.trim() ?? '';
    if (text.isEmpty) return 'Roll number is required';
    if (text.length < 4 || text.length > 15) {
      return 'Roll number must be 4 to 15 characters';
    }
    if (!_rollNumberPattern.hasMatch(text)) {
      return 'Use only letters, digits and hyphens';
    }
    return null;
  }

  /// Checks the department: required, at least 3 characters, and only
  /// letters and spaces.
  ///
  /// Valid:   "Computer Science", "Law"
  /// Invalid: "" (empty), "CS" (too short), "Computer Science 2" (digit not
  ///          allowed), "Arts & Design" (symbol not allowed)
  static String? department(String? value) {
    final String text = value?.trim() ?? '';
    if (text.isEmpty) return 'Department is required';
    if (text.length < 3) return 'Department must be at least 3 characters';
    if (!_lettersAndSpacesPattern.hasMatch(text)) {
      return 'Use only letters and spaces';
    }
    return null;
  }

  /// Checks the university email: required and in a valid email format.
  ///
  /// Valid:   "ayesha@umpk.edu.pk"
  /// Invalid: "" (empty), "ayesha.umpk.edu.pk" (no @), "ayesha@umpk" (no
  ///          domain ending)
  static String? email(String? value) {
    final String text = value?.trim() ?? '';
    if (text.isEmpty) return 'Email is required';
    if (!_emailPattern.hasMatch(text)) return 'Enter a valid email address';
    return null;
  }

  /// Checks the mobile number: required, exactly 11 digits, starting with 03.
  ///
  /// Valid:   "03001234567"
  /// Invalid: "" (empty), "0300123456" (only 10 digits), "04001234567" (does
  ///          not start with 03), "0300-1234567" (contains a hyphen)
  static String? mobileNumber(String? value) {
    final String text = value?.trim() ?? '';
    if (text.isEmpty) return 'Mobile number is required';
    if (!_mobilePattern.hasMatch(text)) {
      return 'Enter 11 digits starting with 03';
    }
    return null;
  }

  /// Checks the emergency contact number. It follows the same rule as the
  /// mobile number (11 digits starting with 03) and must also be different
  /// from the student's own number ([studentMobile]).
  ///
  /// Example with studentMobile = "03001234567":
  /// Valid:   "03111234567"
  /// Invalid: "" (empty), "0311123456" (only 10 digits), "03001234567" (same
  ///          as the student's own number)
  static String? emergencyContact(String? value, String? studentMobile) {
    final String text = value?.trim() ?? '';
    if (text.isEmpty) return 'Emergency contact number is required';
    if (!_mobilePattern.hasMatch(text)) {
      return 'Enter 11 digits starting with 03';
    }
    if (text == (studentMobile?.trim() ?? '')) {
      return 'Must be different from your own mobile number';
    }
    return null;
  }

  /// Checks that something was chosen (for radio buttons and dropdowns).
  ///
  /// Works with any type [T]. A null value means "nothing selected".
  ///
  /// Valid:   `Residency.dayScholar`
  /// Invalid: `null`
  static String? requiredSelection<T>(
    T? value, {
    String message = 'Please select an option',
  }) {
    return value == null ? message : null;
  }

  /// Checks that a confirmation checkbox is ticked.
  ///
  /// Valid:   `true`
  /// Invalid: `false` or `null`
  static String? mustBeChecked(
    bool? value, {
    String message = 'You must tick this box to continue',
  }) {
    return value == true ? null : message;
  }
}
