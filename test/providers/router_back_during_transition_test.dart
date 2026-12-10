import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/providers/router_provider.dart';

/// What the browser sends when the address changes (Back, Forward).
Future<void> browserGoTo(WidgetTester tester, String location) async {
  final message = const JSONMethodCodec().encodeMethodCall(
    MethodCall('pushRouteInformation', {'location': location, 'state': null}),
  );
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    'flutter/navigation',
    message,
    (_) {},
  );
}

/// The app's shape: a shell around Learn, and a pictures screen outside it
/// that Learn opens with `go`.
GoRouter miniRouter({required bool instant}) {
  Page<void> page(GoRouterState state, Widget child) => instant
      ? instantPage(state, child)
      : MaterialPage<void>(key: state.pageKey, child: child);
  return GoRouter(
    initialLocation: '/learn',
    routes: [
      ShellRoute(
        pageBuilder: (context, state, child) => page(
          state,
          Scaffold(
            body: child,
            bottomNavigationBar: const SizedBox(height: 40, child: Text('NAV')),
          ),
        ),
        routes: [
          GoRoute(
            path: '/learn',
            builder: (c, s) => const Scaffold(body: Text('LEARN')),
          ),
        ],
      ),
      GoRoute(
        path: '/literacy',
        pageBuilder: (c, s) => page(s, const Scaffold(body: Text('PICTURES'))),
      ),
    ],
  );
}

void main() {
  group('browser Back while a screen is still sliding in', () {
    // The old shell stayed mounted under a sliding screen; Back mounted a
    // second shell with the same navigator key and Learn's page was dropped
    // (a blank screen with only the bottom navigation).
    for (final delay in [0, 50, 150, 250]) {
      testWidgets('Learn comes back whole after ${delay}ms', (tester) async {
        final router = miniRouter(instant: true);
        await tester.pumpWidget(MaterialApp.router(routerConfig: router));
        await tester.pumpAndSettle();

        router.go('/literacy');
        await tester.pump();
        await tester.pump(Duration(milliseconds: delay));
        await browserGoTo(tester, '/learn');
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('LEARN').hitTestable(), findsOneWidget);
        expect(find.text('PICTURES'), findsNothing);

        // Forward straight back again also works.
        await browserGoTo(tester, '/literacy');
        await tester.pump();
        await browserGoTo(tester, '/learn');
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('LEARN').hitTestable(), findsOneWidget);
      });
    }

    testWidgets('with sliding pages the same steps break (the old bug)', (
      tester,
    ) async {
      final router = miniRouter(instant: false);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();
      router.go('/literacy');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      await browserGoTo(tester, '/learn');
      await tester.pump();
      expect(
        tester.takeException().toString(),
        contains('Duplicate GlobalKey'),
      );
    });
  });

  group('the real router uses instant pages where it must', () {
    late ProviderContainer container;
    setUp(() => container = ProviderContainer());
    tearDown(() => container.dispose());

    /// Every address passed to `go(...)` as a string literal in lib/, with
    /// interpolations as `*` and without the query.
    Set<String> goTargetsInSource() {
      final targets = <String>{};
      final call = RegExp(r'\.go\(');
      final literal = RegExp(r"'(/[^']*)'");
      for (final file in Directory('lib').listSync(recursive: true)) {
        if (file is! File || !file.path.endsWith('.dart')) continue;
        final source = file.readAsStringSync();
        for (final match in call.allMatches(source)) {
          // The call's arguments, up to its closing bracket.
          var depth = 1;
          var end = match.end;
          while (end < source.length && depth > 0) {
            final c = source[end];
            if (c == '(') depth++;
            if (c == ')') depth--;
            end++;
          }
          final args = source.substring(match.end, end);
          for (final m in literal.allMatches(args)) {
            targets.add(
              m
                  .group(1)!
                  .split('?')
                  .first
                  .replaceAll(
                    RegExp(r'\$\{[^}]*\}|\$[A-Za-z_][A-Za-z0-9_.]*'),
                    '*',
                  ),
            );
          }
        }
      }
      return targets;
    }

    bool matches(String pattern, String target) {
      final a = pattern.split('/');
      final b = target.split('/');
      if (a.length != b.length) return false;
      for (var i = 0; i < a.length; i++) {
        if (a[i].startsWith(':') || b[i] == '*' || b[i].contains('*')) continue;
        if (a[i] != b[i]) return false;
      }
      return true;
    }

    testWidgets('the shell, and every screen opened with go outside it', (
      tester,
    ) async {
      final router = container.read(routerProvider);
      late BuildContext context;
      await tester.pumpWidget(
        Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
      );
      GoRouterState state(String path, [String pattern = '']) => GoRouterState(
        router.configuration,
        uri: Uri.parse(path),
        matchedLocation: path,
        fullPath: pattern.isEmpty ? path : pattern,
        pathParameters: {
          for (final part in pattern.split('/'))
            if (part.startsWith(':')) part.substring(1): 'x',
        },
        pageKey: ValueKey(path),
      );

      final shell = router.configuration.routes.whereType<ShellRoute>().single;
      expect(shell.builder, isNull);
      expect(
        shell.pageBuilder!(context, state('/learn'), const SizedBox()),
        isA<NoTransitionPage<void>>(),
      );

      // Top-level routes outside the shell that render a screen.
      final topLevel = router.configuration.routes.whereType<GoRoute>().where(
        (r) => r.builder != null || r.pageBuilder != null,
      );
      final targets = goTargetsInSource();
      expect(targets, contains('/literacy'));
      final offenders = <String>[];
      final checked = <String>{};
      for (final target in targets) {
        // go_router takes the first route that matches, in order.
        final route = topLevel
            .where((r) => matches(r.path, target))
            .firstOrNull;
        if (route != null) {
          checked.add(route.path);
          final page = route.pageBuilder?.call(
            context,
            state(target.replaceAll('*', 'x'), route.path),
          );
          if (page is! NoTransitionPage) {
            offenders.add('${route.path} (go(\'$target\'))');
          }
        }
      }
      expect(checked, containsAll(['/literacy', '/literacy/who', '/words']));
      expect(
        offenders,
        isEmpty,
        reason:
            'Screens opened with go() must use instantPage() in '
            'router_provider.dart, or a quick browser Back blanks Learn.',
      );
    });
  });
}
