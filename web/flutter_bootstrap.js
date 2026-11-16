{{flutter_js}}
{{flutter_build_config}}

// No Flutter service worker (deprecated; it unregisters itself and reloads
// the page). web/sw.js is the one that makes the game installable.
_flutter.loader.load();
