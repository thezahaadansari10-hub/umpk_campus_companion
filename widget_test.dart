// widget_test.dart
//
// Tests for the Student Registration screen and the validators.
// Run them with `flutter test`.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:umpk_campus_companion/core/utils/validators.dart';
import 'package:umpk_campus_companion/features/profile/registration_screen.dart';

/// Opens the registration screen inside a MaterialApp, like the real app.
Future<void> pumpRegistrationScreen(WidgetTester tester) async {
  await tester.pumpWidget(const MaterialApp(home: RegistrationScreen()));
}

/// Scrolls the form until [finder] is visible, then taps it.
///
/// The form is long, so buttons at the bottom start off screen.
Future<void> tapAfterScrolling(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  group('RegistrationScreen', () {
    testWidgets('shows the title, the fields and the buttons', (tester) async {
      await pumpRegistrationScreen(tester);

      expect(find.text('Student Registration'), findsOneWidget);
      expect(find.text('Full Name'), findsOneWidget);
      expect(find.text('Roll Number'), findsOneWidget);
      expect(find.text('Department'), findsOneWidget);
      expect(find.text('University Email'), findsOneWidget);
      expect(find.text('Mobile Number'), findsOneWidget);
      expect(find.text('Emergency Contact Number'), findsOneWidget);
      expect(find.text('Register'), findsOneWidget);
      expect(find.text('Clear Form'), findsOneWidget);
    });

    testWidgets('shows validation errors when Register is tapped empty',
        (tester) async {
      await pumpRegistrationScreen(tester);

      await tapAfterScrolling(tester, find.text('Register'));

      expect(find.text('Full name is required'), findsOneWidget);
      expect(find.text('Roll number is required'), findsOneWidget);
      expect(find.text('Department is required'), findsOneWidget);
      expect(find.text('Email is required'), findsOneWidget);
      expect(find.text('Mobile number is required'), findsOneWidget);
      expect(
        find.text('Emergency contact number is required'),
        findsOneWidget,
      );
      expect(find.text('Please select your residency'), findsOneWidget);
      expect(
        find.text('Please confirm the information is correct'),
        findsOneWidget,
      );
    });

    testWidgets('Clear Form empties the fields', (tester) async {
      await pumpRegistrationScreen(tester);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Full Name'),
        'Ayesha Khan',
      );
      await tester.pump();
      expect(find.text('Ayesha Khan'), findsOneWidget);

      await tapAfterScrolling(tester, find.text('Clear Form'));

      expect(find.text('Ayesha Khan'), findsNothing);
    });
  });

  group('Validators', () {
    test('fullName', () {
      expect(Validators.fullName('Ayesha Khan'), isNull);
      expect(Validators.fullName(''), isNotNull);
      expect(Validators.fullName('Al'), isNotNull);
    });

    test('rollNumber', () {
      expect(Validators.rollNumber('21-CS-042'), isNull);
      expect(Validators.rollNumber('A-1'), isNotNull);
      expect(Validators.rollNumber('21_CS_042'), isNotNull);
    });

    test('department', () {
      expect(Validators.department('Computer Science'), isNull);
      expect(Validators.department('CS'), isNotNull);
      expect(Validators.department('Arts & Design'), isNotNull);
    });

    test('email', () {
      expect(Validators.email('ayesha@umpk.edu.pk'), isNull);
      expect(Validators.email('ayesha.umpk.edu.pk'), isNotNull);
    });

    test('mobileNumber', () {
      expect(Validators.mobileNumber('03001234567'), isNull);
      expect(Validators.mobileNumber('0300123456'), isNotNull);
      expect(Validators.mobileNumber('04001234567'), isNotNull);
    });

    test('emergencyContact must differ from the student mobile', () {
      expect(Validators.emergencyContact('03111234567', '03001234567'), isNull);
      expect(
        Validators.emergencyContact('03001234567', '03001234567'),
        isNotNull,
      );
    });
  });
}
