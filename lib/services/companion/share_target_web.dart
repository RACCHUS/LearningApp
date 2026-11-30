import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

/// Registers `share_sw.js` under `./share/` so a link shared to the
/// installed app is turned into the "Add from a link" form on the device
/// (see the worker for why). The worker controls no page and caches
/// nothing. Failures are ignored: sharing is a convenience, and pasting a
/// link always works.
Future<void> registerShareTarget() async {
  try {
    if (!web.window.navigator.has('serviceWorker')) return;
    await web.window.navigator.serviceWorker
        .register('share_sw.js'.toJS, web.RegistrationOptions(scope: './share/'))
        .toDart;
  } catch (_) {}
}
