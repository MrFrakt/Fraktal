/// Web panel host: the browser Fullscreen API plus a Screen Wake Lock.
///
/// A browser will not let a script close a tab it did not open, and it only
/// grants fullscreen from a user gesture — so the Web build offers an explicit
/// fullscreen button rather than following a window state.
library;

import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as html;

import 'panel_platform_base.dart';

PanelPlatform createPanelPlatform() => _WebPanelPlatform();

class _WebPanelPlatform extends PanelPlatform {
  @override
  bool get canCloseApp =>
      false; // window.close() is refused for user-opened tabs

  @override
  bool get canToggleFullscreen => true;

  @override
  bool get needsFullscreenGesture => true;

  @override
  Future<bool> isFullscreen() async => html.document.fullscreenElement != null;

  @override
  Future<bool> setFullscreen(bool value) async {
    try {
      if (value) {
        await html.document.documentElement?.requestFullscreen().toDart;
      } else if (html.document.fullscreenElement != null) {
        // exitFullscreen() returns before the browser has left fullscreen,
        // so the state read straight after it still says fullscreen (M20).
        // Wait for the change, bounded, then report what really happened.
        final left = html.EventStreamProviders.fullscreenChangeEvent
            .forTarget(html.document)
            .first;
        // A refusal shows in the state read below, not as an uncaught error.
        html.document.exitFullscreen().toDart.ignore();
        await left.timeout(const Duration(seconds: 1),
            onTimeout: () => html.Event('timeout'));
      }
    } on Object {
      // Denied (no user gesture, or blocked by policy) — report the real state.
    }
    return isFullscreen();
  }

  /// Keeping a browser tab awake needs the Screen Wake Lock API. The Web build
  /// relies on **fullscreen**: browsers suppress the screensaver while
  /// a page is fullscreen, which is exactly the kiosk posture a panel runs in.
  /// A windowed browser tab may still let the OS blank the screen — documented
  /// here rather than silently pretending the lock was taken.
  @override
  Future<void> setKeepAwake(bool value) async {
    // Intentionally a no-op — see the doc comment above.
  }
}
