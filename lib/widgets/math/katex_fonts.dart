import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Loads flutter_math_fork's KaTeX fonts after the first frame.
///
/// Flutter web downloads every font in `FontManifest.json` before it draws
/// anything. The 20 KaTeX files (about 300 KB) were on that critical path
/// even for visitors who never open math. Release builds remove them from
/// the manifest (`tool/web_release_postprocess.py`) and this loader
/// registers them in the background instead. Text that already uses them is
/// laid out again when they arrive (Flutter's fonts-changed notification).
///
/// When the manifest still lists KaTeX (tests, debug and un-processed
/// builds), this does nothing: the engine has already loaded them.
class KatexFonts {
  KatexFonts._();

  static const _prefix = 'packages/flutter_math_fork';
  static const _dir = '$_prefix/lib/katex_fonts/fonts';

  /// Family suffix -> font files (same set as the package's pubspec).
  static const Map<String, List<String>> families = {
    'KaTeX_Main': [
      'KaTeX_Main-Regular',
      'KaTeX_Main-Italic',
      'KaTeX_Main-Bold',
      'KaTeX_Main-BoldItalic',
    ],
    'KaTeX_Math': ['KaTeX_Math-Italic', 'KaTeX_Math-BoldItalic'],
    'KaTeX_AMS': ['KaTeX_AMS-Regular'],
    'KaTeX_Caligraphic': [
      'KaTeX_Caligraphic-Regular',
      'KaTeX_Caligraphic-Bold',
    ],
    'KaTeX_Fraktur': ['KaTeX_Fraktur-Regular', 'KaTeX_Fraktur-Bold'],
    'KaTeX_SansSerif': [
      'KaTeX_SansSerif-Regular',
      'KaTeX_SansSerif-Bold',
      'KaTeX_SansSerif-Italic',
    ],
    'KaTeX_Script': ['KaTeX_Script-Regular'],
    'KaTeX_Typewriter': ['KaTeX_Typewriter-Regular'],
    'KaTeX_Size1': ['KaTeX_Size1-Regular'],
    'KaTeX_Size2': ['KaTeX_Size2-Regular'],
    'KaTeX_Size3': ['KaTeX_Size3-Regular'],
    'KaTeX_Size4': ['KaTeX_Size4-Regular'],
  };

  static Future<void>? _loading;

  @visibleForTesting
  static void resetForTest() => _loading = null;

  /// Safe to call many times; loads at most once and never throws.
  static Future<void> ensureLoaded({AssetBundle? bundle}) =>
      _loading ??= _load(bundle ?? rootBundle);

  static Future<void> _load(AssetBundle bundle) async {
    try {
      final manifest = await bundle.loadString('FontManifest.json');
      if (manifest.contains('$_prefix/KaTeX_Main')) return;
      await Future.wait([
        for (final entry in families.entries)
          (FontLoader(
            '$_prefix/${entry.key}',
          )..addFonts(entry.value, bundle)).load(),
      ]);
    } catch (error) {
      debugPrint('KaTeX fonts not loaded: $error');
    }
  }
}

extension on FontLoader {
  void addFonts(List<String> files, AssetBundle bundle) {
    for (final file in files) {
      addFont(bundle.load('${KatexFonts._dir}/$file.ttf'));
    }
  }
}
