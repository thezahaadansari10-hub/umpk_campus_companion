// app_text_field.dart
//
// A reusable text input used by forms across the app. Writing the decoration
// once here means every field looks the same and forms stay short.

import 'package:flutter/material.dart';

import '../../core/constants/app_constants.dart';

/// A [TextFormField] with a label, hint, prefix icon and outline border.
///
/// The screen that uses it owns the [controller], so the screen can read the
/// typed text and must also dispose the controller.
class AppTextField extends StatelessWidget {
  /// Creates a styled text field.
  const AppTextField({
    super.key,
    required this.controller,
    required this.label,
    required this.hint,
    required this.icon,
    required this.keyboardType,
    this.textCapitalization = TextCapitalization.none,
    this.textInputAction = TextInputAction.next,
    this.validator,
  });

  /// Holds and controls the text typed into the field.
  final TextEditingController controller;

  /// The title that floats above the field (e.g. "Full Name").
  final String label;

  /// A grey example shown while the field is empty.
  final String hint;

  /// The icon shown at the start of the field.
  final IconData icon;

  /// Chooses the on-screen keyboard (email, phone, plain text, ...).
  final TextInputType keyboardType;

  /// Whether the keyboard auto-capitalises words or letters.
  final TextCapitalization textCapitalization;

  /// What the keyboard's action key does (usually "next"; "done" on the last).
  final TextInputAction textInputAction;

  /// Checks the text; returns an error message, or null when it is valid.
  final FormFieldValidator<String>? validator;

  /// Builds the field with its decoration.
  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      textCapitalization: textCapitalization,
      textInputAction: textInputAction,
      validator: validator,
      // Show errors only after the user has started typing, then re-check
      // on every change so the message disappears once it is fixed.
      autovalidateMode: AutovalidateMode.onUserInteraction,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: Icon(icon),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppConstants.borderRadius),
        ),
      ),
    );
  }
}
