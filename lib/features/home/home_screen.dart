// home_screen.dart
//
// The first screen the user sees. It loads the saved student profile and
// shows either a "Welcome back" card (profile exists) or the original welcome
// card with a "Create Profile" button (no profile yet).

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;

import '../../core/constants/app_constants.dart';
import '../../core/models/app_settings.dart';
import '../../core/services/launcher_service.dart';
import '../../core/services/location_service.dart';
import '../../core/services/storage_service.dart';
import '../../core/utils/date_formatter.dart';
import '../../core/utils/distance_formatter.dart';
import '../faculty/faculty_screen.dart';
import '../map/data/campus_places.dart';
import '../map/map_screen.dart';
import '../map/models/campus_place.dart';
import '../profile/models/student_profile.dart';
import '../profile/registration_screen.dart';
import '../settings/settings_screen.dart';

/// The app's home screen.
///
/// It is a [StatefulWidget] because it keeps the "loading the profile"
/// Future and needs to reload it after the profile is created or edited.
class HomeScreen extends StatefulWidget {
  /// Creates the home screen. [lastVisit] is the previous visit time.
  const HomeScreen({super.key, this.lastVisit});

  /// When the app was last opened before this time, or null on a first visit.
  final DateTime? lastVisit;

  /// Creates the object that stores this screen's changing data.
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

/// Holds the profile-loading Future and builds the home screen.
class _HomeScreenState extends State<HomeScreen> {
  // The service that reads saved data from the phone.
  final StorageService _storage = StorageService();

  // The running "load profile" job. `late` means we set it in initState.
  late Future<StudentProfile?> _profileFuture;

  // The last visit time shown under the card. Null means "first visit".
  DateTime? _lastVisit;

  // Whether the student allows the app to use their location. The
  // "Campus Now" card is only shown while this is true.
  bool _useLocation = false;

  // True while the phone is looking for the student's position.
  bool _isCheckingCampus = false;

  // The distance in metres from the student to the campus, or null if it is
  // not known. Only this number is kept (in memory), never the position.
  double? _campusDistance;

  // A message for the card when the distance could not be found.
  String? _campusMessage;

  // The ids of the places the student marked as favourites.
  Set<String> _favouriteIds = <String>{};

  // The distance in metres from the student to each place, by place id.
  // Only these distances are kept (in memory), never the position itself.
  Map<String, double> _placeDistances = <String, double>{};

  /// Runs once when the screen is created: start loading the profile.
  ///
  /// We start the Future here, not inside `build()`. `build()` can run many
  /// times, and that would reload the profile every time.
  @override
  void initState() {
    super.initState();
    _profileFuture = _storage.loadProfile();
    _lastVisit = widget.lastVisit;
    _loadUseLocation();
    _loadFavourites();
  }

  /// Starts loading the profile again so the screen shows fresh data.
  void _reloadProfile() {
    setState(() {
      _profileFuture = _storage.loadProfile();
    });
  }

  /// Opens the registration screen.
  ///
  /// With a [profile] it opens in edit mode, pre-filled with the saved
  /// values. Without one it opens an empty form. When the user comes back,
  /// the profile is reloaded so the card shows any changes.
  Future<void> _openRegistration({StudentProfile? profile}) async {
    // The switches are saved separately, so load them for edit mode.
    AppSettings? settings;
    if (profile != null) {
      settings = await _storage.loadSettings();
      // Check `mounted` after every `await`: the screen may have closed
      // while we waited, and using its context then is unsafe.
      if (!mounted) {
        return;
      }
    }

    // `push` returns when the registration screen is closed (popped).
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RegistrationScreen(
          initialProfile: profile,
          initialSettings: settings,
        ),
      ),
    );

    if (!mounted) {
      return;
    }
    _reloadProfile();
  }

  /// Opens the Settings screen on top of the home screen.
  ///
  /// When the user comes back, the profile is reloaded, because they may
  /// have deleted their data in Settings (the card must then show
  /// "Create Profile" again).
  Future<void> _openSettings() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
    );

    // Check `mounted` after the `await` before touching the screen again.
    if (!mounted) {
      return;
    }
    _reloadProfile();
    await _hideLastVisitIfDataDeleted();
    // The student may have changed "Use my location" in Settings.
    await _loadUseLocation();
  }

  /// Opens the Faculty Directory screen on top of the home screen.
  void _openFaculty() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const FacultyScreen()),
    );
  }

  /// Reads the student's "Use my location" choice and updates the card.
  ///
  /// If the choice is off, the distance is thrown away at once. If it has
  /// just been turned on, the distance is read (without asking for the
  /// permission again, because the Settings switch already asked).
  Future<void> _loadUseLocation() async {
    final bool useLocation = await _storage.loadUseLocation();

    // Check `mounted` after the `await`: the screen may have closed.
    if (!mounted) {
      return;
    }

    final bool justTurnedOn = useLocation && !_useLocation;
    setState(() {
      _useLocation = useLocation;
      if (!useLocation) {
        // Forget everything about the student's distance.
        _campusDistance = null;
        _campusMessage = null;
        _isCheckingCampus = false;
        _placeDistances = <String, double>{};
      }
    });

    if (justTurnedOn) {
      await _refreshCampusStatus(askPermission: false);
    }
  }

  /// Reads the student's position and works out the distance to the campus.
  ///
  /// The position is only used inside this method to calculate one number
  /// (the distance). It is never saved, never sent anywhere and not kept
  /// after the calculation. If [askPermission] is false, no permission
  /// pop-up can appear (used for the automatic check when the screen opens).
  Future<void> _refreshCampusStatus({bool askPermission = true}) async {
    if (_isCheckingCampus) {
      return;
    }
    setState(() {
      _isCheckingCampus = true;
      _campusMessage = null;
    });

    final LocationResult result = await LocationService.getCurrentPosition(
      askPermission: askPermission,
    );

    // Check `mounted` after the `await`, and also check that the choice was
    // not switched off while we were waiting.
    if (!mounted) {
      return;
    }
    if (!_useLocation) {
      setState(() => _isCheckingCampus = false);
      return;
    }

    if (result is LocationSuccess) {
      // Work out the distance to every place. The position itself is not
      // kept; only these distances are.
      final LatLng student = LatLng(
        result.position.latitude,
        result.position.longitude,
      );
      final Map<String, double> placeDistances = <String, double>{};
      for (final CampusPlace place in CampusPlaces.all) {
        final double? metres = LocationService.distanceInMetres(
          student,
          LatLng(place.latitude, place.longitude),
        );
        if (metres != null) {
          placeDistances[place.id] = metres;
        }
      }

      // The campus is the first place.
      final double? distance = placeDistances[CampusPlaces.all.first.id];
      setState(() {
        _isCheckingCampus = false;
        _campusDistance = distance;
        _placeDistances = placeDistances;
        _campusMessage =
            distance == null ? 'Could not work out the distance.' : null;
      });
    } else if (result is LocationFailure) {
      setState(() {
        _isCheckingCampus = false;
        _campusDistance = null;
        _placeDistances = <String, double>{};
        _campusMessage = result.message;
      });
    }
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

  /// Finds the favourite place that is closest to the student and returns
  /// text like "Nearest favourite: Library (sample) (350 m)".
  ///
  /// Returns null when location is off, there are no favourites, or no
  /// distance is known yet.
  String? _nearestFavouriteText() {
    if (!_useLocation || _favouriteIds.isEmpty) {
      return null;
    }

    CampusPlace? nearest;
    double? nearestDistance;
    for (final CampusPlace place in CampusPlaces.all) {
      if (!_favouriteIds.contains(place.id)) {
        continue;
      }
      final double? distance = _placeDistances[place.id];
      if (distance == null) {
        continue;
      }
      if (nearestDistance == null || distance < nearestDistance) {
        nearest = place;
        nearestDistance = distance;
      }
    }

    if (nearest == null || nearestDistance == null) {
      return null;
    }
    return 'Nearest favourite: ${nearest.name} '
        '(${DistanceFormatter.format(nearestDistance)})';
  }

  /// Opens the Campus Map screen on top of the home screen.
  ///
  /// When the student comes back, the favourites are read again, because
  /// they may have starred or un-starred places on the map.
  Future<void> _openMap() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const MapScreen()),
    );

    // Check `mounted` after the `await` before touching the screen again.
    if (!mounted) {
      return;
    }
    await _loadFavourites();
  }

  /// Opens the university website in the phone's browser.
  ///
  /// If the website cannot be opened, a SnackBar tells the user.
  Future<void> _openWebsite() async {
    final bool opened = await LauncherService.openWebsite(
      AppConstants.universityWebsiteUrl,
    );

    // Check `mounted` after the `await` before using `context`.
    if (!mounted) {
      return;
    }
    if (!opened) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not open the website. Please try again.'),
        ),
      );
    }
  }

  /// Hides the old last-visit time if the user deleted their data.
  ///
  /// "Clear My Data" removes the saved visit time. If nothing is saved any
  /// more, the old value on screen is out of date, so we reset it.
  Future<void> _hideLastVisitIfDataDeleted() async {
    final DateTime? stored = await _storage.loadLastVisit();

    // Check `mounted` after the `await` before updating the screen.
    if (!mounted) {
      return;
    }
    if (stored == null && _lastVisit != null) {
      setState(() => _lastVisit = null);
    }
  }

  /// Chooses what to show for each stage of the loading job.
  Widget _buildProfileArea(AsyncSnapshot<StudentProfile?> snapshot) {
    // Stage 1: still loading -> spinner.
    if (snapshot.connectionState != ConnectionState.done) {
      return const Padding(
        padding: EdgeInsets.all(AppConstants.spacingLarge),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    // Stage 2: loading failed -> error message with a retry button.
    if (snapshot.hasError) {
      return _LoadErrorCard(onRetry: _reloadProfile);
    }

    // Stage 3: finished. `data` is null when no profile has been saved.
    final StudentProfile? profile = snapshot.data;
    if (profile == null) {
      return _WelcomeCard(onCreateProfile: () => _openRegistration());
    }
    return _WelcomeBackCard(
      profile: profile,
      onEditProfile: () => _openRegistration(profile: profile),
    );
  }

  /// Builds the screen layout: a [Scaffold] with an AppBar and a body.
  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    // Text like "Last visited: 26 Dec 2026, 3:05 PM", or a friendly message
    // when there is no earlier visit.
    final String lastVisitText = _lastVisit == null
        ? 'Last visited: first visit'
        : 'Last visited: ${DateFormatter.dateTime(_lastVisit!)}';

    return Scaffold(
      // The bar at the top of the screen showing the app name.
      appBar: AppBar(
        title: const Text(AppConstants.appName),
        actions: <Widget>[
          // Settings button at the right end of the AppBar.
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: 'Settings',
            onPressed: _openSettings,
          ),
        ],
      ),
      // SafeArea keeps content away from notches and system bars.
      body: SafeArea(
        // ListView lets the content scroll on small screens or large fonts.
        child: ListView(
          padding: const EdgeInsets.all(AppConstants.spacingMedium),
          children: <Widget>[
            // FutureBuilder rebuilds itself as the Future moves from
            // "loading" to "done" (or "error").
            FutureBuilder<StudentProfile?>(
              future: _profileFuture,
              builder: (BuildContext context,
                  AsyncSnapshot<StudentProfile?> snapshot) {
                return _buildProfileArea(snapshot);
              },
            ),
            const SizedBox(height: AppConstants.spacingMedium),
            // A shortcut card to the Faculty Directory.
            // The "Campus Now" card is only shown when the student has
            // switched "Use my location" on.
            if (_useLocation) ...<Widget>[
              _CampusNowCard(
                isChecking: _isCheckingCampus,
                distance: _campusDistance,
                message: _campusMessage,
                nearestFavourite: _nearestFavouriteText(),
                onRefresh: _refreshCampusStatus,
              ),
              const SizedBox(height: AppConstants.spacingMedium),
            ],
            _ShortcutCard(
              icon: Icons.groups_rounded,
              title: 'Faculty Directory',
              subtitle: 'Call, message or email your teachers',
              onTap: _openFaculty,
            ),
            const SizedBox(height: AppConstants.spacingMedium),
            _ShortcutCard(
              icon: Icons.map_rounded,
              title: 'Campus Map',
              subtitle: 'Find places on the campus and see where you are',
              onTap: _openMap,
            ),
            const SizedBox(height: AppConstants.spacingMedium),
            // Opens the university website in the browser.
            OutlinedButton.icon(
              onPressed: _openWebsite,
              icon: const Icon(Icons.language),
              label: const Text('Visit University Website'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
            ),
            const SizedBox(height: AppConstants.spacingMedium),
            // Small, muted text so it supports the card without competing.
            Text(
              lastVisitText,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Returns [value], or [fallback] when [value] is null or only spaces.
///
/// This keeps empty saved values from showing as blank text on screen.
String _valueOrDefault(String? value, String fallback) {
  final String text = value?.trim() ?? '';
  return text.isEmpty ? fallback : text;
}

/// A card that greets a new user and offers to create a profile.
///
/// The leading underscore makes this class private to this file, since only
/// [HomeScreen] needs it.
class _WelcomeCard extends StatelessWidget {
  /// Creates the welcome card. [onCreateProfile] runs when the button is
  /// tapped.
  const _WelcomeCard({required this.onCreateProfile});

  /// What to do when "Create Profile" is tapped.
  final VoidCallback onCreateProfile;

  /// Builds the card content: an icon, a heading, a message and a button.
  @override
  Widget build(BuildContext context) {
    // Read the current theme so colours and text styles match light/dark mode.
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppConstants.spacingLarge),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(Icons.school_rounded, size: 40, color: colors.primary),
            const SizedBox(height: AppConstants.spacingMedium),
            Text('Welcome!', style: theme.textTheme.headlineSmall),
            const SizedBox(height: AppConstants.spacingSmall),
            Text(
              'Your campus life, all in one place. '
              'More features are coming soon.',
              style: theme.textTheme.bodyLarge,
            ),
            const SizedBox(height: AppConstants.spacingLarge),
            FilledButton.icon(
              onPressed: onCreateProfile,
              icon: const Icon(Icons.person_add_alt_1_rounded),
              label: const Text('Create Profile'),
            ),
          ],
        ),
      ),
    );
  }
}

/// A card that greets a returning student and shows their saved details.
class _WelcomeBackCard extends StatelessWidget {
  /// Creates the card. [onEditProfile] runs when "Edit Profile" is tapped.
  const _WelcomeBackCard({required this.profile, required this.onEditProfile});

  /// The saved profile to display.
  final StudentProfile profile;

  /// What to do when "Edit Profile" is tapped.
  final VoidCallback onEditProfile;

  /// Builds the card: icon, greeting, roll number, residency and a button.
  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;

    // Safe defaults so empty saved values never show as blank text.
    final String name = _valueOrDefault(profile.name, 'Student');
    final String rollNumber = _valueOrDefault(profile.rollNumber, 'Not set');
    final String residency = _valueOrDefault(profile.residency, 'Not set');

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppConstants.spacingLarge),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(Icons.account_circle_rounded, size: 40, color: colors.primary),
            const SizedBox(height: AppConstants.spacingMedium),
            Text('Welcome back, $name', style: theme.textTheme.headlineSmall),
            const SizedBox(height: AppConstants.spacingSmall),
            Text('Roll number: $rollNumber', style: theme.textTheme.bodyLarge),
            Text('Residency: $residency', style: theme.textTheme.bodyLarge),
            const SizedBox(height: AppConstants.spacingLarge),
            FilledButton.icon(
              onPressed: onEditProfile,
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Edit Profile'),
            ),
          ],
        ),
      ),
    );
  }
}

/// A card shown when the saved profile could not be loaded.
class _LoadErrorCard extends StatelessWidget {
  /// Creates the error card. [onRetry] runs when "Try again" is tapped.
  const _LoadErrorCard({required this.onRetry});

  /// What to do when "Try again" is tapped.
  final VoidCallback onRetry;

  /// Builds the card: an error icon, a message and a retry button.
  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppConstants.spacingLarge),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(Icons.error_outline, size: 40, color: colors.error),
            const SizedBox(height: AppConstants.spacingMedium),
            Text(
              'Could not load your profile.',
              style: theme.textTheme.titleMedium?.copyWith(color: colors.error),
            ),
            const SizedBox(height: AppConstants.spacingSmall),
            TextButton(onPressed: onRetry, child: const Text('Try again')),
          ],
        ),
      ),
    );
  }
}

/// A tappable card on the home screen that opens another screen.
///
/// It is used for the Faculty Directory and the Campus Map, so the card
/// design is written only once.
class _ShortcutCard extends StatelessWidget {
  /// Creates the card. [onTap] runs when the card is tapped.
  const _ShortcutCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  /// The icon shown at the start of the card.
  final IconData icon;

  /// The main text, e.g. "Campus Map".
  final String title;

  /// The smaller text under the title.
  final String subtitle;

  /// What to do when the card is tapped.
  final VoidCallback onTap;

  /// Builds a card holding one ListTile (icon, title, subtitle, arrow).
  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;

    return Card(
      // Clips the tap ripple to the card's rounded corners.
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppConstants.spacingLarge,
          vertical: AppConstants.spacingSmall,
        ),
        leading: Icon(icon, size: 32, color: colors.primary),
        title: Text(title),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }
}

/// A card that says whether the student is on campus, or how far away.
///
/// It only holds a distance number, never the student's position.
class _CampusNowCard extends StatelessWidget {
  /// Creates the card. [onRefresh] runs when the refresh button is tapped.
  const _CampusNowCard({
    required this.isChecking,
    required this.distance,
    required this.message,
    required this.onRefresh,
    this.nearestFavourite,
  });

  /// True while the phone is looking for the student's position.
  final bool isChecking;

  /// The distance to the campus in metres, or null if not known.
  final double? distance;

  /// A message to show when the distance could not be found, or null.
  final String? message;

  /// What to do when the refresh button is tapped.
  final VoidCallback onRefresh;

  /// A line like "Nearest favourite: Library (350 m)", or null to show none.
  final String? nearestFavourite;

  /// Chooses the sentence shown on the card.
  String _statusText() {
    final double? metres = distance;
    if (metres != null) {
      return metres <= AppConstants.onCampusRadiusMetres
          ? 'You are on campus'
          : 'You are ${DistanceFormatter.format(metres)} from campus';
    }
    if (isChecking) {
      return 'Checking your location...';
    }
    return message ?? 'Tap refresh to check where you are.';
  }

  /// Builds the card: an icon, the title, the status and a refresh button.
  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppConstants.spacingLarge,
          vertical: AppConstants.spacingMedium,
        ),
        child: Row(
          children: <Widget>[
            Icon(Icons.location_on_outlined, size: 32, color: colors.primary),
            const SizedBox(width: AppConstants.spacingMedium),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Campus Now',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(_statusText(), style: theme.textTheme.bodyLarge),
                  // The nearest favourite place, when there is one.
                  if (nearestFavourite != null) ...<Widget>[
                    const SizedBox(height: 4),
                    Row(
                      children: <Widget>[
                        Icon(
                          Icons.star,
                          size: 18,
                          color: Colors.amber.shade700,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            nearestFavourite!,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            // A spinner while checking, otherwise the refresh button.
            if (isChecking)
              const Padding(
                padding: EdgeInsets.all(12),
                child: SizedBox(
                  height: 24,
                  width: 24,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                ),
              )
            else
              IconButton(
                icon: const Icon(Icons.refresh),
                tooltip: 'Refresh my location',
                onPressed: onRefresh,
              ),
          ],
        ),
      ),
    );
  }
}
