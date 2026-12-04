import 'dart:convert';

/// Brand specification and theme metadata for white-label forks.
///
/// Features are not switched here. An administrator switches them at
/// `/admin/features`, and the server enforces it. A `features` block in an
/// older brand file is ignored, as it always was.
class BrandConfigCore {
  final String appName;
  final String tagline;
  final String organizationName;
  final String organizationUrl;
  final String supportEmail;
  final String primaryColorHex;
  final String secondaryColorHex;
  final String darkPrimaryColorHex;
  final String darkSecondaryColorHex;
  final String termsOfServiceUrl;
  final String privacyPolicyUrl;

  const BrandConfigCore({
    this.appName = 'LearningApp',
    this.tagline = 'Evidence-based mastery learning for everyone',
    this.organizationName = 'LearningApp Open Project',
    this.organizationUrl = 'https://github.com/RACCHUS/LearningApp',
    this.supportEmail = 'support@example.org',
    this.primaryColorHex = '#0288D1',
    this.secondaryColorHex = '#00897B',
    this.darkPrimaryColorHex = '#4FC3F7',
    this.darkSecondaryColorHex = '#80CBC4',
    this.termsOfServiceUrl = '/terms',
    this.privacyPolicyUrl = '/privacy',
  });

  /// Factory creating default vanilla configuration.
  factory BrandConfigCore.vanilla() => const BrandConfigCore();

  /// Parse from JSON map.
  factory BrandConfigCore.fromJson(Map<String, dynamic> json) {
    return BrandConfigCore(
      appName: json['app_name'] as String? ?? 'LearningApp',
      tagline: json['tagline'] as String? ??
          'Evidence-based mastery learning for everyone',
      organizationName:
          json['organization_name'] as String? ?? 'LearningApp Open Project',
      organizationUrl: json['organization_url'] as String? ??
          'https://github.com/RACCHUS/LearningApp',
      supportEmail: json['support_email'] as String? ?? 'support@example.org',
      primaryColorHex: json['primary_color_hex'] as String? ?? '#0288D1',
      secondaryColorHex: json['secondary_color_hex'] as String? ?? '#00897B',
      darkPrimaryColorHex:
          json['dark_primary_color_hex'] as String? ?? '#4FC3F7',
      darkSecondaryColorHex:
          json['dark_secondary_color_hex'] as String? ?? '#80CBC4',
      termsOfServiceUrl: json['terms_of_service_url'] as String? ?? '/terms',
      privacyPolicyUrl: json['privacy_policy_url'] as String? ?? '/privacy',
    );
  }

  /// Parses brand configuration from a JSON string.
  static BrandConfigCore parseJsonString(String rawJson) {
    try {
      final decoded = json.decode(rawJson);
      if (decoded is Map<String, dynamic>) {
        return BrandConfigCore.fromJson(decoded);
      }
    } catch (_) {
      // Fallback on decode failure
    }
    return BrandConfigCore.vanilla();
  }

  Map<String, dynamic> toJson() => {
        'app_name': appName,
        'tagline': tagline,
        'organization_name': organizationName,
        'organization_url': organizationUrl,
        'support_email': supportEmail,
        'primary_color_hex': primaryColorHex,
        'secondary_color_hex': secondaryColorHex,
        'dark_primary_color_hex': darkPrimaryColorHex,
        'dark_secondary_color_hex': darkSecondaryColorHex,
        'terms_of_service_url': termsOfServiceUrl,
        'privacy_policy_url': privacyPolicyUrl,
      };

  /// Parses an ARGB integer from a hex color string (e.g. #0288D1 -> 0xFF0288D1).
  static int parseHexColor(String hexString, {int fallback = 0xFF0288D1}) {
    var hex = hexString.replaceAll('#', '').trim();
    if (hex.length == 6) {
      hex = 'FF$hex';
    }
    if (hex.length == 8) {
      final parsed = int.tryParse(hex, radix: 16);
      if (parsed != null) return parsed;
    }
    return fallback;
  }

  int get primaryColorValue => parseHexColor(primaryColorHex, fallback: 0xFF0288D1);
  int get secondaryColorValue =>
      parseHexColor(secondaryColorHex, fallback: 0xFF00897B);
  int get darkPrimaryColorValue =>
      parseHexColor(darkPrimaryColorHex, fallback: 0xFF4FC3F7);
  int get darkSecondaryColorValue =>
      parseHexColor(darkSecondaryColorHex, fallback: 0xFF80CBC4);
}

