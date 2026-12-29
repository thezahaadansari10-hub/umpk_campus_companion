// field_error_text.dart
//
// A small red error message for form controls that have no built-in error
// text, such as radio groups and checkboxes (text fields show their own).

import 'package:flutter/material.dart';

import '../../core/constants/app_constants.dart';

/// Shows a validation error message in the theme's error colour.
class FieldErrorText extends StatelessWidget {
  /// Creates an error message widget.
  const FieldErrorText({super.key, required this.message});

  /// The error text to display.
  final String message;

  /// Builds the padded, red message.
  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppConstants.spacingMedium,
        0,
        AppConstants.spacingMedium,
        AppConstants.spacingMedium,
      ),
      child: Text(
        message,
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.error,
        ),
      ),
    );
  }
}
