// faculty_data.dart
//
// The list of faculty members shown in the app.
//
// IMPORTANT: every entry below is FAKE sample data (example.com emails and
// 0300000000x phone numbers). Replace them with real details later.

import '../models/faculty_member.dart';

/// Holds the faculty list.
///
/// The private constructor stops anyone from creating an object of this
/// class; the list is used directly, e.g. `FacultyData.members`.
class FacultyData {
  FacultyData._();

  /// Six sample faculty members. Replace these with real people later.
  static const List<FacultyMember> members = <FacultyMember>[
    FacultyMember(
      name: 'Sample Faculty 1',
      designation: 'Professor',
      department: 'Sample Department A',
      phone: '03000000001',
      email: 'faculty1@example.com',
    ),
    FacultyMember(
      name: 'Sample Faculty 2',
      designation: 'Associate Professor',
      department: 'Sample Department A',
      phone: '03000000002',
      email: 'faculty2@example.com',
    ),
    FacultyMember(
      name: 'Sample Faculty 3',
      designation: 'Assistant Professor',
      department: 'Sample Department B',
      phone: '03000000003',
      email: 'faculty3@example.com',
    ),
    FacultyMember(
      name: 'Sample Faculty 4',
      designation: 'Lecturer',
      department: 'Sample Department B',
      phone: '03000000004',
      email: 'faculty4@example.com',
    ),
    FacultyMember(
      name: 'Sample Faculty 5',
      designation: 'Lecturer',
      department: 'Sample Department C',
      phone: '03000000005',
      email: 'faculty5@example.com',
    ),
    FacultyMember(
      name: 'Sample Faculty 6',
      designation: 'Visiting Lecturer',
      department: 'Sample Department C',
      phone: '03000000006',
      email: 'faculty6@example.com',
    ),
  ];
}
