import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/providers/support_provider.dart';
import 'package:learning_pwa/widgets/support/support_link_tile.dart';

void main() {
  group('parseSupportLink', () {
    test('accepts only the payment provider\'s own payment-link pages', () {
      expect(
        parseSupportLink('https://buy.stripe.com/abc_123-XY'),
        Uri.parse('https://buy.stripe.com/abc_123-XY'),
      );
      expect(parseSupportLink('https://donate.stripe.com/abc'), isNotNull);
    });

    test('refuses anything else', () {
      for (final bad in <Object?>[
        null,
        42,
        '',
        'http://buy.stripe.com/abc',
        'https://buy.stripe.com.evil.example/abc',
        'https://evil.example/buy.stripe.com/abc',
        'https://user@buy.stripe.com/abc',
        'https://buy.stripe.com:8443/abc',
        'https://buy.stripe.com/abc?next=https://evil.example',
        'https://buy.stripe.com/abc#x',
        'https://buy.stripe.com/a/b',
        'https://buy.stripe.com/',
        'javascript:alert(1)',
      ]) {
        expect(parseSupportLink(bad), isNull, reason: '$bad');
      }
    });
  });

  group('supportLinkProvider', () {
    Future<Uri?> read({
      required bool enabled,
      required Future<dynamic> Function() fetch,
    }) async {
      final container = ProviderContainer(
        overrides: [
          supportEnabledProvider.overrideWithValue(enabled),
          supportLinkFetcherProvider.overrideWithValue(fetch),
        ],
      );
      addTearDown(container.dispose);
      return container.read(supportLinkProvider.future);
    }

    test('switch off: the server is not asked at all', () async {
      var calls = 0;
      final link = await read(
        enabled: false,
        fetch: () async {
          calls++;
          return {'enabled': true, 'url': 'https://buy.stripe.com/abc'};
        },
      );
      expect(link, isNull);
      expect(calls, 0);
    });

    test('switch on: returns the payment page the server gives', () async {
      final link = await read(
        enabled: true,
        fetch: () async => {
          'enabled': true,
          'url': 'https://buy.stripe.com/abc',
        },
      );
      expect(link, Uri.parse('https://buy.stripe.com/abc'));
    });

    test('server says off, sends a bad address, or fails: no link', () async {
      expect(
        await read(enabled: true, fetch: () async => {'enabled': false}),
        isNull,
      );
      expect(
        await read(
          enabled: true,
          fetch: () async => {
            'enabled': true,
            'url': 'https://evil.example/pay',
          },
        ),
        isNull,
      );
      expect(
        await read(enabled: true, fetch: () async => 'unexpected'),
        isNull,
      );
      expect(
        await read(
          enabled: true,
          fetch: () async => throw StateError('offline'),
        ),
        isNull,
      );
    });
  });

  group('SupportLinkTile', () {
    Future<List<Uri>> pump(
      WidgetTester tester, {
      required Uri? link,
      bool opens = true,
    }) async {
      final opened = <Uri>[];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            supportLinkProvider.overrideWith((ref) async => link),
            supportLinkOpenerProvider.overrideWithValue((uri) async {
              opened.add(uri);
              return opens;
            }),
          ],
          child: const MaterialApp(
            home: Scaffold(body: Column(children: [SupportLinkTile()])),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return opened;
    }

    testWidgets('renders nothing while there is no link', (tester) async {
      await pump(tester, link: null);
      expect(find.byKey(const Key('settings-support-link')), findsNothing);
      expect(find.textContaining('Support'), findsNothing);
      expect(find.byType(Divider), findsNothing);
    });

    testWidgets('shows one entry that says what it is and is not', (
      tester,
    ) async {
      await pump(tester, link: Uri.parse('https://buy.stripe.com/abc'));
      expect(find.text('Support LearningApp'), findsOneWidget);
      expect(find.textContaining('voluntary contribution'), findsOneWidget);
      expect(find.textContaining('not tax-deductible'), findsOneWidget);
      expect(find.textContaining('unlocks nothing'), findsOneWidget);
    });

    testWidgets('opens the payment page outside the app', (tester) async {
      final opened = await pump(
        tester,
        link: Uri.parse('https://buy.stripe.com/abc'),
      );
      await tester.tap(find.byKey(const Key('settings-support-link')));
      await tester.pumpAndSettle();
      expect(opened, [Uri.parse('https://buy.stripe.com/abc')]);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('says so when the page cannot be opened', (tester) async {
      await pump(
        tester,
        link: Uri.parse('https://buy.stripe.com/abc'),
        opens: false,
      );
      await tester.tap(find.byKey(const Key('settings-support-link')));
      await tester.pumpAndSettle();
      expect(find.text('Could not open the payment page.'), findsOneWidget);
    });
  });
}
