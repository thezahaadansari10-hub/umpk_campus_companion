# UMPK Campus Companion

# Group Members
* **Muhammad Zahad Ansari** — `2K24/IT/28`
* **Hamaz** — `2K24/IT/13`
* **Jawad** — `2K24/IT/17`
  
* **Course:** ITE-625 Mobile Application Development (Lab)
* **Instructor:** Prof. Uzair Anees
* **University:** The University of Mirpurkhas (UMPK)
* **GitHub:** [@thezahaadansari10-hub](https://github.com/thezahaadansari10-hub)
A Flutter (Material 3, null-safe) student app: registration with validation,
settings with reminders, a faculty directory, and a live campus map.

## Quick start (details are in the chat answer you received)

1. Paste this folder, then open a terminal inside it.
2. Create the Android/iOS scaffolding (keeps lib/, test/, pubspec.yaml):

       flutter create --project-name umpk_campus_companion --platforms=android,ios .

3. Apply the platform changes in `platform_setup/` (Android: build.gradle.kts;
   iOS: Podfile, Info.plist, AppDelegate).
4. Add your Google Maps key to `android/local.properties`
   (see `android/local.properties.example`). Never put it in a .dart file.
5. Run:

       flutter pub get
       flutter analyze
       flutter test
       flutter run

## Folder map

    lib/main.dart                    app entry point, loads theme/launch count/reminder
    lib/core/constants/              AppConstants, StorageKeys
    lib/core/models/                 AppSettings
    lib/core/services/               StorageService, LauncherService,
                                     NotificationService, LocationService
    lib/core/theme/                  AppTheme (light + dark), ThemeController
    lib/core/utils/                  Validators, DateFormatter, DistanceFormatter,
                                     SpeedFormatter
    lib/features/home/               HomeScreen (Campus Now card, shortcuts)
    lib/features/profile/            RegistrationScreen + StudentProfile model
    lib/features/settings/           SettingsScreen
    lib/features/faculty/            Faculty Directory (call / SMS / email)
    lib/features/map/                MapScreen, CampusPlace model, sample data
    lib/shared/widgets/              AppTextField, FieldErrorText, FormSection
    test/widget_test.dart            RegistrationScreen + Validators tests

## Sample data

The six campus places in `lib/features/map/data/campus_places.dart` and the six
faculty members in `lib/features/faculty/data/faculty_data.dart` are SAMPLES.
Replace them with real details. The website address in
`AppConstants.universityWebsiteUrl` is also a placeholder.

## Privacy

- "Use my location" is OFF by default and is the only thing saved about
  location (a yes/no choice).
- The position is never saved, logged or sent anywhere.
