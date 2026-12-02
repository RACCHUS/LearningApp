import 'package:web/web.dart' as web;

/// Reloads the page on the Learn tab, so nothing held in memory survives.
bool restartApp() {
  web.window.history.replaceState(null, '', '#/learn');
  web.window.location.reload();
  return true;
}
