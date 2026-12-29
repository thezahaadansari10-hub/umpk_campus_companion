// faculty_screen.dart
//
// The Faculty Directory screen. It lists every faculty member in a card and
// lets the student call, text or email them with one tap.

import 'package:flutter/material.dart';

import '../../core/constants/app_constants.dart';
import '../../core/services/launcher_service.dart';
import 'data/faculty_data.dart';
import 'models/faculty_member.dart';

/// The message put in the SMS box when the student taps the SMS button.
const String _smsMessage = 'Assalam o Alaikum, I am a student of UMPK.';

/// The subject put in the email when the student taps the Email button.
const String _emailSubject = 'Query from a UMPK student';

/// The Faculty Directory screen.
///
/// It is a [StatelessWidget] because the list never changes while the screen
/// is open, so there is nothing to remember or update.
class FacultyScreen extends StatelessWidget {
  /// Creates the faculty screen.
  const FacultyScreen({super.key});

  /// Builds the screen: an AppBar and a scrolling list of faculty cards.
  @override
  Widget build(BuildContext context) {
    const List<FacultyMember> members = FacultyData.members;

    return Scaffold(
      appBar: AppBar(title: const Text('Faculty Directory')),
      body: SafeArea(
        // Centre the list and stop the cards from getting too wide on big
        // screens or tablets.
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppConstants.maxContentWidth,
            ),
            // ListView.builder creates cards only when they scroll into view,
            // which keeps long lists fast.
            child: ListView.builder(
              padding: const EdgeInsets.all(AppConstants.spacingMedium),
              itemCount: members.length,
              itemBuilder: (BuildContext context, int index) {
                return Padding(
                  padding: const EdgeInsets.only(
                    bottom: AppConstants.spacingMedium,
                  ),
                  child: _FacultyCard(member: members[index]),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// One card showing a faculty member and their three action buttons.
///
/// The leading underscore makes this class private to this file.
class _FacultyCard extends StatelessWidget {
  /// Creates a card for [member].
  const _FacultyCard({required this.member});

  /// The faculty member shown on this card.
  final FacultyMember member;

  /// Runs a launch action and tells the user if it failed.
  ///
  /// [action] opens another app and returns true or false. If it returns
  /// false (for example, no email app is installed), a SnackBar is shown.
  Future<void> _runAction(
    BuildContext context,
    Future<bool> Function() action,
  ) async {
    final bool opened = await action();

    // Check `context.mounted` after the `await`. The user may have left this
    // screen while the other app was opening, and using the context of a
    // closed screen is unsafe.
    if (!context.mounted) {
      return;
    }
    if (!opened) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No app found to complete this action.')),
      );
    }
  }

  /// Makes initials from a name, e.g. "Sample Faculty 1" -> "SF".
  ///
  /// Titles that end with a dot (like "Dr.") are skipped. If the name has no
  /// usable words, a "?" is returned so the avatar is never empty.
  String _initials(String name) {
    final List<String> words = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((String word) => word.isNotEmpty && !word.endsWith('.'))
        .toList();

    if (words.isEmpty) {
      return '?';
    }
    final String first = words.first[0];
    final String second = words.length > 1 ? words[1][0] : '';
    return (first + second).toUpperCase();
  }

  /// Builds the card: avatar and details on top, action buttons below.
  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppConstants.spacingMedium),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                // The initials are decoration; the name is read aloud right
                // beside it, so screen readers skip the avatar.
                ExcludeSemantics(
                  child: CircleAvatar(
                    radius: 26,
                    backgroundColor: colors.primaryContainer,
                    foregroundColor: colors.onPrimaryContainer,
                    child: Text(
                      _initials(member.name),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: AppConstants.spacingMedium),
                // Expanded lets long names wrap instead of overflowing.
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        member.name,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        member.designation,
                        style: theme.textTheme.bodyMedium,
                      ),
                      Text(
                        member.department,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppConstants.spacingSmall),
            // The three action buttons, aligned to the right.
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                IconButton.filledTonal(
                  icon: const Icon(Icons.call_outlined),
                  tooltip: 'Call ${member.name}',
                  onPressed: () => _runAction(
                    context,
                    () => LauncherService.callNumber(member.phone),
                  ),
                ),
                const SizedBox(width: AppConstants.spacingSmall),
                IconButton.filledTonal(
                  icon: const Icon(Icons.sms_outlined),
                  tooltip: 'SMS ${member.name}',
                  onPressed: () => _runAction(
                    context,
                    () => LauncherService.sendSms(
                      member.phone,
                      message: _smsMessage,
                    ),
                  ),
                ),
                const SizedBox(width: AppConstants.spacingSmall),
                IconButton.filledTonal(
                  icon: const Icon(Icons.email_outlined),
                  tooltip: 'Email ${member.name}',
                  onPressed: () => _runAction(
                    context,
                    () => LauncherService.sendEmail(
                      member.email,
                      subject: _emailSubject,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
