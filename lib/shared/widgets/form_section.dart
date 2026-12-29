// form_section.dart
//
// A reusable block for forms: a heading followed by a card holding the group's
// content. Using it for every group keeps spacing and style consistent.

import 'package:flutter/material.dart';

import '../../core/constants/app_constants.dart';

/// A titled group of form content placed inside a [Card].
class FormSection extends StatelessWidget {
  /// Creates a form section.
  const FormSection({super.key, required this.title, required this.child});

  /// The heading shown above the card.
  final String title;

  /// The content of the section (fields, tiles, ...).
  final Widget child;

  /// Builds the heading and the card.
  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        // The heading uses the theme's text style so it adapts to light/dark.
        Text(
          title,
          style: theme.textTheme.titleMedium?.copyWith(
            color: theme.colorScheme.primary,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: AppConstants.spacingSmall),
        // antiAlias clips tap ripples to the card's rounded corners.
        Card(clipBehavior: Clip.antiAlias, child: child),
      ],
    );
  }
}
