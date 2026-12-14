/// In-app floating on-screen keyboard for touch panels (no package; Core O9
/// minimum-surface). A [TouchTextField] registers with the [OnScreenKeyboardController]
/// when it gains focus; the controller raises a root [Overlay] entry rendering the
/// keyboard. The layout adapts to the field's [TextInputType] — a numeric pad for
/// number fields, a compact alpha layout otherwise.
///
/// When the keyboard is disabled (HMI config) the fields behave as ordinary
/// editable fields and the platform soft keyboard is used, so a desktop with a
/// physical keyboard is never obstructed.
library;

import 'dart:async';

import 'package:flutter/material.dart';

import 'app_theme.dart' show ControlScale, UiMetrics;

/// The active field the keyboard is feeding. Held by the controller so key taps
/// mutate the right [TextEditingController] at its cursor.
class _ActiveField {
  final TextEditingController controller;
  final TextInputType keyboardType;
  final bool obscure;
  final VoidCallback? onSubmit;
  final ValueChanged<String>? onChanged;
  final int? maxLength;
  _ActiveField(this.controller, this.keyboardType, this.obscure, this.onSubmit,
      this.onChanged, this.maxLength);
}

/// Owns keyboard visibility and dispatches key presses to the focused field.
/// AppState holds one instance; [KeyboardScope] exposes it down the tree.
class OnScreenKeyboardController extends ChangeNotifier {
  bool enabled = true;
  _ActiveField? _field;

  bool get hasField => _field != null;
  TextInputType? get activeType => _field?.keyboardType;
  bool get obscure => _field?.obscure ?? false;

  /// Height the visible keyboard occupies at the bottom of the screen. The app
  /// reserves exactly this much, so the keyboard can never cover the field (or
  /// that field's submit button) it is feeding. 0 when hidden.
  ///
  /// Set from the active [UiMetrics] so the keys grow with the size preset —
  /// a keyboard is the densest cluster of tap targets in the whole HMI.
  double numericHeight =
      UiMetrics.of(ControlScale.compact).keyboardNumericHeight;
  double alphaHeight = UiMetrics.of(ControlScale.compact).keyboardAlphaHeight;

  double get reservedHeight => _field == null
      ? 0
      : (keyboardTypeIsNumeric(activeType) ? numericHeight : alphaHeight);

  /// Called when the operator changes the control-size preset.
  void applyMetrics(UiMetrics metrics) {
    if (numericHeight == metrics.keyboardNumericHeight &&
        alphaHeight == metrics.keyboardAlphaHeight) {
      return;
    }
    numericHeight = metrics.keyboardNumericHeight;
    alphaHeight = metrics.keyboardAlphaHeight;
    notifyListeners();
  }

  void setEnabled(bool value) {
    if (enabled == value) return;
    enabled = value;
    if (!value) hide();
    notifyListeners();
  }

  /// A [TouchTextField] that gained focus registers here. The panel is rendered
  /// by the app as a SIBLING of the content (not an overlay inside it), so the
  /// reserved space genuinely removes it from the content's area — an overlay
  /// would still float over the field and its submit button.
  void attach(
    TextEditingController controller,
    TextInputType keyboardType, {
    bool obscure = false,
    VoidCallback? onSubmit,
    ValueChanged<String>? onChanged,
    int? maxLength,
  }) {
    if (!enabled) return;
    _field = _ActiveField(
        controller, keyboardType, obscure, onSubmit, onChanged, maxLength);
    notifyListeners();
  }

  /// The focused field lost focus, or the keyboard was dismissed.
  void hide() {
    if (_field == null) return;
    _field = null;
    notifyListeners();
  }

  /// The field feeding [controller] lost focus. Hides only when that field
  /// is still the one served: focus moving between fields attaches the new
  /// one before the old one reports the loss (H23).
  void hideIf(TextEditingController controller) {
    if (_field?.controller != controller) return;
    hide();
  }

  /// A field that is going away. Drops it only if it is the one being fed, and
  /// notifies after the current frame: this runs while the element tree is
  /// being finalized, where a rebuild request is an error.
  void detach(TextEditingController controller) {
    if (_field?.controller != controller) return;
    _field = null;
    scheduleMicrotask(notifyListeners);
  }

  void _replace(String text, TextSelection selection) {
    final field = _field;
    if (field == null) return;
    // The same rules a typed key meets: the field's length limit holds, and
    // the field hears about the edit (H23).
    final limit = field.maxLength;
    if (limit != null &&
        limit > 0 &&
        text.characters.length > limit &&
        text.length > field.controller.text.length) {
      return;
    }
    if (text == field.controller.text) {
      field.controller.selection = selection;
      return;
    }
    field.controller.value = TextEditingValue(
      text: text,
      selection: selection,
      composing: TextRange.empty,
    );
    field.onChanged?.call(text);
  }

  /// Puts a leading minus sign on the value, or takes it off.
  void toggleSign() {
    final field = _field;
    if (field == null) return;
    final text = field.controller.text;
    final out = text.startsWith('-') ? text.substring(1) : '-$text';
    _replace(out, TextSelection.collapsed(offset: out.length));
  }

  /// Insert [text] at the cursor, replacing any selection.
  void insert(String text) {
    final field = _field;
    if (field == null) return;
    final c = field.controller;
    final sel = c.selection.isValid
        ? c.selection
        : TextSelection.collapsed(offset: c.text.length);
    final start = sel.start.clamp(0, c.text.length);
    final end = sel.end.clamp(0, c.text.length);
    final out = c.text.replaceRange(start, end, text);
    _replace(out, TextSelection.collapsed(offset: start + text.length));
  }

  /// Delete the selection or the character before the cursor.
  void backspace() {
    final field = _field;
    if (field == null) return;
    final c = field.controller;
    final sel = c.selection.isValid
        ? c.selection
        : TextSelection.collapsed(offset: c.text.length);
    if (sel.isCollapsed) {
      final pos = sel.baseOffset.clamp(0, c.text.length);
      if (pos == 0) return;
      _replace(
        c.text.substring(0, pos - 1) + c.text.substring(pos),
        TextSelection.collapsed(offset: pos - 1),
      );
    } else {
      // A selection can outlive a shorter text (L6).
      final start = sel.start.clamp(0, c.text.length);
      final end = sel.end.clamp(start, c.text.length);
      _replace(
        c.text.substring(0, start) + c.text.substring(end),
        TextSelection.collapsed(offset: start),
      );
    }
  }

  void submit() => _field?.onSubmit?.call();
}

/// [InheritedWidget] exposing the controller. Provided near the app root.
class KeyboardScope extends InheritedWidget {
  final OnScreenKeyboardController controller;
  const KeyboardScope({
    super.key,
    required this.controller,
    required super.child,
  });

  static OnScreenKeyboardController of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<KeyboardScope>()!.controller;

  @override
  bool updateShouldNotify(KeyboardScope oldWidget) =>
      controller != oldWidget.controller;
}

/// Whether a [TextInputType] asks for numeric entry (drives the pad layout).
bool keyboardTypeIsNumeric(TextInputType? t) {
  if (t == null) return false;
  // Compare to the named numeric instances — `number` is a static const here,
  // not an instance getter, so we test equality rather than a boolean flag.
  // Every numberWithOptions variant (signed, decimal or both) is numeric;
  // comparing whole values missed the signed ones (H23).
  return t.index == TextInputType.number.index ||
      t.index == TextInputType.phone.index;
}
