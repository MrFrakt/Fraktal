/// Keeps the panel behaving like a machine terminal rather than a desktop app:
///
///  * **Maximized ⇒ fullscreen.** An operator who maximizes the window wants the
///    whole panel, not a title bar and taskbar. Restoring the window leaves
///    fullscreen again, so this never traps anyone in a chromeless screen.
///  * **Never sleep while live.** A screen that blanks mid-shift hides machine
///    state, so a wake lock is held for as long as the HMI is running.
///
/// Both are best-effort: a host that does not implement them degrades to a
/// normal window (see [PanelPlatform]).
library;

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../data/panel_platform.dart';

class PanelWindowWatcher extends StatefulWidget {
  final Widget child;
  final PanelPlatform platform;
  const PanelWindowWatcher({
    super.key,
    required this.child,
    required this.platform,
  });

  @override
  State<PanelWindowWatcher> createState() => _PanelWindowWatcherState();
}

class _PanelWindowWatcherState extends State<PanelWindowWatcher>
    with WidgetsBindingObserver {
  bool _fullscreen = false;
  bool? _target;
  int _syncGeneration = 0;
  Size? _lastSize;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Hold the wake lock for the whole session, not just while in fullscreen:
    // a windowed panel showing an alarm must stay lit too.
    unawaited(widget.platform.setKeepAwake(true));
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncFullscreen());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(widget.platform.setKeepAwake(false));
    super.dispose();
  }

  @override
  void didChangeMetrics() {
    super.didChangeMetrics();
    unawaited(_syncFullscreen());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    // Some hosts drop a wake lock when the app is backgrounded; re-take it.
    if (state == AppLifecycleState.resumed) {
      unawaited(widget.platform.setKeepAwake(true));
    }
  }

  /// Follows the window size: at (or within a hair of) the display size the
  /// window is maximized, so go fullscreen; anything smaller returns to a
  /// normal window. Web is excluded — a browser only grants fullscreen from a
  /// user gesture, so it gets an explicit button instead.
  Future<void> _syncFullscreen() async {
    final platform = widget.platform;
    if (!platform.canToggleFullscreen || platform.needsFullscreenGesture) {
      return;
    }
    final view = WidgetsBinding.instance.platformDispatcher.views.firstOrNull;
    if (view == null) return;
    final logical = view.physicalSize / view.devicePixelRatio;
    if (logical.isEmpty) return;
    if (_lastSize == logical) return;
    _lastSize = logical;

    final display = view.display.size / view.devicePixelRatio;
    // A maximized window is inset only by the taskbar/title bar; treat anything
    // covering nearly the whole display as "the operator wants the full panel".
    const slack = 96.0;
    final maximized = logical.width >= display.width - slack &&
        logical.height >= display.height - slack;
    // Compare with the state last asked for, not the state last reached: a
    // maximize then a quick restore must send the restore even while the
    // first request is still in flight, and only the newest answer counts,
    // or the window stays fullscreen (M13).
    if (maximized == (_target ?? _fullscreen)) return;
    _target = maximized;
    final generation = ++_syncGeneration;
    bool reached;
    try {
      reached = await platform.setFullscreen(maximized);
    } on Object {
      // A failed channel call must not leave _target set forever, which
      // would swallow every later change as "already asked for".
      if (generation == _syncGeneration) _target = null;
      return;
    }
    if (!mounted || generation != _syncGeneration) return;
    _fullscreen = reached;
    _target = null;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
