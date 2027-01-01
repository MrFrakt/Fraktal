import 'dart:async';

import 'package:flutter/material.dart';

import '../domain/types.dart';
import '../localization/localized_text.dart';
import '../state/app_state.dart';
import 'app_theme.dart';

/// Shared non-safety hold-to-run gesture. The PLC owns the release checks
/// and expires the request after 750 ms without a refresh (§7.6.1a).
class HeldManualButton extends StatefulWidget {
  final AppState app;
  final String node;
  final CommandInfo command;
  final String label;
  final bool Function() canHold;
  final VoidCallback explain;

  const HeldManualButton({
    super.key,
    required this.app,
    required this.node,
    required this.command,
    required this.label,
    required this.canHold,
    required this.explain,
  });

  @override
  State<HeldManualButton> createState() => _HeldManualButtonState();
}

class _HeldManualButtonState extends State<HeldManualButton>
    with WidgetsBindingObserver {
  static const _refreshPeriod = Duration(milliseconds: 300);
  Timer? _refresh;
  int? _pointer;
  VoidCallback? _release;
  bool _refreshing = false;
  bool _releasing = false;
  // The pointer of a hold the widget stopped on its own (refusal, route,
  // lifecycle). Its eventual lift completes FilledButton's tap, which must
  // not explain the release conditions a second time.
  int? _stoppedPointer;
  int _generation = 0;

  bool get _allowed =>
      widget.canHold() &&
      widget.app.link == LinkState.live &&
      (ModalRoute.of(context)?.isCurrent ?? true) &&
      (WidgetsBinding.instance.lifecycleState == null ||
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  void _start(PointerDownEvent event) {
    if (_pointer != null || _releasing || !_allowed) return;
    final app = widget.app;
    final root = app.owningUnitOf(widget.node);
    if (root == null) return;
    final repo = app.repo;
    final target = widget.node;
    final command = widget.command.value;
    final generation = ++_generation;
    _pointer = event.pointer;
    _release = () async {
      _releasing = true;
      try {
        await repo.manualHeld(root.path, target, command, false);
      } on Object {
        // The controller's deadline covers a lost release.
      } finally {
        _releasing = false;
      }
    };
    Future<void> refresh() async {
      if (!_allowed) {
        _stop();
        return;
      }
      if (_refreshing) return;
      _refreshing = true;
      var accepted = false;
      try {
        accepted = await repo.manualHeld(root.path, target, command, true);
      } on Object {
        // The same release path handles a refusal and an unavailable link.
      } finally {
        _refreshing = false;
      }
      if (!accepted && mounted && generation == _generation) {
        _stop();
        widget.explain();
      }
    }

    _refresh = Timer.periodic(_refreshPeriod, (_) => refresh());
    unawaited(refresh());
    setState(() {});
  }

  void _stop({bool rebuild = true, bool keepPointer = false}) {
    final release = _release;
    _generation++;
    _refresh?.cancel();
    _refresh = null;
    _release = null;
    // A lifecycle/route stop has no later pointer-up to clear the claim. Only a
    // real pointer-up keeps it briefly so FilledButton does not explain a
    // successful hold as a keyboard tap.
    if (!keepPointer) {
      _stoppedPointer = _pointer;
      _pointer = null;
    }
    if (release == null) return;
    release();
    if (rebuild && mounted) setState(() {});
  }

  void _end(PointerEvent event) {
    if (_stoppedPointer == event.pointer) {
      scheduleMicrotask(() => _stoppedPointer = null);
      return;
    }
    if (_pointer != event.pointer) return;
    _stop(keepPointer: true);
    // FilledButton can deliver the tap later in the same pointer dispatch.
    // Keep the pointer claim until then so a successful hold doesn't explain.
    scheduleMicrotask(() => _pointer = null);
  }

  @override
  void didUpdateWidget(covariant HeldManualButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.app != widget.app ||
        oldWidget.node != widget.node ||
        oldWidget.command.value != widget.command.value ||
        !_allowed) {
      _stop(rebuild: false);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) _stop(rebuild: false);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _stop();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stop(rebuild: false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: _start,
    onPointerUp: _end,
    onPointerCancel: _end,
    child: FilledButton.tonal(
      style: _release != null
          ? FilledButton.styleFrom(
              backgroundColor: kOperatorActionColor,
              foregroundColor: Colors.white,
            )
          : null,
      // Keyboard activation can explain the release conditions without
      // creating a hold that has no corresponding pointer-up event.
      onPressed: () {
        if (_pointer == null && _stoppedPointer == null) widget.explain();
      },
      child: LText(widget.label),
    ),
  );
}
