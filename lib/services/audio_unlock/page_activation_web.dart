import 'package:web/web.dart' as web;

/// Whether the person has tapped, clicked or pressed a key on this page
/// since it loaded. Browsers block speech until then
/// (docs/ui/accessibility/non-reader-research.md, "Browsers stay silent
/// until the first tap"). Browsers without `navigator.userActivation`
/// count as not yet tapped, so the tap-to-hear speaker still shows.
bool pageHasBeenActivated() {
  try {
    return web.window.navigator.userActivation.hasBeenActive;
  } catch (_) {
    return false;
  }
}
