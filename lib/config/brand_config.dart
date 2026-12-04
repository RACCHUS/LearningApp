import 'package:flutter/material.dart';
import 'package:learning_core/learning_core.dart';

/// Flutter application wrapper for [BrandConfigCore] and its theme colors.
///
/// A build can pass a brand file with `--dart-define-from-file=brand.json`, or
/// the same JSON in one value with `--dart-define=BRAND_CONFIG=...`.
class BrandConfig {
  static const String _defineJson = String.fromEnvironment('BRAND_CONFIG');
  static const String _defineAppName = String.fromEnvironment('APP_NAME');

  /// `--dart-define-from-file` turns each key of the file into its own define.
  static const Map<String, String> _defineFileValues = {
    'app_name': String.fromEnvironment('app_name'),
    'tagline': String.fromEnvironment('tagline'),
    'organization_name': String.fromEnvironment('organization_name'),
    'organization_url': String.fromEnvironment('organization_url'),
    'support_email': String.fromEnvironment('support_email'),
    'primary_color_hex': String.fromEnvironment('primary_color_hex'),
    'secondary_color_hex': String.fromEnvironment('secondary_color_hex'),
    'dark_primary_color_hex': String.fromEnvironment('dark_primary_color_hex'),
    'dark_secondary_color_hex':
        String.fromEnvironment('dark_secondary_color_hex'),
    'terms_of_service_url': String.fromEnvironment('terms_of_service_url'),
    'privacy_policy_url': String.fromEnvironment('privacy_policy_url'),
  };

  static BrandConfigCore _instance = _loadInitialConfig();

  static BrandConfigCore _loadInitialConfig() => resolve(
        brandJson: _defineJson,
        fileValues: _defineFileValues,
        appName: _defineAppName,
      );

  /// Builds the configuration from build-time values. An empty value counts as
  /// not given. `BRAND_CONFIG` wins over a brand file, and the file's
  /// `app_name` wins over `APP_NAME`.
  @visibleForTesting
  static BrandConfigCore resolve({
    String brandJson = '',
    Map<String, String> fileValues = const {},
    String appName = '',
  }) {
    if (brandJson.isNotEmpty) {
      return BrandConfigCore.parseJsonString(brandJson);
    }
    return BrandConfigCore.fromJson({
      if (appName.isNotEmpty) 'app_name': appName,
      for (final entry in fileValues.entries)
        if (entry.value.isNotEmpty) entry.key: entry.value,
    });
  }

  /// The active brand configuration for the application.
  static BrandConfigCore get current => _instance;

  /// Sets or overrides the current brand configuration (e.g. for testing or runtime loads).
  static void set(BrandConfigCore config) {
    _instance = config;
  }

  /// Resets the configuration back to build-time or vanilla defaults.
  static void reset() {
    _instance = _loadInitialConfig();
  }

  // Convenience Flutter Color accessors
  static Color get primaryColor => Color(_instance.primaryColorValue);
  static Color get secondaryColor => Color(_instance.secondaryColorValue);
  static Color get darkPrimaryColor => Color(_instance.darkPrimaryColorValue);
  static Color get darkSecondaryColor => Color(_instance.darkSecondaryColorValue);

  static String get appName => _instance.appName;
  static String get tagline => _instance.tagline;
  static String get supportEmail => _instance.supportEmail;
  static String get termsUrl => _instance.termsOfServiceUrl;
  static String get privacyUrl => _instance.privacyPolicyUrl;
}

