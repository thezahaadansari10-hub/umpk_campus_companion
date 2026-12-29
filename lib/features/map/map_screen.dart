// map_screen.dart
//
// The Campus Map screen. It shows a Google map with a marker for every campus
// place, a draggable "Nearby Places" list, category filters, a live "on
// campus" chip, a "Follow me" mode, a line to the selected place, a 300 metre
// campus circle and a Directions button.
//
// The map works even if the student never allows location. Location is only
// used when the student has switched "Use my location" on in Settings, and
// live tracking only runs while "Follow me" is on and the app is visible.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart' show Position;
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../core/constants/app_constants.dart';
import '../../core/services/launcher_service.dart';
import '../../core/services/location_service.dart';
import '../../core/services/notification_service.dart';
import '../../core/services/storage_service.dart';
import '../../core/utils/distance_formatter.dart';
import '../../core/utils/speed_formatter.dart';
import 'data/campus_places.dart';
import 'map_styles.dart';
import 'models/campus_place.dart';

/// One row of the places list: a place and its distance from the student.
///
/// [distance] is in metres, or null while the student's position is unknown.
class _PlaceEntry {
  /// Creates an entry for [place] with an optional [distance].
  const _PlaceEntry(this.place, this.distance);

  /// The campus place.
  final CampusPlace place;

  /// The distance from the student in metres, or null if not known yet.
  final double? distance;
}

/// The campus map screen.
///
/// It is a [StatefulWidget] because the student's position, the selected
/// place and the chosen filter change while the screen is used.
class MapScreen extends StatefulWidget {
  /// Creates the map screen.
  const MapScreen({super.key});

  /// Creates the object that stores this screen's changing data.
  @override
  State<MapScreen> createState() => _MapScreenState();
}

/// Holds the map controller and the screen's data, and builds the screen.
class _MapScreenState extends State<MapScreen> with WidgetsBindingObserver {
  // How close the map starts (bigger number = closer). 16 shows streets.
  static const double _startZoom = 16;

  // How close the map moves when it jumps to the student or to a place.
  static const double _focusZoom = 17;

  // If no new position arrives for this long, the speed is shown as 0. Live
  // tracking only reports a position after 10 metres of movement, so a long
  // silence means the student is standing still or moving very slowly.
  static const Duration _speedStaleAfter = Duration(seconds: 15);

  // Sizes of the bottom sheet as a fraction (0 to 1) of the screen height.
  static const double _sheetMinSize = 0.12;
  static const double _sheetInitialSize = 0.35;
  static const double _sheetMaxSize = 0.85;

  // The service that reads the student's "Use my location" choice.
  final StorageService _storage = StorageService();

  // Whether the student allows the app to use their location. While it is
  // false, the map never asks for the permission and shows no distances.
  bool _useLocation = false;

  // True once the saved choice has been read, so the "turned off" hint is
  // not shown for a split second while loading.
  bool _isPreferenceLoaded = false;

  // The remote control of the map. It is null until the map is ready.
  GoogleMapController? _mapController;

  // Lets us collapse the bottom sheet from code.
  final DraggableScrollableController _sheetController =
      DraggableScrollableController();

  // The current height of the sheet. The "My location" button listens to it
  // so it can ride on top of the sheet instead of being hidden by it.
  final ValueNotifier<double> _sheetExtent =
      ValueNotifier<double>(_sheetInitialSize);

  // Where the camera starts: the first campus place.
  late final CameraPosition _initialCamera;

  // The category names for the filter chips (each name once).
  late final List<String> _categories;

  // True while we are waiting for the phone to find the student's location.
  bool _isLocating = false;

  // True once the student has allowed location. It turns the blue dot on.
  // It stays false until the student presses the button, so the permission
  // is never asked when the screen opens.
  bool _myLocationEnabled = false;

  // Becomes ready when the map has been created. "Show all places" waits for
  // it, so it never tries to move a map that does not exist yet.
  final Completer<GoogleMapController> _mapReady =
      Completer<GoogleMapController>();

  // True while the student wants the camera to follow them ("Follow me").
  bool _followMe = false;

  // Counts every start or stop of live tracking. A start that finishes late
  // checks it, so an old request cannot undo a newer choice.
  int _trackingRequest = 0;

  // The id of the place the student wants an arrival alert for, or null if
  // no alert is on. Only one alert can be on at a time, and it is only kept
  // in memory (it is gone when the screen closes).
  String? _arrivalAlertPlaceId;

  // True if the student allowed notifications when the alert was switched
  // on. If false, the arrival message only appears inside the app.
  bool _notificationsAllowed = false;

  // True until the first live position of a "Follow me" session arrives. The
  // first move also zooms in; later moves keep the student's own zoom.
  bool _isFirstFollowFix = true;

  // The latest speed in metres per second from live tracking, or null when
  // tracking is off. It is only kept in memory and is never saved or sent.
  double? _speedMetresPerSecond;

  // Resets the speed to 0 when no new position arrives for a while.
  Timer? _speedResetTimer;

  // The ids of the places the student marked as favourites.
  Set<String> _favouriteIds = <String>{};

  // True while only the favourite places are shown (the "Favourites" chip).
  bool _showOnlyFavourites = false;

  // Whether the student is inside the campus circle, or null if unknown.
  bool? _onCampus;

  // How the map is drawn: the normal street map, or a satellite photo.
  // It is only kept in memory, so the map starts as "normal" each time.
  MapType _mapType = MapType.normal;

  // The student's position, or null until it is known.
  LatLng? _studentPoint;

  // The distance in metres from the student to each place, by place id.
  // Empty until the student's position is known.
  Map<String, double?> _distances = <String, double?>{};

  // The chosen category filter. Null means "All".
  String? _selectedCategory;

  // The id of the place the student tapped, or null if none.
  String? _selectedPlaceId;

  /// Runs once when the screen opens: prepare the camera and the categories.
  @override
  void initState() {
    super.initState();

    // Lets us hear when the app goes to the background and comes back.
    WidgetsBinding.instance.addObserver(this);

    final CampusPlace first = CampusPlaces.all.first;
    _initialCamera = CameraPosition(
      target: LatLng(first.latitude, first.longitude),
      zoom: _startZoom,
    );

    // A Set keeps each name only once; the order of the places is kept.
    _categories = CampusPlaces.all
        .map((CampusPlace place) => place.category)
        .toSet()
        .toList();

    _loadPreference();
    _loadFavourites();
  }

  /// Reads the student's "Use my location" choice from storage.
  ///
  /// This only reads a yes/no value. It never asks for the permission.
  Future<void> _loadPreference() async {
    final bool useLocation = await _storage.loadUseLocation();

    // Check `mounted` after the `await`: the screen may have closed.
    if (!mounted) {
      return;
    }
    setState(() {
      _useLocation = useLocation;
      _isPreferenceLoaded = true;
    });
  }

  /// Reads the saved favourite places from storage.
  ///
  /// Saved ids that no longer match a campus place are ignored.
  Future<void> _loadFavourites() async {
    final List<String> saved = await _storage.getFavouriteIds();

    // Check `mounted` after the `await`: the screen may have closed.
    if (!mounted) {
      return;
    }
    final Set<String> known =
        CampusPlaces.all.map((CampusPlace place) => place.id).toSet();
    setState(() {
      _favouriteIds = saved.where(known.contains).toSet();
    });
  }

  /// Adds the place to the favourites, or removes it if it is already there,
  /// and saves the list straight away.
  ///
  /// The star changes at once. If saving fails, only this place is put back
  /// and the student is told.
  Future<void> _toggleFavourite(CampusPlace place) async {
    final bool wasFavourite = _favouriteIds.contains(place.id);

    setState(() {
      final Set<String> updated = Set<String>.of(_favouriteIds);
      if (wasFavourite) {
        updated.remove(place.id);
      } else {
        updated.add(place.id);
      }
      _favouriteIds = updated;

      // If only favourites are shown, a place that was just removed
      // disappears, so it can no longer be the selected place.
      if (wasFavourite && _showOnlyFavourites && _selectedPlaceId == place.id) {
        _selectedPlaceId = null;
      }
    });

    final bool saved = await _storage.setFavouriteIds(_favouriteIds.toList());

    // Check `mounted` after the `await` before touching the screen.
    if (!mounted) {
      return;
    }
    if (!saved) {
      // Undo only this change, so other quick changes are not lost.
      setState(() {
        final Set<String> restored = Set<String>.of(_favouriteIds);
        if (wasFavourite) {
          restored.add(place.id);
        } else {
          restored.remove(place.id);
        }
        _favouriteIds = restored;
      });
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Could not save your favourites. Please try again.'),
          ),
        );
    }
  }

  /// Asks the student to confirm clearing all favourites.
  ///
  /// Returns true only if the student taps "Clear". Cancel, or tapping
  /// outside the dialog, returns false.
  Future<bool> _confirmClearFavourites() async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        final ColorScheme colors = Theme.of(dialogContext).colorScheme;
        return AlertDialog(
          title: const Text('Clear favourites'),
          content: const Text(
            'This will remove all your favourite places. Continue?',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            // Red button so the student notices this removes everything.
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: FilledButton.styleFrom(
                backgroundColor: colors.error,
                foregroundColor: colors.onError,
              ),
              child: const Text('Clear'),
            ),
          ],
        );
      },
    );
    // A null result (dialog dismissed) counts as "do not clear".
    return confirmed ?? false;
  }

  /// Runs when the "Clear favourites" button is tapped.
  ///
  /// Steps: confirm -> delete the saved ids -> update the list and the map.
  /// If deleting fails, nothing changes and the student is told.
  Future<void> _onClearFavouritesPressed() async {
    if (_favouriteIds.isEmpty) {
      return;
    }

    final bool confirmed = await _confirmClearFavourites();

    // Check `mounted` after every `await` (the screen may have closed).
    if (!mounted) {
      return;
    }
    if (!confirmed) {
      return;
    }

    final bool cleared = await _storage.clearFavouriteIds();
    if (!mounted) {
      return;
    }

    if (!cleared) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Could not clear your favourites. Please try again.'),
          ),
        );
      return;
    }

    // Update the screen: no stars, no yellow markers. If only favourites
    // were shown, go back to showing all places, so the list and the map are
    // not left empty.
    setState(() {
      _favouriteIds = <String>{};
      _showOnlyFavourites = false;
    });
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(content: Text('Your favourites have been cleared')),
      );
  }

  /// Cleans up when the screen closes.
  ///
  /// It stops live tracking (the GPS must not keep running for a closed
  /// screen) and stops listening to the app lifecycle.
  ///
  /// The package's [GoogleMap] widget calls `controller.dispose()` by itself
  /// when it is removed (its changelog says so). Calling it again here would
  /// dispose it twice, so we only forget our copy. The sheet controller and
  /// the notifier are ours, so we dispose them.
  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(LocationService.stopTracking());
    _speedResetTimer?.cancel();
    _mapController = null;
    _sheetController.dispose();
    _sheetExtent.dispose();
    super.dispose();
  }

  /// The place the student selected, or null if none is selected.
  CampusPlace? get _selectedPlace {
    for (final CampusPlace place in CampusPlaces.all) {
      if (place.id == _selectedPlaceId) {
        return place;
      }
    }
    return null;
  }

  /// Works out the distance from [student] to every campus place.
  ///
  /// It uses [LocationService.distanceInMetres]. The result maps a place id
  /// to its distance in metres (or null if that one calculation failed).
  Map<String, double?> _calculateDistances(LatLng student) {
    final Map<String, double?> result = <String, double?>{};
    for (final CampusPlace place in CampusPlaces.all) {
      result[place.id] = LocationService.distanceInMetres(
        student,
        LatLng(place.latitude, place.longitude),
      );
    }
    return result;
  }

  /// Builds the rows of the places list.
  ///
  /// Steps: keep only the places in the chosen category -> attach each
  /// place's distance -> if the student's position is known, sort from the
  /// nearest to the farthest. Places whose distance could not be worked out
  /// go to the end. Before the position is known the original order is kept.
  List<_PlaceEntry> _buildEntries() {
    final List<_PlaceEntry> entries = CampusPlaces.all
        .where((CampusPlace place) {
          // With the "Favourites" chip on, only favourite places pass.
          if (_showOnlyFavourites && !_favouriteIds.contains(place.id)) {
            return false;
          }
          return _selectedCategory == null ||
              place.category == _selectedCategory;
        })
        .map((CampusPlace place) => _PlaceEntry(place, _distances[place.id]))
        .toList();

    if (_studentPoint != null) {
      entries.sort((_PlaceEntry a, _PlaceEntry b) {
        final double? distanceA = a.distance;
        final double? distanceB = b.distance;
        if (distanceA == null && distanceB == null) {
          return 0;
        }
        if (distanceA == null) {
          return 1;
        }
        if (distanceB == null) {
          return -1;
        }
        return distanceA.compareTo(distanceB);
      });
    }
    return entries;
  }

  /// Makes a marker for each place in [places].
  ///
  /// Tapping a marker opens an info window (name as title, category as the
  /// small text) and selects that place for the Directions button.
  Set<Marker> _buildMarkers(List<CampusPlace> places) {
    return places.map((CampusPlace place) {
      final bool isFavourite = _favouriteIds.contains(place.id);
      return Marker(
        markerId: MarkerId(place.id),
        position: LatLng(place.latitude, place.longitude),
        // Favourites get a yellow marker; the others keep the normal red.
        icon: isFavourite
            ? BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueYellow)
            : BitmapDescriptor.defaultMarker,
        // An info window can only hold text, so a favourite is marked with a
        // star in the small text. (The star button is in the sheet.)
        infoWindow: InfoWindow(
          title: place.name,
          snippet: isFavourite ? '${place.category} · ★ Favourite' : place.category,
        ),
        onTap: () => setState(() => _selectedPlaceId = place.id),
      );
    }).toSet();
  }

  /// Runs when a category chip is tapped. A null [category] means "All".
  ///
  /// It also clears the selected place if the new filter hides it.
  void _onCategorySelected(String? category) {
    setState(() {
      _selectedCategory = category;
      // A category and the Favourites chip are separate choices.
      _showOnlyFavourites = false;

      final CampusPlace? selected = _selectedPlace;
      if (selected != null &&
          category != null &&
          selected.category != category) {
        _selectedPlaceId = null;
      }
    });
  }

  /// Runs when the "Favourites" chip is tapped.
  ///
  /// While it is on, the list and the map show only favourite places. It
  /// replaces the category choice, and clears the selected place if that
  /// place is not a favourite.
  void _onFavouritesSelected(bool selected) {
    setState(() {
      _showOnlyFavourites = selected;
      if (selected) {
        _selectedCategory = null;
        if (_selectedPlaceId != null &&
            !_favouriteIds.contains(_selectedPlaceId)) {
          _selectedPlaceId = null;
        }
      }
    });
  }

  /// Runs when a place in the list is tapped.
  ///
  /// It selects the place, lowers the sheet so the map is visible, moves the
  /// camera to the place and opens its marker's info window.
  Future<void> _onPlaceTapped(CampusPlace place) async {
    setState(() => _selectedPlaceId = place.id);
    _collapseSheet();

    await _moveCameraTo(LatLng(place.latitude, place.longitude));

    // Check `mounted` after the `await`: the screen may have closed.
    if (!mounted) {
      return;
    }
    try {
      await _mapController?.showMarkerInfoWindow(MarkerId(place.id));
    } catch (error) {
      debugPrint('MapScreen._onPlaceTapped failed: $error');
    }
  }

  /// Lowers the bottom sheet if it is higher than its target height.
  ///
  /// The target is the starting height, or the smallest height when [fully]
  /// is true (so the whole map is visible).
  void _collapseSheet({bool fully = false}) {
    final double target = fully ? _sheetMinSize : _sheetInitialSize;
    if (_sheetController.isAttached && _sheetController.size > target) {
      _sheetController.animateTo(
        target,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  }

  /// Runs when the map type button is pressed.
  ///
  /// It switches between the normal street map and the satellite photo map.
  void _toggleMapType() {
    setState(() {
      _mapType = _mapType == MapType.normal
          ? MapType.satellite
          : MapType.normal;
    });
  }

  /// Runs when the "My location" button is pressed.
  ///
  /// Steps: show the spinner -> ask [LocationService] for the position (it
  /// also asks for permission) -> on success, turn on the blue dot, work out
  /// all the distances and move the camera -> on failure, explain the
  /// problem.
  Future<void> _onMyLocationPressed() async {
    // The button is hidden when the choice is off; this is a second guard so
    // the permission can never be requested while the choice is off.
    if (_isLocating || !_useLocation) {
      return;
    }
    setState(() => _isLocating = true);

    final LocationResult result = await LocationService.getCurrentPosition();

    // Check `mounted` after the `await`. The student may have left this
    // screen while we waited, and a closed screen must not be touched.
    if (!mounted) {
      return;
    }

    if (result is LocationSuccess) {
      final LatLng student = LatLng(
        result.position.latitude,
        result.position.longitude,
      );

      setState(() {
        _isLocating = false;
        _myLocationEnabled = true;
        _applyPosition(result.position);
      });

      await _moveCameraTo(student);
    } else if (result is LocationFailure) {
      setState(() => _isLocating = false);
      _showFailure(result);
    }
  }

  /// Slides the camera smoothly to [target].
  ///
  /// It does nothing if the map is not ready. Errors (for example the screen
  /// closing during the animation) are caught, so they cannot crash the app.
  Future<void> _moveCameraTo(LatLng target) async {
    final GoogleMapController? controller = _mapController;
    if (controller == null) {
      return;
    }
    try {
      await controller.animateCamera(
        CameraUpdate.newLatLngZoom(target, _focusZoom),
      );
    } catch (error) {
      debugPrint('MapScreen._moveCameraTo failed: $error');
    }
  }

  /// Runs when the "Directions" button is pressed (normal directions).
  Future<void> _onDirectionsPressed() => _openDirections(walking: false);

  /// Runs when the "Walk there" button is pressed (walking directions).
  Future<void> _onWalkPressed() => _openDirections(walking: true);

  /// Opens Google Maps with directions to the selected place.
  ///
  /// If [walking] is true the route is for walking. If it fails, a SnackBar
  /// tells the student.
  Future<void> _openDirections({required bool walking}) async {
    final CampusPlace? place = _selectedPlace;
    if (place == null) {
      return;
    }

    final bool opened = await LauncherService.openDirections(
      place.latitude,
      place.longitude,
      walking: walking,
    );

    // Check `mounted` after the `await` before using `context`.
    if (!mounted) {
      return;
    }
    if (!opened) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Could not open directions. Please try again.'),
          ),
        );
    }
  }

  /// Tells the student why their location could not be found.
  ///
  /// When the permission is blocked for good, the message also has an
  /// "Open settings" button, because that is the only way to fix it.
  void _showFailure(LocationFailure failure) {
    final bool canOpenSettings =
        failure.reason == LocationFailureReason.deniedForever;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 8),
          content: Text(failure.message),
          action: canOpenSettings
              ? SnackBarAction(
                  label: 'Open settings',
                  onPressed: () => LocationService.openAppSettings(),
                )
              : null,
        ),
      );
  }

  /// The centre of the campus: the first campus place.
  LatLng get _campusCentre {
    final CampusPlace first = CampusPlaces.all.first;
    return LatLng(first.latitude, first.longitude);
  }

  /// Remembers a new position of the student and updates what depends on it.
  ///
  /// It works out the distance to every place (so the list and the live
  /// distance stay up to date) and whether the student is inside the campus
  /// circle. The position is only used for these calculations; it is not
  /// kept. Call it inside `setState`.
  void _applyPosition(Position position) {
    _studentPoint = LatLng(position.latitude, position.longitude);
    _distances = _calculateDistances(_studentPoint!);
    _onCampus = LocationService.isInsideArea(
      position,
      _campusCentre,
      AppConstants.onCampusRadiusMetres,
    );
  }

  /// The place that has an arrival alert, or null if no alert is on.
  CampusPlace? get _alertPlace {
    for (final CampusPlace place in CampusPlaces.all) {
      if (place.id == _arrivalAlertPlaceId) {
        return place;
      }
    }
    return null;
  }

  /// True when live tracking is needed: "Follow me" is on or an arrival
  /// alert is on, and the student allows location. When nothing needs it,
  /// the GPS is switched off to save battery.
  bool get _isTrackingWanted {
    return _useLocation && (_followMe || _arrivalAlertPlaceId != null);
  }

  /// Runs when the app goes to the background or comes back.
  ///
  /// Live tracking keeps the GPS on, so it is stopped when the app is no
  /// longer visible (this is why alerts only work while the app is open).
  /// When the app returns and tracking is still wanted, it is started again.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
        _clearSpeed();
        unawaited(LocationService.stopTracking());
      case AppLifecycleState.resumed:
        if (_isTrackingWanted && !LocationService.isTracking) {
          unawaited(_startTracking());
        }
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
        // Nothing to do: "inactive" also happens for system pop-ups.
        break;
    }
  }

  /// Starts or stops live tracking so that it matches what is wanted.
  ///
  /// Call it after "Follow me" or an arrival alert is switched on or off.
  Future<void> _updateTracking() async {
    if (_isTrackingWanted) {
      if (!LocationService.isTracking) {
        await _startTracking();
      }
    } else {
      _trackingRequest++;
      _clearSpeed();
      await LocationService.stopTracking();
    }
  }

  /// Runs when the "Follow me" chip is tapped.
  ///
  /// Turning it on makes the camera follow the student; turning it off stops
  /// the following (and the GPS too, unless an arrival alert still needs it).
  Future<void> _onFollowMeChanged(bool turnOn) async {
    // The chip is only shown when "Use my location" is on; this is a second
    // guard so tracking can never start while the choice is off.
    if (!_useLocation) {
      return;
    }

    setState(() => _followMe = turnOn);

    if (turnOn) {
      _isFirstFollowFix = true;
      // If we already know where the student is, move there straight away.
      final LatLng? known = _studentPoint;
      if (known != null) {
        unawaited(_followCamera(known));
      }
    }
    await _updateTracking();
  }

  /// Starts live tracking and handles the result.
  ///
  /// If tracking cannot start, [_onTrackingError] has already told the
  /// student why, and "Follow me" and the alert are switched off here.
  Future<void> _startTracking() async {
    final int request = ++_trackingRequest;

    final bool started = await LocationService.startTracking(
      _onTrackedPosition,
      _onTrackingError,
    );

    // Check `mounted` after the `await`. If the screen closed meanwhile,
    // make sure the GPS is off.
    if (!mounted) {
      await LocationService.stopTracking();
      return;
    }
    // The student changed something else while we were starting.
    if (request != _trackingRequest) {
      return;
    }
    if (!started) {
      setState(() {
        _followMe = false;
        _arrivalAlertPlaceId = null;
      });
    }
  }

  /// Runs every time the phone reports a new position (about every 10 m).
  ///
  /// It updates the blue dot, the distances, the line and the campus chip.
  /// It slides the camera if "Follow me" is on, and checks whether the
  /// student has arrived at the place that has an alert.
  void _onTrackedPosition(Position position) {
    // A late position can arrive after the screen closed or after tracking
    // was switched off. Ignore it, so setState is never called then.
    if (!mounted || !_isTrackingWanted) {
      return;
    }

    // Is the student within 50 metres of the place with an alert?
    CampusPlace? arrivedAt;
    final CampusPlace? alertPlace = _alertPlace;
    if (alertPlace != null &&
        LocationService.isInsideArea(
          position,
          LatLng(alertPlace.latitude, alertPlace.longitude),
          AppConstants.arrivalRadiusMetres,
        )) {
      arrivedAt = alertPlace;
    }

    setState(() {
      _myLocationEnabled = true;
      _applyPosition(position);
      // Keep the speed for the speed chip (metres per second).
      _speedMetresPerSecond = position.speed;
      // The alert works once only, so it is switched off before anything
      // else can happen.
      if (arrivedAt != null) {
        _arrivalAlertPlaceId = null;
      }
    });

    _restartSpeedTimer();

    if (_followMe) {
      unawaited(_followCamera(LatLng(position.latitude, position.longitude)));
    }
    if (arrivedAt != null) {
      unawaited(_announceArrival(arrivedAt));
      // The alert is finished; stop the GPS if nothing else needs it.
      unawaited(_updateTracking());
    }
  }

  /// Tells the student that they have arrived at [place].
  ///
  /// It shows a SnackBar and, if notifications were allowed when the alert
  /// was switched on, a notification too. Nothing is shown if the student's
  /// "Use my location" choice is off: the saved choice is read again right
  /// now, so even an out-of-date screen can never notify against it.
  Future<void> _announceArrival(CampusPlace place) async {
    final bool locationAllowed = await _storage.loadUseLocation();

    // Check `mounted` after the `await`: the screen may have closed.
    if (!mounted || !locationAllowed) {
      return;
    }

    final String message = 'You have arrived at ${place.name}';
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));

    if (_notificationsAllowed) {
      // Only the place name is sent to the notification, never a position.
      await NotificationService.showNow('UMPK Campus Companion', message);
    }
  }

  /// Runs when the "Alert me when I arrive" switch is changed for [place].
  ///
  /// Turning it on asks for the notification permission (this is the moment
  /// the student starts using a notification feature), then starts live
  /// tracking. Turning it off stops tracking if nothing else needs it.
  Future<void> _onArrivalAlertChanged(CampusPlace place, bool turnOn) async {
    // The switch is only shown when "Use my location" is on; this is a
    // second guard.
    if (!_useLocation) {
      return;
    }

    if (!turnOn) {
      setState(() => _arrivalAlertPlaceId = null);
      await _updateTracking();
      return;
    }

    // Move the switch straight away.
    setState(() => _arrivalAlertPlaceId = place.id);

    final bool allowed = await NotificationService.requestPermission();

    // Check `mounted` after the `await`, and check the alert was not
    // changed while the pop-up was open.
    if (!mounted || _arrivalAlertPlaceId != place.id) {
      return;
    }
    _notificationsAllowed = allowed;

    if (!allowed) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'Notifications are turned off, so the alert will only appear '
              'inside the app.',
            ),
          ),
        );
    }

    await _updateTracking();
  }

  /// Runs when live tracking cannot start or stops because of a problem.
  ///
  /// Tracking is already stopped by [LocationService]; here "Follow me" and
  /// the arrival alert are switched off and the student is told why.
  void _onTrackingError(LocationFailure failure) {
    if (!mounted) {
      return;
    }
    _clearSpeed();
    setState(() {
      _followMe = false;
      _arrivalAlertPlaceId = null;
    });
    _showFailure(failure);
  }

  /// Slides the camera to the student while "Follow me" is on.
  ///
  /// The first move also zooms in. Later moves keep the zoom the student
  /// chose. Errors are caught, so they cannot crash the app.
  Future<void> _followCamera(LatLng student) async {
    final GoogleMapController? controller = _mapController;
    if (controller == null) {
      return;
    }
    final CameraUpdate update = _isFirstFollowFix
        ? CameraUpdate.newLatLngZoom(student, _focusZoom)
        : CameraUpdate.newLatLng(student);
    _isFirstFollowFix = false;

    try {
      await controller.animateCamera(update);
    } catch (error) {
      debugPrint('MapScreen._followCamera failed: $error');
    }
  }

  /// Works out the smallest box that contains every place in [places].
  ///
  /// The south-west corner holds the smallest latitude and the smallest
  /// longitude. The north-east corner holds the largest of each. (South is a
  /// smaller latitude; west is a smaller longitude.) [places] must not be
  /// empty.
  LatLngBounds _boundsFor(List<CampusPlace> places) {
    double south = places.first.latitude;
    double north = places.first.latitude;
    double west = places.first.longitude;
    double east = places.first.longitude;

    for (final CampusPlace place in places) {
      if (place.latitude < south) {
        south = place.latitude;
      }
      if (place.latitude > north) {
        north = place.latitude;
      }
      if (place.longitude < west) {
        west = place.longitude;
      }
      if (place.longitude > east) {
        east = place.longitude;
      }
    }

    return LatLngBounds(
      southwest: LatLng(south, west),
      northeast: LatLng(north, east),
    );
  }

  /// Runs when "Show all places" is tapped.
  ///
  /// It lowers the sheet, waits until the map exists, then zooms the camera
  /// so every visible marker fits on the screen.
  Future<void> _showAllPlaces() async {
    final List<CampusPlace> places = _buildEntries()
        .map((_PlaceEntry entry) => entry.place)
        .toList();
    if (places.isEmpty) {
      return;
    }

    // Lower the sheet so it does not cover the markers.
    _collapseSheet(fully: true);

    // Wait until the map has been created.
    final GoogleMapController controller = await _mapReady.future;

    // Check `mounted` after the `await`: the screen may have closed.
    if (!mounted) {
      return;
    }

    final LatLngBounds bounds = _boundsFor(places);
    final bool isOnePoint = bounds.southwest.latitude ==
            bounds.northeast.latitude &&
        bounds.southwest.longitude == bounds.northeast.longitude;

    try {
      if (isOnePoint) {
        // A box with no size cannot be fitted, so just zoom to the point.
        await controller.animateCamera(
          CameraUpdate.newLatLngZoom(bounds.southwest, _focusZoom),
        );
      } else {
        // 80 is the empty space (in pixels) kept around the markers.
        await controller.animateCamera(
          CameraUpdate.newLatLngBounds(bounds, 80),
        );
      }
    } catch (error) {
      debugPrint('MapScreen._showAllPlaces failed: $error');
    }
  }

  /// Makes the line from the student to the selected place.
  ///
  /// The line is dashed because it is a straight line, not a road route. It
  /// only exists while location is on, the student's position is known and a
  /// place is selected. It is redrawn on every new position.
  Set<Polyline> _buildPolylines() {
    final CampusPlace? selected = _selectedPlace;
    final LatLng? student = _studentPoint;
    if (!_useLocation || selected == null || student == null) {
      return <Polyline>{};
    }

    return <Polyline>{
      Polyline(
        polylineId: const PolylineId('to_selected_place'),
        points: <LatLng>[student, LatLng(selected.latitude, selected.longitude)],
        width: 4,
        color: Colors.deepOrange,
        patterns: <PatternItem>[PatternItem.dash(20), PatternItem.gap(10)],
      ),
    };
  }

  /// Makes the green circle around the main campus place.
  ///
  /// Its radius is the same 300 metres used to decide "on campus".
  Set<Circle> _buildCircles() {
    return <Circle>{
      Circle(
        circleId: const CircleId('campus_area'),
        center: _campusCentre,
        radius: AppConstants.onCampusRadiusMetres,
        fillColor: Colors.green.withValues(alpha: 0.2),
        strokeColor: Colors.green,
        strokeWidth: 2,
      ),
    };
  }

  /// Starts (or restarts) the timer that resets the speed to 0.
  ///
  /// It is called after every new position. If no further position arrives
  /// within [_speedStaleAfter], the student has stopped, so the speed is set
  /// to 0 instead of showing an old, out-of-date speed.
  void _restartSpeedTimer() {
    _speedResetTimer?.cancel();
    _speedResetTimer = Timer(_speedStaleAfter, () {
      // The screen may have closed, or tracking may have stopped, while the
      // timer was waiting.
      if (!mounted || _speedMetresPerSecond == null) {
        return;
      }
      setState(() => _speedMetresPerSecond = 0);
    });
  }

  /// Forgets the speed and stops its timer.
  ///
  /// Used when tracking stops, so no old speed stays on the screen.
  void _clearSpeed() {
    _speedResetTimer?.cancel();
    _speedResetTimer = null;
    if (mounted && _speedMetresPerSecond != null) {
      setState(() => _speedMetresPerSecond = null);
    }
  }

  /// Builds the speed chip, or null while live tracking is off.
  ///
  /// The speed comes from the GPS in metres per second and is shown in
  /// km/h. A speed that cannot be trusted (for example a negative number)
  /// shows "not available" instead of a wrong number. Zero shows "0 km/h".
  Widget? _buildSpeedChip(ThemeData theme) {
    final double? metresPerSecond = _speedMetresPerSecond;
    if (metresPerSecond == null) {
      return null;
    }

    final String text =
        SpeedFormatter.format(metresPerSecond) ?? 'not available';

    return Chip(
      avatar: const Icon(Icons.speed, size: 20),
      label: Text(
        'Speed: $text',
        style: theme.textTheme.labelLarge?.copyWith(
          fontWeight: FontWeight.w600,
        ),
      ),
      backgroundColor: theme.colorScheme.surface,
      side: BorderSide.none,
      elevation: 3,
      shadowColor: Colors.black,
    );
  }

  /// Picks an icon that matches a place category.
  IconData _iconForCategory(String category) {
    switch (category) {
      case 'Entrance':
        return Icons.door_front_door_outlined;
      case 'Academic':
        return Icons.school_outlined;
      case 'Food':
        return Icons.restaurant_outlined;
      case 'Facility':
        return Icons.apartment_outlined;
      default:
        return Icons.place_outlined;
    }
  }

  /// Builds the "on campus" chip, or null if the student's position is not
  /// known yet.
  ///
  /// It changes live: "You are on campus" inside the circle (decided by
  /// `isInsideArea`), otherwise the distance to the main campus place.
  Widget? _buildCampusChip(ThemeData theme) {
    final bool? onCampus = _onCampus;
    if (onCampus == null) {
      return null;
    }

    final ColorScheme colors = theme.colorScheme;
    final CampusPlace first = CampusPlaces.all.first;
    final double? distance = _distances[first.id];
    final Color foreground =
        onCampus ? colors.onPrimaryContainer : colors.onSurface;

    String text;
    if (onCampus) {
      text = 'You are on campus';
    } else if (distance != null) {
      text = 'You are ${DistanceFormatter.format(distance)} from ${first.name}';
    } else {
      text = 'You are off campus';
    }

    return Chip(
      avatar: Icon(
        onCampus ? Icons.check_circle_outline : Icons.directions_walk,
        size: 20,
        color: foreground,
      ),
      label: Text(
        text,
        style: theme.textTheme.labelLarge?.copyWith(
          color: foreground,
          fontWeight: FontWeight.w600,
        ),
      ),
      backgroundColor: onCampus ? colors.primaryContainer : colors.surface,
      side: BorderSide.none,
      elevation: 3,
      shadowColor: Colors.black,
    );
  }

  /// Builds the "Follow me" chip. It is selected while the camera follows
  /// the student.
  Widget _buildFollowChip(ColorScheme colors) {
    return FilterChip(
      avatar: Icon(
        _followMe ? Icons.navigation : Icons.navigation_outlined,
        size: 20,
      ),
      label: const Text('Follow me'),
      tooltip: 'Keep the map centred on you',
      selected: _followMe,
      // The icon already shows the state, so hide the tick mark.
      showCheckmark: false,
      backgroundColor: colors.surface,
      selectedColor: colors.primaryContainer,
      elevation: 3,
      shadowColor: Colors.black,
      onSelected: (bool selected) {
        unawaited(_onFollowMeChanged(selected));
      },
    );
  }

  /// Builds the "Show all places" chip, which zooms out to show every
  /// marker.
  Widget _buildShowAllChip(ColorScheme colors) {
    return ActionChip(
      avatar: const Icon(Icons.zoom_out_map, size: 20),
      label: const Text('Show all places'),
      tooltip: 'Zoom the map to show every place',
      backgroundColor: colors.surface,
      elevation: 3,
      shadowColor: Colors.black,
      onPressed: () {
        unawaited(_showAllPlaces());
      },
    );
  }

  /// Builds the small card with the live distance to the selected place and
  /// the note that the line is not a road route.
  ///
  /// Returns null unless a place is selected and the distance is known.
  Widget? _buildSelectedDistanceCard(ThemeData theme) {
    final CampusPlace? selected = _selectedPlace;
    if (selected == null || _studentPoint == null) {
      return null;
    }
    final double? distance = _distances[selected.id];
    if (distance == null) {
      return null;
    }

    final ColorScheme colors = theme.colorScheme;
    return Material(
      elevation: 3,
      color: colors.surface,
      borderRadius: BorderRadius.circular(AppConstants.borderRadius),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppConstants.spacingMedium,
          vertical: 10,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.straighten, color: colors.primary),
            const SizedBox(width: AppConstants.spacingSmall),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    '${selected.name}: ${DistanceFormatter.format(distance)}',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    'Straight line, not a road route',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Builds the row of filter chips: "All" and one chip per category.
  Widget _buildFilterChips() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(
        horizontal: AppConstants.spacingMedium,
      ),
      child: Row(
        children: <Widget>[
          FilterChip(
            label: const Text('All'),
            selected: _selectedCategory == null && !_showOnlyFavourites,
            onSelected: (bool selected) => _onCategorySelected(null),
          ),
          const SizedBox(width: AppConstants.spacingSmall),
          // Shows only the places the student starred.
          FilterChip(
            avatar: Icon(
              Icons.star,
              size: 18,
              color: Colors.amber.shade700,
            ),
            label: const Text('Favourites'),
            selected: _showOnlyFavourites,
            // The star already shows the state, so hide the tick mark.
            showCheckmark: false,
            onSelected: _onFavouritesSelected,
          ),
          for (final String category in _categories) ...<Widget>[
            const SizedBox(width: AppConstants.spacingSmall),
            FilterChip(
              label: Text(category),
              selected: _selectedCategory == category,
              // Tapping the chosen chip again goes back to "All".
              onSelected: (bool selected) =>
                  _onCategorySelected(selected ? category : null),
            ),
          ],
        ],
      ),
    );
  }

  /// Builds the top part of the sheet: handle, title, hint, selected place
  /// with its Directions button, and the filter chips.
  Widget _buildSheetHeader(ThemeData theme) {
    final ColorScheme colors = theme.colorScheme;
    final CampusPlace? selected = _selectedPlace;

    // A short hint under the title. Nothing is shown while the saved choice
    // is still loading.
    String? hintText;
    if (_isPreferenceLoaded) {
      if (!_useLocation) {
        hintText = 'Distances are hidden. Turn on "Use my location" in '
            'Settings to see them.';
      } else if (_studentPoint == null) {
        hintText = 'Tap "My location" to sort the places by distance.';
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        // The little bar that shows the sheet can be dragged.
        Center(
          child: Container(
            width: 40,
            height: 4,
            margin: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              color: colors.onSurfaceVariant.withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppConstants.spacingMedium,
          ),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    'Nearby Places',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              // Only offered when there is something to clear.
              if (_favouriteIds.isNotEmpty)
                TextButton.icon(
                  onPressed: () => unawaited(_onClearFavouritesPressed()),
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Clear favourites'),
                ),
            ],
          ),
        ),
        if (hintText != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppConstants.spacingMedium,
              AppConstants.spacingSmall,
              AppConstants.spacingMedium,
              0,
            ),
            child: Text(
              hintText,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
        if (selected != null) _buildSelectedDetails(theme, selected),
        const SizedBox(height: AppConstants.spacingMedium),
        _buildFilterChips(),
        const SizedBox(height: AppConstants.spacingSmall),
      ],
    );
  }

  /// Builds the details of the selected place: name, description, the star,
  /// the Directions and Walk there buttons, and the arrival alert switch.
  Widget _buildSelectedDetails(ThemeData theme, CampusPlace selected) {
    final ColorScheme colors = theme.colorScheme;
    final bool alertOn = _arrivalAlertPlaceId == selected.id;
    final CampusPlace? otherAlertPlace = alertOn ? null : _alertPlace;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppConstants.spacingMedium,
        AppConstants.spacingMedium,
        AppConstants.spacingMedium,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      selected.name,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      selected.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              // The star adds or removes the selected place from favourites.
              _buildStarButton(selected),
            ],
          ),
          const SizedBox(height: AppConstants.spacingSmall),
          // Two buttons side by side; they wrap onto two lines on a very
          // narrow phone.
          Wrap(
            spacing: AppConstants.spacingSmall,
            runSpacing: AppConstants.spacingSmall,
            children: <Widget>[
              FilledButton.icon(
                onPressed: _onDirectionsPressed,
                icon: const Icon(Icons.directions),
                label: const Text('Directions'),
              ),
              FilledButton.tonalIcon(
                onPressed: _onWalkPressed,
                icon: const Icon(Icons.directions_walk),
                label: const Text('Walk there'),
              ),
            ],
          ),
          // The arrival alert needs the student's position, so it is only
          // offered when "Use my location" is on.
          if (_useLocation) ...<Widget>[
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Alert me when I arrive'),
              subtitle: const Text(
                'This alert works only while the app is open and the screen '
                'is on.',
              ),
              value: alertOn,
              onChanged: (bool value) {
                unawaited(_onArrivalAlertChanged(selected, value));
              },
            ),
            if (otherAlertPlace != null)
              Text(
                'An alert is on for ${otherAlertPlace.name}. Switching it on '
                'here will replace it.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
          ],
        ],
      ),
    );
  }

  /// Builds the star button for [place]: filled yellow for a favourite,
  /// an empty outline otherwise.
  Widget _buildStarButton(CampusPlace place) {
    final bool isFavourite = _favouriteIds.contains(place.id);

    return IconButton(
      icon: Icon(isFavourite ? Icons.star : Icons.star_border),
      color: isFavourite ? Colors.amber.shade700 : null,
      tooltip: isFavourite
          ? 'Remove ${place.name} from favourites'
          : 'Add ${place.name} to favourites',
      onPressed: () => unawaited(_toggleFavourite(place)),
    );
  }

  /// Builds the friendly message shown when no place matches the filter.
  Widget _buildEmptyMessage(ThemeData theme) {
    final ColorScheme colors = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.all(AppConstants.spacingLarge),
      child: Column(
        children: <Widget>[
          Icon(Icons.star_border, size: 40, color: colors.onSurfaceVariant),
          const SizedBox(height: AppConstants.spacingSmall),
          Text(
            'No favourite places yet',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Tap the star next to a place to add it to your favourites.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  /// Builds one row of the list: icon, name, category and distance.
  Widget _buildPlaceTile(_PlaceEntry entry, ThemeData theme) {
    final ColorScheme colors = theme.colorScheme;
    final CampusPlace place = entry.place;
    final double? distance = entry.distance;

    return ListTile(
      selected: place.id == _selectedPlaceId,
      selectedTileColor: colors.primaryContainer,
      selectedColor: colors.onPrimaryContainer,
      leading: Icon(_iconForCategory(place.category)),
      title: Text(place.name),
      subtitle: Text(place.category),
      // The distance only appears once the student's position is known.
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (distance != null)
            Text(
              DistanceFormatter.format(distance),
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          // The star adds or removes this place from the favourites.
          _buildStarButton(place),
        ],
      ),
      onTap: () => _onPlaceTapped(place),
    );
  }

  /// Builds the draggable "Nearby Places" sheet at the bottom of the map.
  Widget _buildSheet(List<_PlaceEntry> entries, ThemeData theme) {
    return DraggableScrollableSheet(
      controller: _sheetController,
      initialChildSize: _sheetInitialSize,
      minChildSize: _sheetMinSize,
      maxChildSize: _sheetMaxSize,
      builder: (BuildContext context, ScrollController scrollController) {
        return Material(
          color: theme.colorScheme.surface,
          elevation: 8,
          clipBehavior: Clip.antiAlias,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(AppConstants.borderRadius + 8),
            ),
          ),
          // The sheet's own scroll controller must be given to the scroll
          // view, so dragging the list also drags the sheet.
          child: CustomScrollView(
            controller: scrollController,
            slivers: <Widget>[
              SliverToBoxAdapter(child: _buildSheetHeader(theme)),
              // A friendly message when the list is empty (for example when
              // the student has no favourites yet).
              if (entries.isEmpty)
                SliverToBoxAdapter(child: _buildEmptyMessage(theme))
              else
                SliverList.builder(
                  itemCount: entries.length,
                  itemBuilder: (BuildContext context, int index) {
                    return _buildPlaceTile(entries[index], theme);
                  },
                ),
              // Space at the bottom so the last row is not hidden.
              const SliverToBoxAdapter(child: SizedBox(height: 24)),
            ],
          ),
        );
      },
    );
  }

  /// Builds the screen: the map, the chips, the sheet and the button.
  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;
    final bool isDark = theme.brightness == Brightness.dark;

    final List<_PlaceEntry> entries = _buildEntries();
    final List<CampusPlace> visiblePlaces =
        entries.map((_PlaceEntry entry) => entry.place).toList();
    // The campus chip and the distance card are hidden when the choice is
    // off, so no distance is ever shown then.
    final Widget? campusChip = _useLocation ? _buildCampusChip(theme) : null;
    final Widget? distanceCard =
        _useLocation ? _buildSelectedDistanceCard(theme) : null;
    // The speed chip only exists while live tracking is running.
    final Widget? speedChip = _useLocation ? _buildSpeedChip(theme) : null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Campus Map'),
        actions: <Widget>[
          // Switches between the street map and the satellite view. The icon
          // and tooltip show what you will get when you tap.
          IconButton(
            icon: Icon(
              _mapType == MapType.normal
                  ? Icons.satellite_alt_outlined
                  : Icons.map_outlined,
            ),
            tooltip: _mapType == MapType.normal
                ? 'Switch to satellite view'
                : 'Switch to map view',
            onPressed: _toggleMapType,
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          return Stack(
            children: <Widget>[
              // The map fills the whole body.
              Positioned.fill(
                child: GoogleMap(
                  initialCameraPosition: _initialCamera,
                  // Only the places in the chosen category get a marker.
                  markers: _buildMarkers(visiblePlaces),
                  // The dashed line from the student to the selected place.
                  polylines: _buildPolylines(),
                  // The green 300 metre circle around the main campus place.
                  circles: _buildCircles(),
                  // The blue dot. Only on after the student allowed location.
                  myLocationEnabled: _myLocationEnabled,
                  // We have our own button, so hide the built-in one.
                  myLocationButtonEnabled: false,
                  // Hide the zoom buttons and toolbar so they do not cover
                  // our widgets. Pinching with two fingers still zooms.
                  zoomControlsEnabled: false,
                  mapToolbarEnabled: false,
                  // Normal map or satellite photo, chosen by the AppBar button.
                  mapType: _mapType,
                  // A dark map in dark mode; the normal map in light mode.
                  // The dark style only works on the normal map, not on
                  // satellite photos, so it is skipped for satellite.
                  style: (isDark && _mapType == MapType.normal)
                      ? MapStyles.dark
                      : null,
                  // Keep the controller so we can move the camera.
                  onMapCreated: (GoogleMapController controller) {
                    _mapController = controller;
                    // Tell "Show all places" that the map is ready.
                    if (!_mapReady.isCompleted) {
                      _mapReady.complete(controller);
                    }
                  },
                ),
              ),
              // The chips and the distance card sit at the top of the map. The
              // empty space between them lets touches reach the map.
              Positioned(
                top: AppConstants.spacingMedium,
                left: AppConstants.spacingMedium,
                right: AppConstants.spacingMedium,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Wrap(
                      spacing: AppConstants.spacingSmall,
                      runSpacing: AppConstants.spacingSmall,
                      children: <Widget>[
                        if (campusChip != null) campusChip,
                        if (speedChip != null) speedChip,
                        // "Follow me" needs the "Use my location" choice on.
                        if (_useLocation) _buildFollowChip(colors),
                        _buildShowAllChip(colors),
                      ],
                    ),
                    if (distanceCard != null) ...<Widget>[
                      const SizedBox(height: AppConstants.spacingSmall),
                      distanceCard,
                    ],
                  ],
                ),
              ),
              // Listen to the sheet so the button can follow its height.
              NotificationListener<DraggableScrollableNotification>(
                onNotification: (DraggableScrollableNotification notice) {
                  _sheetExtent.value = notice.extent;
                  // false = let the notification keep travelling up.
                  return false;
                },
                child: _buildSheet(entries, theme),
              ),
              // The "My location" button rides just above the sheet, and
              // hides when the sheet is almost full screen. It is not shown
              // at all when the student has switched location off.
              if (_useLocation)
                ValueListenableBuilder<double>(
                valueListenable: _sheetExtent,
                builder: (BuildContext context, double extent, Widget? child) {
                  return Positioned(
                    right: AppConstants.spacingMedium,
                    bottom: constraints.maxHeight * extent +
                        AppConstants.spacingMedium,
                    child: extent > 0.7 ? const SizedBox.shrink() : child!,
                  );
                },
                child: FloatingActionButton.extended(
                  onPressed: _onMyLocationPressed,
                  tooltip: 'Show my location',
                  // While waiting, a small spinner replaces the icon.
                  icon: _isLocating
                      ? SizedBox(
                          height: 22,
                          width: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: colors.onPrimaryContainer,
                          ),
                        )
                      : const Icon(Icons.my_location),
                  label: const Text('My location'),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
