// campus_places.dart
//
// The list of places shown on the campus map.
//
// IMPORTANT: every place below is SAMPLE data. The coordinates are only
// approximate points close to 25.5253, 69.0159. Replace the names,
// descriptions and coordinates with the real ones later. (Tip: in Google
// Maps, press and hold on a spot to see its latitude and longitude.)

import '../models/campus_place.dart';

/// Holds the campus places.
///
/// The private constructor stops anyone from creating an object of this
/// class; the list is used directly, e.g. `CampusPlaces.all`.
class CampusPlaces {
  CampusPlaces._();

  /// Six sample places. Replace these with the real campus places later.
  static const List<CampusPlace> all = <CampusPlace>[
    CampusPlace(
      id: 'main_gate',
      name: 'Main Gate (sample)',
      category: 'Entrance',
      description: 'Sample description: the main entrance of the campus.',
      latitude: 25.5248,
      longitude: 69.0155,
    ),
    CampusPlace(
      id: 'library',
      name: 'Library (sample)',
      category: 'Academic',
      description: 'Sample description: books, quiet study areas and journals.',
      latitude: 25.5256,
      longitude: 69.0162,
    ),
    CampusPlace(
      id: 'it_department',
      name: 'IT Department (sample)',
      category: 'Academic',
      description: 'Sample description: computer labs and IT classrooms.',
      latitude: 25.5259,
      longitude: 69.0168,
    ),
    CampusPlace(
      id: 'cafeteria',
      name: 'Cafeteria (sample)',
      category: 'Food',
      description: 'Sample description: snacks, meals and drinks.',
      latitude: 25.5251,
      longitude: 69.0166,
    ),
    CampusPlace(
      id: 'mosque',
      name: 'Mosque (sample)',
      category: 'Facility',
      description: 'Sample description: the campus mosque.',
      latitude: 25.5262,
      longitude: 69.0157,
    ),
    CampusPlace(
      id: 'parking',
      name: 'Parking (sample)',
      category: 'Facility',
      description: 'Sample description: parking for cars and motorbikes.',
      latitude: 25.5245,
      longitude: 69.0162,
    ),
  ];
}
