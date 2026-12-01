import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The app turns off google_fonts' runtime fetching (AppTheme.preloadFonts),
/// so every font variant a screen asks for must be bundled under
/// assets/fonts. This test finds every `GoogleFonts.<family>(...)` call,
/// resolves the variant google_fonts would load (its own closest-match rule
/// over the installed package's variant tables) and checks that the exact
/// file name exists and its folder is declared in pubspec.yaml.

const _weightNames = {
  100: 'Thin',
  200: 'ExtraLight',
  300: 'Light',
  400: 'Regular',
  500: 'Medium',
  600: 'SemiBold',
  700: 'Bold',
  800: 'ExtraBold',
  900: 'Black',
};

typedef _Variant = ({int weight, bool italic});

Directory _packageRoot(String name) {
  final config =
      jsonDecode(File('.dart_tool/package_config.json').readAsStringSync())
          as Map<String, dynamic>;
  final pkg = (config['packages'] as List)
      .cast<Map<String, dynamic>>()
      .firstWhere((p) => p['name'] == name);
  final uri = pkg['rootUri'] as String;
  return Directory.fromUri(Uri.parse(uri.endsWith('/') ? uri : '$uri/'));
}

/// Family method -> (API family name, available variants), parsed from the
/// installed google_fonts generated parts.
({String family, Set<_Variant> variants}) _packageFamily(String method) {
  final parts = Directory.fromUri(
    _packageRoot('google_fonts').uri.resolve('lib/src/google_fonts_parts/'),
  );
  for (final file in parts.listSync().whereType<File>()) {
    final source = file.readAsStringSync();
    final start = source.indexOf('static TextStyle $method(');
    if (start < 0) continue;
    final next = source.indexOf('static TextStyle', start + 10);
    final body = source.substring(start, next < 0 ? source.length : next);
    final family = RegExp(r"fontFamily: '([^']+)'").firstMatch(body)!.group(1)!;
    final variants =
        RegExp(
              r'fontWeight: FontWeight\.w(\d)00,\s*fontStyle: FontStyle\.(normal|italic)',
            )
            .allMatches(body)
            .map(
              (m) => (
                weight: int.parse(m.group(1)!) * 100,
                italic: m.group(2) == 'italic',
              ),
            )
            .toSet();
    return (family: family, variants: variants);
  }
  throw StateError('google_fonts has no $method()');
}

_Variant _closest(_Variant wanted, Set<_Variant> available) {
  int score(_Variant v) => v == wanted
      ? -1
      : (wanted.weight - v.weight).abs() ~/ 100 +
            (v.italic != wanted.italic ? 2 : 0);
  return available.reduce((a, b) => score(b) < score(a) ? b : a);
}

String _fileName(String family, _Variant v) {
  final weight = _weightNames[v.weight]!;
  final part = v.italic
      ? (weight == 'Regular' ? 'Italic' : '${weight}Italic')
      : weight;
  return '$family-$part';
}

/// Every requested (method, variant) in lib/.
Map<String, Set<_Variant>> _requestedVariants() {
  final requested = <String, Set<_Variant>>{};
  const named = {'normal': 400, 'bold': 700};
  for (final file in Directory('lib').listSync(recursive: true)) {
    if (file is! File || !file.path.endsWith('.dart')) continue;
    final source = file.readAsStringSync();
    for (final m in RegExp(r'GoogleFonts\.(\w+)\(').allMatches(source)) {
      var method = m.group(1)!;
      if (method == 'pendingFonts') continue;
      // Material 3 text themes use weights 400 and 500.
      if (method.endsWith('TextTheme')) {
        method = method.substring(0, method.length - 'TextTheme'.length);
        requested.putIfAbsent(method, () => {}).addAll(const [
          (weight: 400, italic: false),
          (weight: 500, italic: false),
        ]);
        continue;
      }
      var depth = 1, i = m.end;
      while (depth > 0 && i < source.length) {
        if (source[i] == '(') depth++;
        if (source[i] == ')') depth--;
        i++;
      }
      final args = source.substring(m.end, i - 1);
      expect(
        args.contains('textStyle:') ||
            (args.contains('fontWeight:') &&
                !RegExp(r'FontWeight\.(w\d00|normal|bold)').hasMatch(args)),
        isFalse,
        reason:
            '${file.path}: GoogleFonts.$method weight must be a literal '
            'so this test can check the font is bundled',
      );
      final weights = [
        ...RegExp(
          r'FontWeight\.w(\d)00',
        ).allMatches(args).map((w) => int.parse(w.group(1)!) * 100),
        ...RegExp(
          r'FontWeight\.(normal|bold)\b',
        ).allMatches(args).map((w) => named[w.group(1)]!),
      ];
      final italic = args.contains('FontStyle.italic');
      for (final w in weights.isEmpty ? [400] : weights) {
        requested.putIfAbsent(method, () => {}).add((
          weight: w,
          italic: italic,
        ));
      }
    }
  }
  return requested;
}

void main() {
  test('every google_fonts variant the app requests is bundled', () {
    final bundled = Directory('assets/fonts')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.ttf'))
        .map((f) => f.uri.pathSegments.last.replaceAll('.ttf', ''))
        .toSet();
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final requested = _requestedVariants();
    expect(requested.keys, isNotEmpty);

    final missing = <String>[];
    for (final entry in requested.entries) {
      final pkg = _packageFamily(entry.key);
      for (final variant in entry.value) {
        final name = _fileName(pkg.family, _closest(variant, pkg.variants));
        if (!bundled.contains(name)) {
          missing.add('${entry.key} $variant -> $name.ttf');
        }
      }
    }
    expect(
      missing,
      isEmpty,
      reason:
          'Subset and add these under assets/fonts (see '
          'docs/analytics/ANA_006_PERFORMANCE_BASELINE.md)',
    );

    for (final dir in Directory(
      'assets/fonts',
    ).listSync().whereType<Directory>()) {
      final folder = dir.uri.pathSegments.where((s) => s.isNotEmpty).last;
      expect(
        pubspec,
        contains('- assets/fonts/$folder/'),
        reason: 'assets/fonts/$folder must be declared in pubspec.yaml',
      );
    }
  });

  test('every bundled font folder ships its licence', () {
    for (final dir in Directory(
      'assets/fonts',
    ).listSync().whereType<Directory>()) {
      final names = dir.listSync().map((f) => f.uri.pathSegments.last).toSet();
      expect(
        names.contains('OFL.txt') || names.contains('LICENSE.txt'),
        isTrue,
        reason: dir.path,
      );
    }
  });
}
