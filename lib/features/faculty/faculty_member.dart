// faculty_member.dart
//
// A simple data class that groups the details of one faculty member.

/// The details of a single faculty member (a teacher).
class FacultyMember {
  /// Creates a faculty member. Every value is required.
  const FacultyMember({
    required this.name,
    required this.designation,
    required this.department,
    required this.phone,
    required this.email,
  });

  /// The full name, e.g. "Sample Faculty 1".
  final String name;

  /// The job title, e.g. "Professor" or "Lecturer".
  final String designation;

  /// The department they teach in, e.g. "Computer Science".
  final String department;

  /// Phone number used for calls and SMS, e.g. "03000000001".
  final String phone;

  /// Email address, e.g. "faculty1@example.com".
  final String email;
}
