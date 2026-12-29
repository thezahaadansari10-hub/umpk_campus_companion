// student_profile.dart
//
// A simple data class that groups all the details of one registered student.
// Passing one StudentProfile around is easier and safer than passing six
// separate values.

/// The saved details of a registered student.
class StudentProfile {
  /// Creates a student profile. Every value is required.
  const StudentProfile({
    required this.name,
    required this.rollNumber,
    required this.email,
    required this.mobile,
    required this.residency,
    required this.interests,
    this.department = '',
    this.emergencyContact = '',
  });

  /// The student's full name, e.g. "Ayesha Khan".
  final String name;

  /// The student's roll number, e.g. "21-CS-042".
  final String rollNumber;

  /// The student's university email.
  final String email;

  /// The student's mobile number, e.g. "03001234567".
  final String mobile;

  /// The residency choice as text: "Day Scholar" or "Hostel Resident".
  final String residency;

  /// The campus interests the student ticked, e.g. ["Sports", "Library"].
  final List<String> interests;

  /// The student's department, e.g. "Computer Science". Empty if not saved.
  final String department;

  /// The emergency contact number. Empty if not saved.
  final String emergencyContact;
}
