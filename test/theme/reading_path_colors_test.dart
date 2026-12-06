import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/theme/app_theme.dart';
import 'package:learning_pwa/theme/contrast.dart';
import 'package:learning_pwa/theme/reading_path_colors.dart';

void main() {
  // Themes are built while tests are registered, so switch the web fonts
  // off first: they cannot be loaded in tests and don't change contrast.
  AppTheme.useWebFonts = false;

  group('ReadingPathColors (docs/ui/visual/colors.md#reading-path)', () {
    for (final entry in {
      'light': (AppTheme.lightTheme(), ReadingPathColors.light),
      'dark': (AppTheme.darkTheme(), ReadingPathColors.dark),
    }.entries) {
      final theme = entry.value.$1;
      final colors = entry.value.$2;

      test('${entry.key} theme registers its reading colours', () {
        expect(theme.extension<ReadingPathColors>(), colors);
      });

      test('${entry.key} reading card meets WCAG AA', () {
        expect(contrastRatio(colors.text, colors.card), greaterThanOrEqualTo(7));
        expect(contrastRatio(colors.mutedText, colors.card),
            greaterThanOrEqualTo(4.5));
        expect(contrastRatio(colors.onButton, colors.button),
            greaterThanOrEqualTo(7));
        // The Start button and the card edge are control boundaries (1.4.11).
        expect(contrastRatio(colors.button, colors.card),
            greaterThanOrEqualTo(3));
        expect(contrastRatio(colors.border, theme.scaffoldBackgroundColor),
            greaterThanOrEqualTo(3));
      });
    }
  });

  group('Filled buttons use the accent in both themes (colors.md#buttons)', () {
    for (final entry in {
      'light': AppTheme.lightTheme(),
      'dark': AppTheme.darkTheme(),
    }.entries) {
      testWidgets('${entry.key}: filled is primary, tonal is not',
          (tester) async {
        final theme = entry.value;
        late BuildContext ctx;
        await tester.pumpWidget(MaterialApp(
          theme: theme,
          home: Builder(builder: (context) {
            ctx = context;
            return Column(children: [
              FilledButton(
                key: const Key('filled'),
                onPressed: () {},
                child: const Text('Main'),
              ),
              FilledButton.tonal(
                key: const Key('tonal'),
                onPressed: () {},
                child: const Text('Second'),
              ),
            ]);
          }),
        ));
        Color background(Key key) {
          final material = tester.widget<Material>(find.descendant(
            of: find.byKey(key),
            matching: find.byType(Material),
          ).first);
          return material.color!;
        }

        final scheme = Theme.of(ctx).colorScheme;
        expect(background(const Key('filled')), scheme.primary);
        expect(background(const Key('tonal')), isNot(scheme.primary));
        expect(contrastRatio(scheme.onPrimary, scheme.primary),
            greaterThanOrEqualTo(4.5));
        expect(
          contrastRatio(scheme.onSecondaryContainer, scheme.secondaryContainer),
          greaterThanOrEqualTo(4.5),
        );
      });
    }
  });
}
