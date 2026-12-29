// location_service.dart
//
// Finds where the phone is, and measures distances. It uses the geolocator
// package for the GPS and google_maps_flutter for the LatLng type (a latitude
// and longitude pair).

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;

/// The reasons why the phone's location could not be found.
enum LocationFailureReason {
  /// Location (GPS) is switched off in the phone's settings.
  servicesOff,

  /// The user refused the permission, but we may ask again.
  denied,

  /// The user refused for good. The system will not show the question again,
  /// so the only way is the phone's own settings.
  deniedForever,

  /// Everything was allowed, but the location still could not be found
  /// (for example a time-out or an unexpected error).
  unavailable,
}

/// The answer of [LocationService.getCurrentPosition].
///
/// It is either a [LocationSuccess] or a [LocationFailure]. Check which one
/// you got with `is`:
///
///     final result = await LocationService.getCurrentPosition();
///     if (result is LocationSuccess) { ...use result.position... }
///     if (result is LocationFailure) { ...show result.message... }
sealed class LocationResult {
  /// Creates a result. Only the two classes below extend this class.
  const LocationResult();
}

/// The location was found.
class LocationSuccess extends LocationResult {
  /// Creates a success holding the phone's [position].
  const LocationSuccess(this.position);

  /// The phone's position (latitude, longitude, accuracy and so on).
  final Position position;
}

/// The location could not be found. [reason] says why.
class LocationFailure extends LocationResult {
  /// Creates a failure with the given [reason].
  const LocationFailure(this.reason);

  /// Why the location could not be found.
  final LocationFailureReason reason;

  /// A short message in simple English that can be shown to the student.
  String get message {
    switch (reason) {
      case LocationFailureReason.servicesOff:
        return 'Location is turned off. Please turn on Location (GPS) in '
            "your phone's settings.";
      case LocationFailureReason.denied:
        return 'Location permission was refused. Please allow it to see '
            'where you are on the map.';
      case LocationFailureReason.deniedForever:
        return 'Location permission is blocked. Open your phone Settings, '
            'find UMPK Campus Companion and allow Location.';
      case LocationFailureReason.unavailable:
        return 'Could not find your location. Please try again.';
    }
  }
}

/// Helper methods for the phone's location.
///
/// Every method is wrapped in try-catch, so a location problem never crashes
/// the app. The private constructor stops anyone from creating an object of
/// this class; the methods are used directly, e.g.
/// `LocationService.getCurrentPosition()`.
class LocationService {
  LocationService._();

  // The running live-tracking subscription, or null when we are not
  // tracking. It is the "tap" through which positions flow to the app.
  // Only this subscription is kept: positions are passed on to the callback
  // and never stored.
  static StreamSubscription<Position>? _trackingSubscription;

  // A counter that changes every time tracking is started or stopped. An
  // unfinished start checks it after each wait, so a start that was
  // cancelled by [stopTracking] (or replaced by a newer start) quietly stops.
  static int _trackingSession = 0;

  /// True while live tracking is running.
  static bool get isTracking => _trackingSubscription != null;

  /// Finds the phone's current position.
  ///
  /// Steps: check that location is switched on -> check the permission ->
  /// ask for it if needed -> read the position. It returns a
  /// [LocationSuccess] with the position, or a [LocationFailure] that says
  /// why it failed. It never throws.
  ///
  /// If [askPermission] is false, the permission pop-up is never shown: when
  /// the permission is missing, a [LocationFailure] is returned instead. The
  /// position is only handed to the caller; this class never stores it.
  static Future<LocationResult> getCurrentPosition({
    bool askPermission = true,
  }) async {
    try {
      // 1. Is Location (GPS) switched on in the phone's settings?
      final bool servicesOn = await Geolocator.isLocationServiceEnabled();
      if (!servicesOn) {
        return const LocationFailure(LocationFailureReason.servicesOff);
      }

      // 2. Check the permission, and ask for it if we are allowed to.
      final LocationFailure? permissionProblem = await ensurePermission(
        ask: askPermission,
      );
      if (permissionProblem != null) {
        return permissionProblem;
      }

      // 3. Read the position. `LocationSettings` replaces the old
      //    `desiredAccuracy` argument. The time limit stops the app from
      //    waiting for ever when the GPS cannot find a signal (indoors).
      const LocationSettings settings = LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 15),
      );
      final Position position = await Geolocator.getCurrentPosition(
        locationSettings: settings,
      );
      return LocationSuccess(position);
    } catch (error) {
      // Includes the time-out error and any error from the phone.
      debugPrint('LocationService.getCurrentPosition failed: $error');
      return const LocationFailure(LocationFailureReason.unavailable);
    }
  }

  /// Checks the location permission, and asks for it if [ask] is true.
  ///
  /// Returns null when location is allowed, or a [LocationFailure] that says
  /// why it is not (`denied` or `deniedForever`). It does NOT read the
  /// position, so it is also used by the "Use my location" switch.
  static Future<LocationFailure?> ensurePermission({bool ask = true}) async {
    try {
      LocationPermission permission = await Geolocator.checkPermission();

      // The system pop-up appears only when we ask and it is allowed to.
      if (permission == LocationPermission.denied && ask) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.deniedForever) {
        return const LocationFailure(LocationFailureReason.deniedForever);
      }
      if (permission == LocationPermission.denied) {
        return const LocationFailure(LocationFailureReason.denied);
      }
      return null;
    } catch (error) {
      debugPrint('LocationService.ensurePermission failed: $error');
      return const LocationFailure(LocationFailureReason.unavailable);
    }
  }

  /// Starts live tracking: [onPosition] is called every time the phone has
  /// moved about 10 metres or more.
  ///
  /// Before anything starts, it checks that location is switched on and that
  /// the permission is granted. If there is a problem, [onError] is called
  /// with a [LocationFailure] (`servicesOff`, `denied` or `deniedForever`)
  /// and tracking does not start. If the stream fails later, tracking stops
  /// and [onError] is called once; call this method again to restart.
  ///
  /// If [askPermission] is true the permission pop-up may appear; by default
  /// it never does, so tracking can only start after the student has already
  /// allowed location.
  ///
  /// Any earlier tracking is cancelled first, so there is never more than
  /// one stream. The position is only passed to [onPosition]; it is never
  /// saved, logged or sent anywhere. Returns true if tracking started.
  ///
  /// Remember to call [stopTracking] (for example in `dispose`), because
  /// live tracking keeps the GPS on and uses battery.
  static Future<bool> startTracking(
    void Function(Position position) onPosition,
    void Function(LocationFailure failure) onError, {
    bool askPermission = false,
  }) async {
    // A new session number cancels any start that is still waiting.
    final int session = ++_trackingSession;

    try {
      // 1. Cancel the old tracking before starting a new one.
      await _cancelSubscription();
      if (session != _trackingSession) {
        return false;
      }

      // 2. Is Location (GPS) switched on in the phone's settings?
      final bool servicesOn = await Geolocator.isLocationServiceEnabled();
      if (session != _trackingSession) {
        return false;
      }
      if (!servicesOn) {
        onError(const LocationFailure(LocationFailureReason.servicesOff));
        return false;
      }

      // 3. Is the permission granted? (Asks only if [askPermission] is true.)
      final LocationFailure? permissionProblem = await ensurePermission(
        ask: askPermission,
      );
      if (session != _trackingSession) {
        return false;
      }
      if (permissionProblem != null) {
        onError(permissionProblem);
        return false;
      }

      // 4. Start the stream. The distance filter means: send a new position
      //    only after the phone has moved at least 10 metres. That saves
      //    battery and avoids a flood of tiny updates.
      const LocationSettings settings = LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 10,
      );

      _trackingSubscription = Geolocator.getPositionStream(
        locationSettings: settings,
      ).listen(
        (Position position) {
          // The position goes to the callback and nowhere else. If the
          // callback fails, we log the error only (not the position).
          try {
            onPosition(position);
          } catch (error) {
            debugPrint('LocationService.startTracking callback failed: $error');
          }
        },
        onError: (Object error) {
          unawaited(_handleStreamError(error, session, onError));
        },
      );
      return true;
    } catch (error) {
      debugPrint('LocationService.startTracking failed: $error');
      if (session == _trackingSession) {
        onError(const LocationFailure(LocationFailureReason.unavailable));
      }
      return false;
    }
  }

  /// Stops live tracking and turns the GPS stream off.
  ///
  /// It is safe to call many times, even when tracking is not running. It
  /// also cancels a start that has not finished yet.
  static Future<void> stopTracking() async {
    _trackingSession++;
    await _cancelSubscription();
  }

  /// Cancels the running subscription (if any) and forgets it.
  ///
  /// The field is cleared first, so calling this twice at the same time is
  /// harmless. Errors are caught so a cancel can never crash the app.
  static Future<void> _cancelSubscription() async {
    final StreamSubscription<Position>? subscription = _trackingSubscription;
    _trackingSubscription = null;
    if (subscription == null) {
      return;
    }
    try {
      await subscription.cancel();
    } catch (error) {
      debugPrint('LocationService._cancelSubscription failed: $error');
    }
  }

  /// Runs when the position stream reports an error.
  ///
  /// It stops the tracking, turns the error into a [LocationFailure] and
  /// tells the caller once. A [PermissionDeniedException] does not say if the
  /// refusal is permanent, so the permission is checked again to find out.
  static Future<void> _handleStreamError(
    Object error,
    int session,
    void Function(LocationFailure failure) onError,
  ) async {
    // Ignore errors that belong to tracking that was already stopped.
    if (session != _trackingSession) {
      return;
    }
    await stopTracking();

    LocationFailure failure;
    if (error is LocationServiceDisabledException) {
      failure = const LocationFailure(LocationFailureReason.servicesOff);
    } else if (error is PermissionDeniedException) {
      failure = const LocationFailure(LocationFailureReason.denied);
      try {
        if (await Geolocator.checkPermission() ==
            LocationPermission.deniedForever) {
          failure = const LocationFailure(LocationFailureReason.deniedForever);
        }
      } catch (_) {
        // Keep the plain "denied" answer.
      }
    } else {
      // For example a time-out or an unexpected error from the phone.
      debugPrint('LocationService position stream error: $error');
      failure = const LocationFailure(LocationFailureReason.unavailable);
    }

    try {
      onError(failure);
    } catch (callbackError) {
      debugPrint('LocationService onError callback failed: $callbackError');
    }
  }

  /// Tells if the position [p] is inside a circle around [centre].
  ///
  /// The circle has the given [radiusMetres]. A position exactly on the edge
  /// counts as inside. It uses [Geolocator.distanceBetween] (straight-line
  /// distance in metres). It returns false if the radius is not a valid
  /// number or if the calculation fails.
  ///
  /// Example: `isInsideArea(position, campusCentre, 300)` is true when the
  /// phone is within 300 metres of the campus centre.
  static bool isInsideArea(Position p, LatLng centre, double radiusMetres) {
    try {
      if (!radiusMetres.isFinite || radiusMetres < 0) {
        return false;
      }
      final double distance = Geolocator.distanceBetween(
        p.latitude,
        p.longitude,
        centre.latitude,
        centre.longitude,
      );
      return distance <= radiusMetres;
    } catch (error) {
      debugPrint('LocationService.isInsideArea failed: $error');
      return false;
    }
  }

  /// Opens this app's page in the phone's Settings.
  ///
  /// Use it when the permission is blocked for good: the student can switch
  /// Location on there. Returns true if the settings page was opened.
  static Future<bool> openAppSettings() async {
    try {
      return await Geolocator.openAppSettings();
    } catch (error) {
      debugPrint('LocationService.openAppSettings failed: $error');
      return false;
    }
  }

  /// Measures the straight-line distance between two points, in metres.
  ///
  /// Example: the distance from the student to the library:
  /// `LocationService.distanceInMetres(studentPoint, libraryPoint)`.
  ///
  /// It returns null if the distance could not be worked out. This method is
  /// not `async` because the calculation is quick maths done right away,
  /// with no waiting for the phone.
  static double? distanceInMetres(LatLng from, LatLng to) {
    try {
      return Geolocator.distanceBetween(
        from.latitude,
        from.longitude,
        to.latitude,
        to.longitude,
      );
    } catch (error) {
      debugPrint('LocationService.distanceInMetres failed: $error');
      return null;
    }
  }
}
