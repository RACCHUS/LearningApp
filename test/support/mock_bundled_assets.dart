import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Serves only [files] (path -> text) as the app's assets for this test.
///
/// The manifest is the binary `AssetManifest.bin` the current Flutter version
/// writes. `AssetManifest.json` is deliberately missing, as it is in a real
/// build, so code that reads it by name finds no assets here either.
void mockBundledAssets(Map<String, String> files) {
  const manifestKey = 'AssetManifest.bin';
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  void evict() {
    for (final key in [manifestKey, 'AssetManifest.json', ...files.keys]) {
      rootBundle.evict(key);
    }
  }

  evict();
  messenger.setMockMessageHandler('flutter/assets', (message) async {
    final key = const StringCodec().decodeMessage(message);
    if (key == manifestKey) {
      return const StandardMessageCodec().encodeMessage({
        for (final path in files.keys)
          path: [
            {'asset': path},
          ],
      });
    }
    return const StringCodec().encodeMessage(files[key]);
  });
  addTearDown(() {
    messenger.setMockMessageHandler('flutter/assets', null);
    evict();
  });
}
