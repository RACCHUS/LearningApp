import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/widgets/math/katex_fonts.dart';

/// Serves a chosen FontManifest.json and records every font file requested.
class _FakeBundle extends CachingAssetBundle {
  _FakeBundle(this.manifest);
  final String manifest;
  final requested = <String>[];

  @override
  Future<ByteData> load(String key) async {
    if (key == 'FontManifest.json') {
      return ByteData.sublistView(utf8.encode(manifest));
    }
    requested.add(key);
    return ByteData(0);
  }
}

const _untrimmed =
    '[{"family":"MaterialIcons","fonts":[]},'
    '{"family":"packages/flutter_math_fork/KaTeX_Main","fonts":[]}]';
const _trimmed = '[{"family":"MaterialIcons","fonts":[]}]';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(KatexFonts.resetForTest);

  test('does nothing when the manifest already loads KaTeX', () async {
    final bundle = _FakeBundle(_untrimmed);
    await KatexFonts.ensureLoaded(bundle: bundle);
    expect(bundle.requested, isEmpty);
  });

  test(
    'loads all 20 KaTeX files once when the release manifest omits them',
    () async {
      final bundle = _FakeBundle(_trimmed);
      await KatexFonts.ensureLoaded(bundle: bundle);
      await KatexFonts.ensureLoaded(bundle: bundle); // memoised
      expect(bundle.requested, hasLength(20));
      expect(bundle.requested.toSet(), hasLength(20));
      expect(
        bundle.requested,
        everyElement(
          startsWith('packages/flutter_math_fork/lib/katex_fonts/fonts/'),
        ),
      );
      expect(
        bundle.requested,
        contains(
          'packages/flutter_math_fork/lib/katex_fonts/fonts/KaTeX_Main-Regular.ttf',
        ),
      );
    },
  );

  test('families and files match the flutter_math_fork pubspec exactly', () {
    // A mismatch would make a trimmed release render math in the wrong font.
    final config =
        jsonDecode(File('.dart_tool/package_config.json').readAsStringSync())
            as Map<String, dynamic>;
    final pkg = (config['packages'] as List)
        .cast<Map<String, dynamic>>()
        .firstWhere((p) => p['name'] == 'flutter_math_fork');
    final rootUri = pkg['rootUri'] as String;
    final root = Uri.parse(rootUri.endsWith('/') ? rootUri : '$rootUri/');
    final pubspec = File.fromUri(
      root.resolve('pubspec.yaml'),
    ).readAsStringSync();

    final declared = <String, Set<String>>{};
    String? family;
    for (final line in const LineSplitter().convert(pubspec)) {
      final f = RegExp(r'^\s*- family:\s*(\S+)').firstMatch(line);
      if (f != null) {
        family = f.group(1);
        declared[family!] = {};
      }
      final a = RegExp(r'asset:\s*\S*/(KaTeX_[^/]+)\.ttf').firstMatch(line);
      if (a != null && family != null) declared[family]!.add(a.group(1)!);
    }

    expect(declared.keys.toSet(), KatexFonts.families.keys.toSet());
    for (final entry in KatexFonts.families.entries) {
      expect(declared[entry.key], entry.value.toSet(), reason: entry.key);
    }
  });
}
