// lib/license_config.dart
// All licensing settings are in this file.
class LicenseConfig {
  /// >>> TRIAL LENGTH <<<  (default 7 days, in minutes)
  /// Change defaultValue, or override for one run without editing:
  ///   flutter run --dart-define=TRIAL_MINUTES=60
  static const int trialMinutes =
      int.fromEnvironment('TRIAL_MINUTES', defaultValue: 7 * 24 * 60);

  /// Your Cloudflare Worker address.
  static const String serverUrl = 'https://badmincab-license.codepattarai.workers.dev/';

  // Product IDs to create in Play Console. Prices are set there, not here.
  static const String founderProduct = 'badmincab_pro_founder'; // NZ$1
  static const String introProduct = 'badmincab_pro_intro'; // NZ$5
  static const String regularProduct = 'badmincab_pro'; // NZ$27

  static const int founderLimit = 100;

  /// End of 31 Dec 2027, New Zealand time.
  static final DateTime introEnds = DateTime.utc(2027, 12, 31, 11);
}
