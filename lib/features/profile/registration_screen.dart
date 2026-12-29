// registration_screen.dart
//
// The Student Registration screen. It collects personal details, residency,
// campus interests and notification preferences, and checks them with form
// validation before registering. Saving the data will be added later.

import 'package:flutter/material.dart';

import '../../core/constants/app_constants.dart';
import '../../core/models/app_settings.dart';
import '../../core/services/storage_service.dart';
import '../../core/utils/validators.dart';
import '../../shared/widgets/app_text_field.dart';
import '../../shared/widgets/field_error_text.dart';
import '../../shared/widgets/form_section.dart';
import 'models/student_profile.dart';

/// The two residency choices a student can pick from.
///
/// An enum is safer than plain text because typos become compile errors.
/// Each value also carries a [label] that is shown to the user.
enum Residency {
  dayScholar('Day Scholar'),
  hostelResident('Hostel Resident');

  /// Creates a residency option with its display text.
  const Residency(this.label);

  /// The readable name shown in the UI and in the summary.
  final String label;
}

/// The registration screen.
///
/// It is a [StatefulWidget] because the selected radio, checkbox and switch
/// values change while the user interacts with the form.
class RegistrationScreen extends StatefulWidget {
  /// Creates the registration screen.
  ///
  /// Pass [initialProfile] and [initialSettings] to open the screen in
  /// "edit" mode with every field already filled in. Leave them out for a
  /// new, empty registration.
  const RegistrationScreen({
    super.key,
    this.initialProfile,
    this.initialSettings,
  });

  /// The saved profile used to pre-fill the form, or null for an empty form.
  final StudentProfile? initialProfile;

  /// The saved switch values used to pre-fill the form, or null for defaults.
  final AppSettings? initialSettings;

  /// Creates the object that stores this screen's changing data.
  @override
  State<RegistrationScreen> createState() => _RegistrationScreenState();
}

/// Holds the form data and builds the registration screen.
class _RegistrationScreenState extends State<RegistrationScreen> {
  // The key that lets us ask the Form to validate all of its fields.
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  // One controller per text field, so we can read what the user typed.
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _rollNumberController = TextEditingController();
  final TextEditingController _departmentController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _mobileController = TextEditingController();
  final TextEditingController _emergencyController = TextEditingController();

  // The selected residency. Null means nothing is selected yet.
  Residency? _residency;

  // Campus interests and whether each one is ticked.
  final Map<String, bool> _interests = <String, bool>{
    'Sports': false,
    'Societies': false,
    'Library': false,
  };

  // Notification preferences.
  bool _classReminders = false;
  bool _emailNotices = false;

  // Whether the user confirmed the information is correct.
  bool _confirmed = false;

  // The service that saves data on the phone.
  final StorageService _storage = StorageService();

  // True while the profile is being saved. Used to show a spinner on the
  // Register button and to ignore extra taps.
  bool _isSaving = false;

  /// Runs once when the screen is first created.
  ///
  /// If we were given saved data (Edit Profile), copy it into the fields,
  /// radio, checkboxes and switches so the form starts pre-filled.
  @override
  void initState() {
    super.initState();

    final StudentProfile? profile = widget.initialProfile;
    if (profile != null) {
      _nameController.text = profile.name;
      _rollNumberController.text = profile.rollNumber;
      _departmentController.text = profile.department;
      _emailController.text = profile.email;
      _mobileController.text = profile.mobile;
      _emergencyController.text = profile.emergencyContact;
      _residency = _residencyFromLabel(profile.residency);

      // Tick each saved interest. Unknown names are ignored safely.
      for (final String interest in profile.interests) {
        if (_interests.containsKey(interest)) {
          _interests[interest] = true;
        }
      }
    }

    final AppSettings? settings = widget.initialSettings;
    if (settings != null) {
      _classReminders = settings.remindersOn;
      _emailNotices = settings.emailNoticesOn;
    }
  }

  /// Turns saved text like "Day Scholar" back into a [Residency] value.
  ///
  /// Returns null if the text is empty or not recognised, which simply
  /// means "nothing selected".
  Residency? _residencyFromLabel(String label) {
    for (final Residency option in Residency.values) {
      if (option.label == label) {
        return option;
      }
    }
    return null;
  }

  /// Frees the controllers when the screen is closed.
  ///
  /// Controllers keep resources alive; not disposing them causes memory leaks.
  @override
  void dispose() {
    _nameController.dispose();
    _rollNumberController.dispose();
    _departmentController.dispose();
    _emailController.dispose();
    _mobileController.dispose();
    _emergencyController.dispose();
    super.dispose();
  }

  /// Runs when the Register button is pressed.
  ///
  /// Steps: validate -> save to the phone -> show a message -> go back home.
  /// It is `async` because saving takes a little time, and we `await` it so
  /// the success message is only shown after the data is really saved.
  Future<void> _onRegisterPressed() async {
    // Ignore taps while a save is already running.
    if (_isSaving) {
      return;
    }

    // `validate()` runs every validator. If any fails, Flutter shows the
    // error messages and we stop here.
    if (!_formKey.currentState!.validate()) {
      return;
    }

    // Show the spinner on the button.
    setState(() => _isSaving = true);

    final bool saved = await _saveRegistration();

    // IMPORTANT: check `mounted` after every `await` before using `context`.
    // While we were waiting, the user may have left this screen (for example
    // with the back button). A closed screen has no valid context, so using
    // it could crash the app or show messages in the wrong place.
    if (!mounted) {
      return;
    }

    // Saving is finished, so hide the spinner.
    setState(() => _isSaving = false);

    if (!saved) {
      // Stay on this screen so the user can try again.
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not save your profile. Please try again.'),
        ),
      );
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Registration successful')),
    );

    // Wait until the user closes the summary dialog.
    await showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('Registration Summary'),
          content: SingleChildScrollView(child: Text(_buildSummary())),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('OK'),
            ),
          ],
        );
      },
    );

    // Another `await` happened (the dialog), so check `mounted` again.
    if (!mounted) {
      return;
    }

    // Go back to the HomeScreen.
    Navigator.of(context).pop();
  }

  /// Saves the settings and the profile to the phone.
  ///
  /// Returns true only if both were saved. The profile is saved last because
  /// saving it also sets `is_registered` to true; this way the student is
  /// never marked as registered when something failed earlier.
  Future<bool> _saveRegistration() async {
    // The Register screen does not control dark mode, so load the current
    // settings first and keep that value unchanged.
    final AppSettings current = await _storage.loadSettings();
    final bool settingsSaved = await _storage.saveSettings(
      AppSettings(
        darkMode: current.darkMode,
        remindersOn: _classReminders,
        emailNoticesOn: _emailNotices,
      ),
    );
    if (!settingsSaved) {
      return false;
    }

    // Build the profile from what the user typed and chose.
    final StudentProfile profile = StudentProfile(
      name: _nameController.text.trim(),
      rollNumber: _rollNumberController.text.trim(),
      email: _emailController.text.trim(),
      mobile: _mobileController.text.trim(),
      department: _departmentController.text.trim(),
      emergencyContact: _emergencyController.text.trim(),
      residency: _residency?.label ?? '',
      // Keep only the interests that are ticked.
      interests: _interests.entries
          .where((MapEntry<String, bool> entry) => entry.value)
          .map((MapEntry<String, bool> entry) => entry.key)
          .toList(),
    );

    // This also sets `is_registered` to true.
    return _storage.saveProfile(profile);
  }

  /// Resets every field and option back to its starting state.
  ///
  /// `reset()` clears the text fields and any error messages; `setState`
  /// updates the radio, checkbox and switch values we store ourselves.
  void _onClearPressed() {
    // Close the keyboard first.
    FocusScope.of(context).unfocus();
    _formKey.currentState!.reset();
    _nameController.clear();
    _rollNumberController.clear();
    _departmentController.clear();
    _emailController.clear();
    _mobileController.clear();
    _emergencyController.clear();
    setState(() {
      _residency = null;
      _interests.updateAll((String name, bool ticked) => false);
      _classReminders = false;
      _emailNotices = false;
      _confirmed = false;
    });
  }

  /// Turns the entered data into readable text for the summary dialog.
  String _buildSummary() {
    // Keep only the interests that are ticked.
    final List<String> chosenInterests = _interests.entries
        .where((MapEntry<String, bool> entry) => entry.value)
        .map((MapEntry<String, bool> entry) => entry.key)
        .toList();

    return 'Name: ${_nameController.text.trim()}\n'
        'Roll Number: ${_rollNumberController.text.trim()}\n'
        'Department: ${_departmentController.text.trim()}\n'
        'Email: ${_emailController.text.trim()}\n'
        'Mobile: ${_mobileController.text.trim()}\n'
        'Emergency Contact: ${_emergencyController.text.trim()}\n'
        'Residency: ${_residency?.label ?? '-'}\n'
        'Interests: ${chosenInterests.isEmpty ? 'None' : chosenInterests.join(', ')}\n'
        'Class reminders: ${_classReminders ? 'On' : 'Off'}\n'
        'Email notices: ${_emailNotices ? 'On' : 'Off'}';
  }

  /// Builds the Residency radio buttons with a required-field check.
  ///
  /// [FormField] connects a non-text control to the Form, so `validate()`
  /// also checks it and we can show an error message below the group.
  Widget _buildResidencyOptions() {
    return FormField<Residency>(
      // We check our own `_residency` variable (not the field's copy) so a
      // value pre-filled by "Edit Profile" counts as selected.
      validator: (_) => Validators.requiredSelection<Residency>(
        _residency,
        message: 'Please select your residency',
      ),
      autovalidateMode: AutovalidateMode.onUserInteraction,
      builder: (FormFieldState<Residency> field) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            // RadioGroup stores the selected value for its radio tiles.
            RadioGroup<Residency>(
              groupValue: _residency,
              onChanged: (Residency? value) {
                setState(() => _residency = value);
                field.didChange(value);
              },
              child: Column(
                children: Residency.values.map((Residency option) {
                  return RadioListTile<Residency>(
                    value: option,
                    title: Text(option.label),
                  );
                }).toList(),
              ),
            ),
            if (field.hasError) FieldErrorText(message: field.errorText!),
          ],
        );
      },
    );
  }

  /// Builds one checkbox tile for every entry in [_interests].
  Widget _buildInterestOptions() {
    return Column(
      children: _interests.keys.map((String interest) {
        return CheckboxListTile(
          title: Text(interest),
          value: _interests[interest],
          onChanged: (bool? checked) {
            setState(() => _interests[interest] = checked ?? false);
          },
        );
      }).toList(),
    );
  }

  /// Builds the "information is correct" checkbox, which must be ticked.
  Widget _buildConfirmation() {
    return FormField<bool>(
      initialValue: false,
      validator: (bool? value) => Validators.mustBeChecked(
        value,
        message: 'Please confirm the information is correct',
      ),
      autovalidateMode: AutovalidateMode.onUserInteraction,
      builder: (FormFieldState<bool> field) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            CheckboxListTile(
              title: const Text('I confirm that the information is correct'),
              value: _confirmed,
              onChanged: (bool? checked) {
                setState(() => _confirmed = checked ?? false);
                field.didChange(checked ?? false);
              },
            ),
            if (field.hasError) FieldErrorText(message: field.errorText!),
          ],
        );
      },
    );
  }

  /// Builds the two preference switches.
  Widget _buildPreferenceSwitches() {
    return Column(
      children: <Widget>[
        SwitchListTile(
          title: const Text('Enable class reminders'),
          value: _classReminders,
          onChanged: (bool value) => setState(() => _classReminders = value),
        ),
        SwitchListTile(
          title: const Text('Receive university notices by email'),
          value: _emailNotices,
          onChanged: (bool value) => setState(() => _emailNotices = value),
        ),
      ],
    );
  }

  /// Builds the whole screen.
  @override
  Widget build(BuildContext context) {
    const SizedBox gap = SizedBox(height: AppConstants.spacingLarge);
    const SizedBox smallGap = SizedBox(height: AppConstants.spacingMedium);
    final ColorScheme colors = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Student Registration')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppConstants.spacingMedium),
          // Hide the keyboard when the user scrolls the form.
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          // Centre the form and stop it from getting too wide on big screens.
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppConstants.maxContentWidth,
              ),
              // The Form groups all fields so they can be validated together.
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    FormSection(
                      title: 'Personal Details',
                      // Text fields need padding because they sit in a card.
                      child: Padding(
                        padding: const EdgeInsets.all(AppConstants.spacingMedium),
                        child: Column(
                        children: <Widget>[
                          AppTextField(
                            controller: _nameController,
                            label: 'Full Name',
                            hint: 'e.g. Ayesha Khan',
                            icon: Icons.person_outline,
                            keyboardType: TextInputType.name,
                            textCapitalization: TextCapitalization.words,
                            validator: Validators.fullName,
                          ),
                          smallGap,
                          AppTextField(
                            controller: _rollNumberController,
                            label: 'Roll Number',
                            hint: 'e.g. 21-CS-042',
                            icon: Icons.badge_outlined,
                            keyboardType: TextInputType.text,
                            textCapitalization: TextCapitalization.characters,
                            validator: Validators.rollNumber,
                          ),
                          smallGap,
                          AppTextField(
                            controller: _departmentController,
                            label: 'Department',
                            hint: 'e.g. Computer Science',
                            icon: Icons.school_outlined,
                            keyboardType: TextInputType.text,
                            textCapitalization: TextCapitalization.words,
                            validator: Validators.department,
                          ),
                          smallGap,
                          AppTextField(
                            controller: _emailController,
                            label: 'University Email',
                            hint: 'e.g. name@university.edu.pk',
                            icon: Icons.email_outlined,
                            keyboardType: TextInputType.emailAddress,
                            validator: Validators.email,
                          ),
                          smallGap,
                          AppTextField(
                            controller: _mobileController,
                            label: 'Mobile Number',
                            hint: 'e.g. 03001234567',
                            icon: Icons.phone_outlined,
                            keyboardType: TextInputType.phone,
                            validator: Validators.mobileNumber,
                          ),
                          smallGap,
                          AppTextField(
                            controller: _emergencyController,
                            label: 'Emergency Contact Number',
                            hint: 'e.g. 03111234567',
                            icon: Icons.contact_phone_outlined,
                            keyboardType: TextInputType.phone,
                            // Last field in the group, so the keyboard shows "Done".
                            textInputAction: TextInputAction.done,
                            // Passes the student's own number so the validator
                            // can make sure the two numbers are different.
                            validator: (String? value) =>
                                Validators.emergencyContact(
                                  value,
                                  _mobileController.text,
                                ),
                          ),
                        ],
                      ),
                      ),
                    ),
                    gap,
                    FormSection(
                      title: 'Residency',
                      child: _buildResidencyOptions(),
                    ),
                    gap,
                    FormSection(
                      title: 'Campus Interests',
                      child: _buildInterestOptions(),
                    ),
                    gap,
                    FormSection(
                      title: 'Preferences',
                      child: _buildPreferenceSwitches(),
                    ),
                    gap,
                    FormSection(
                      title: 'Confirmation',
                      child: _buildConfirmation(),
                    ),
                    gap,
                    // Full-width button: the Column stretches it across.
                    FilledButton(
                      onPressed: _onRegisterPressed,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                      ),
                      // While saving, show a small spinner instead of the text.
                      // `onPrimary` is the colour that is readable on the
                      // button's background in both light and dark mode.
                      child: _isSaving
                          ? SizedBox(
                              height: 22,
                              width: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                                color: colors.onPrimary,
                              ),
                            )
                          : const Text('Register'),
                    ),
                    smallGap,
                    // Secondary action: outlined so it looks less important.
                    OutlinedButton.icon(
                      // Disabled while saving so the form can't change mid-save.
                      onPressed: _isSaving ? null : _onClearPressed,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Clear Form'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
