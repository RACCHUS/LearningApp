import 'package:flutter/material.dart';

/// Colours for the "Learn to read and write" path on Learn.
///
/// The reading path is a separate path, so it has its own paper-like look
/// instead of the app's cyan. It differs from the rest of the screen by
/// lightness and warmth, not only hue, so it stays distinct in grayscale and
/// for colour-blind learners. See docs/ui/visual/colors.md#reading-path.
///
/// Contrast (WCAG 2.x), checked in test/theme/reading_path_colors_test.dart:
/// light: text 14.3:1, muted 8.5:1, button label 5.7:1, border vs page 4.8:1;
/// dark: text 13.1:1, muted 9.9:1, button label 8.9:1, border vs page 8.4:1.
@immutable
class ReadingPathColors extends ThemeExtension<ReadingPathColors> {
  final Color card;
  final Color border;
  final Color text;
  final Color mutedText;
  final Color button;
  final Color onButton;

  const ReadingPathColors({
    required this.card,
    required this.border,
    required this.text,
    required this.mutedText,
    required this.button,
    required this.onButton,
  });

  /// Cream paper with dark brown ink and a mid-brown Start button. The
  /// Start button stands out from the card no more than the app's main
  /// button does from the page (4.7:1 vs 4.8:1); a darker brown (8.5:1)
  /// drew the eye first (decision log §1.11, I6).
  static const ReadingPathColors light = ReadingPathColors(
    card: Color(0xFFF3E9D2),
    border: Color(0xFF8A6A3A),
    text: Color(0xFF1F1A12),
    mutedText: Color(0xFF4A3F2E),
    button: Color(0xFF82603A),
    onButton: Colors.white,
  );

  /// A cream card would glare on the dark page (15.4:1), so dark mode uses
  /// deep warm brown with cream text. The Start button is a muted tan, about
  /// as bright as the app's main button: a bright cream one drew the eye
  /// before the main choices did (decision log §1.11, I5).
  static const ReadingPathColors dark = ReadingPathColors(
    card: Color(0xFF2A2118),
    border: Color(0xFFC9A66B),
    text: Color(0xFFF3E9D2),
    mutedText: Color(0xFFD9CBB0),
    button: Color(0xFFCFB78C),
    onButton: Color(0xFF1F1A12),
  );

  /// The theme's colours, or the variant matching its brightness when a
  /// theme (for example in a test) doesn't register the extension.
  static ReadingPathColors of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<ReadingPathColors>() ??
        (theme.brightness == Brightness.dark ? dark : light);
  }

  @override
  ReadingPathColors copyWith({
    Color? card,
    Color? border,
    Color? text,
    Color? mutedText,
    Color? button,
    Color? onButton,
  }) {
    return ReadingPathColors(
      card: card ?? this.card,
      border: border ?? this.border,
      text: text ?? this.text,
      mutedText: mutedText ?? this.mutedText,
      button: button ?? this.button,
      onButton: onButton ?? this.onButton,
    );
  }

  @override
  ReadingPathColors lerp(ReadingPathColors? other, double t) {
    if (other == null) return this;
    return ReadingPathColors(
      card: Color.lerp(card, other.card, t)!,
      border: Color.lerp(border, other.border, t)!,
      text: Color.lerp(text, other.text, t)!,
      mutedText: Color.lerp(mutedText, other.mutedText, t)!,
      button: Color.lerp(button, other.button, t)!,
      onButton: Color.lerp(onButton, other.onButton, t)!,
    );
  }
}
