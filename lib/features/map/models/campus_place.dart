// campus_place.dart
//
// A simple data class that groups the details of one place on the campus.

/// One place on the campus, such as the library or the cafeteria.
class CampusPlace {
  /// Creates a campus place. Every value is required.
  const CampusPlace({
    required this.id,
    required this.name,
    required this.category,
    required this.description,
    required this.latitude,
    required this.longitude,
  });

  /// A short unique code, e.g. "library". Used to tell places apart.
  final String id;

  /// The name shown to the student, e.g. "Library (sample)".
  final String name;

  /// The kind of place, e.g. "Academic", "Food" or "Facility".
  final String category;

  /// One or two sentences about the place.
  final String description;

  /// How far north (positive) or south (negative) the place is, in degrees.
  final double latitude;

  /// How far east (positive) or west (negative) the place is, in degrees.
  final double longitude;
}
