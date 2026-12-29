// launcher_service.dart
//
// Opens other apps on the phone: the Phone app (call), the Messages app (SMS)
// and the Email app. It uses the url_launcher package.
//
// A "link" such as tel:03000000001 tells the phone which app to open. We
// build the link as a Uri, then ask the phone to launch it.

import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

/// Helper methods for calling, texting and emailing.
///
/// Every method returns true if the other app was opened, or false if it
/// could not be (for example, the phone has no email app). Each method is
/// wrapped in try-catch, so a missing app never crashes our app.
///
/// The private constructor stops anyone from creating an object of this
/// class; the methods are used directly, e.g. `LauncherService.callNumber(...)`.
class LauncherService {
  LauncherService._();

  /// Opens the Phone app with [number] ready to dial.
  ///
  /// Example: `callNumber('0300 0000001')` opens the dialler with 03000000001.
  static Future<bool> callNumber(String number) async {
    try {
      final String cleaned = _cleanNumber(number);
      if (cleaned.isEmpty) {
        return false;
      }
      final Uri uri = Uri(scheme: 'tel', path: cleaned);
      return await launchUrl(uri);
    } catch (error) {
      debugPrint('LauncherService.callNumber failed: $error');
      return false;
    }
  }

  /// Opens the Messages app with a new text to [number].
  ///
  /// If [message] is given, it is placed in the message box ready to send.
  /// Example: `sendSms('03000000001', message: 'Hello, sir')`.
  static Future<bool> sendSms(String number, {String? message}) async {
    try {
      final String cleaned = _cleanNumber(number);
      if (cleaned.isEmpty) {
        return false;
      }
      return await launchUrl(_buildSmsUri(cleaned, message));
    } catch (error) {
      debugPrint('LauncherService.sendSms failed: $error');
      return false;
    }
  }

  /// Opens the Email app with a new email to [address].
  ///
  /// [subject] and [body] are optional and pre-fill the email.
  /// Example: `sendEmail('faculty1@example.com', subject: 'Question')`.
  static Future<bool> sendEmail(
    String address, {
    String? subject,
    String? body,
  }) async {
    try {
      final String trimmed = address.trim();
      if (trimmed.isEmpty) {
        return false;
      }

      // Build the part after "?" by hand. `encodeComponent` turns a space
      // into %20, which every email app understands. (Uri's
      // `queryParameters` would turn spaces into "+", so we avoid it.)
      final List<String> parts = <String>[];
      if (subject != null && subject.isNotEmpty) {
        parts.add('subject=${Uri.encodeComponent(subject)}');
      }
      if (body != null && body.isNotEmpty) {
        parts.add('body=${Uri.encodeComponent(body)}');
      }

      final Uri uri = Uri(
        scheme: 'mailto',
        path: trimmed,
        query: parts.isEmpty ? null : parts.join('&'),
      );
      return await launchUrl(uri);
    } catch (error) {
      debugPrint('LauncherService.sendEmail failed: $error');
      return false;
    }
  }

  /// Opens a web page in the phone's browser.
  ///
  /// Only secure `https://` links are allowed. Returns true if the browser
  /// was opened, or false if the link is not a valid https link or no
  /// browser could open it.
  /// Example: `openWebsite('https://www.example.com')`.
  static Future<bool> openWebsite(String url) async {
    try {
      // `Uri.parse` throws an error for badly written links; the catch
      // below turns that into `false`.
      final Uri uri = Uri.parse(url.trim());
      if (uri.scheme != 'https') {
        return false;
      }
      // "externalApplication" opens the user's own browser app.
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (error) {
      debugPrint('LauncherService.openWebsite failed: $error');
      return false;
    }
  }

  /// Opens Google Maps with directions to a place.
  ///
  /// With [walking] true (the default) the route is for walking, using
  /// `travelmode=walking`. With [walking] false no travel mode is sent, so
  /// Google Maps chooses its usual one (normally driving).
  ///
  /// It uses the official Google Maps URL, which needs NO API key. Because
  /// no starting point is given, Google Maps starts from the phone's current
  /// location. If the Google Maps app is installed it opens there, otherwise
  /// in the browser. Returns true if something was opened, or false if the
  /// coordinates are not valid or nothing could open the link.
  ///
  /// Example: `openDirections(25.5256, 69.0162)` opens walking directions.
  static Future<bool> openDirections(
    double lat,
    double lng, {
    bool walking = true,
  }) async {
    try {
      // Latitude must be -90..90 and longitude -180..180.
      final bool isValid = lat.isFinite &&
          lng.isFinite &&
          lat >= -90 &&
          lat <= 90 &&
          lng >= -180 &&
          lng <= 180;
      if (!isValid) {
        return false;
      }

      final String travelMode = walking ? '&travelmode=walking' : '';
      final Uri uri = Uri.parse(
        'https://www.google.com/maps/dir/?api=1&destination=$lat,$lng'
        '$travelMode',
      );
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (error) {
      debugPrint('LauncherService.openDirections failed: $error');
      return false;
    }
  }

  /// Builds the sms link. Android and iOS write the message part differently.
  ///
  /// Android: sms:0300?body=Hello%20sir
  /// iOS:     sms:0300&body=Hello%20sir
  static Uri _buildSmsUri(String number, String? message) {
    // No message: a simple "sms:number" link works everywhere.
    if (message == null || message.isEmpty) {
      return Uri(scheme: 'sms', path: number);
    }

    final String body = Uri.encodeComponent(message);

    if (defaultTargetPlatform == TargetPlatform.iOS) {
      // iOS expects "&" (not "?") before body, so we write the link as text.
      return Uri.parse('sms:$number&body=$body');
    }
    return Uri(scheme: 'sms', path: number, query: 'body=$body');
  }

  /// Removes spaces, hyphens and brackets from a phone number.
  ///
  /// Only digits and a leading "+" are kept.
  /// Example: "0300-000 0001" -> "03000000001"
  static String _cleanNumber(String number) {
    return number.replaceAll(RegExp(r'[^0-9+]'), '');
  }
}
