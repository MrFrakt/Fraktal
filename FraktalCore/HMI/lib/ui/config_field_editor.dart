import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../content/module_layout.dart';
import '../data/plc_repository.dart';
import '../domain/module_node.dart';
import '../domain/types.dart';
import '../localization/localized_text.dart';
import '../state/app_state.dart';
import 'app_theme.dart';
import 'control_inspection.dart';
import 'control_readout.dart';
import 'touch_text_field.dart';
import 'weekday_selector.dart';
import 'theme_surfaces.dart' show kInlineItemGap;

enum _WriteResult { idle, pending, accepted, rejected, unknown }

/// Shared candidate editor for a manifest Item, owned by the current module.
class ConfigFieldEditor extends StatefulWidget {
  final AppState app;
  final String nodePath;
  final String item;
  final String label;
  final ModuleControlSettings settings;
  final bool authored;
  final ModuleCondition? enabledWhen;
  final int modelIndex;
  final CfgField? modelField;
  final VoidCallback? onWritten;
  final AccessSession? previewSession;
  final bool badQuality;

  const ConfigFieldEditor({
    super.key,
    required this.app,
    required this.nodePath,
    required this.item,
    this.label = '',
    this.settings = const ModuleControlSettings(),
    this.authored = false,
    this.enabledWhen,
    this.modelIndex = 0,
    this.modelField,
    this.onWritten,
    this.previewSession,
    this.badQuality = false,
  });

  @override
  State<ConfigFieldEditor> createState() => _ConfigFieldEditorState();
}

typedef _FieldSnapshot = ({
  ModuleNode? root,
  ModuleNode? node,
  CfgField? field,
  PublishedTagValue? tag,
  bool readable,
  bool authorized,
  String? reason,
});

class _ConfigFieldEditorState extends State<ConfigFieldEditor> {
  final _text = TextEditingController();
  final _applyFocus = FocusNode();
  late _FieldSnapshot _view;
  Object? _identity;
  String? _candidate;
  String? _editBase;
  String? _submitted;
  int _writeEpoch = 0;
  _WriteResult _result = _WriteResult.idle;
  Timer? _acceptedTimer;
  bool _readbackDiffers = false;
  bool _syncingText = false;

  @override
  void initState() {
    super.initState();
    _synchronize();
    _text.addListener(_textChanged);
    widget.app.addListener(_appChanged);
  }

  @override
  void didUpdateWidget(covariant ConfigFieldEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.app, widget.app)) {
      oldWidget.app.removeListener(_appChanged);
      widget.app.addListener(_appChanged);
      _identity = null;
    }
    _synchronize();
  }

  @override
  void dispose() {
    widget.app.removeListener(_appChanged);
    _acceptedTimer?.cancel();
    _applyFocus.dispose();
    _text.removeListener(_textChanged);
    _text.dispose();
    super.dispose();
  }

  void _appChanged() => setState(_synchronize);

  _FieldSnapshot _resolve() {
    final app = widget.app;
    final root = app.visibleRoots
        .where((item) => item.find(widget.nodePath) != null)
        .firstOrNull;
    final node = root?.find(widget.nodePath);
    final liveField = node?.configAt(widget.item);
    final selectedModelCode = _modelCode(root);
    final otherModel = widget.modelIndex != 0;
    final retrieved = widget.modelField;
    final field = otherModel
        ? (selectedModelCode.isNotEmpty &&
                retrieved?.name == liveField?.name &&
                retrieved?.writeKey == liveField?.writeKey &&
                retrieved?.writeRevision == liveField?.writeRevision
            ? retrieved
            : null)
        : liveField;
    final session = widget.previewSession ?? root?.access ?? const AccessSession();
    final liveTag = otherModel ? null : node?.tagAt(widget.item);
    final tag = widget.previewSession == null
        ? liveTag : liveTag?.forPreview(badQuality: widget.badQuality);
    final usableLink = node != null && app.link == LinkState.live;
    final readable = usableLink &&
        (field?.canReadIn(session) ??
            (!node.config.any((field) => field.name == widget.item) &&
                session.permits(GatedAction.dataRead)));
    final floor = app.config.localFloor(GatedAction.dataWrite);
    final authorized = field?.canWriteIn(session) == true &&
        (floor == null || session.level.index >= floor.index);
    final condition = widget.enabledWhen;
    final enableTag = condition == null ? null : node?.tagAt(condition.binding);
    final uniqueKey = field != null &&
        node != null &&
        node.config.where((f) => f.writeKey == field.writeKey).length == 1;
    final reason = switch (field) {
      _ when !usableLink => 'std.release.transportUnavailable',
      _ when !readable => 'std.module.custom.configReadBlocked',
      _ when widget.badQuality || tag?.usable == false ||
          (widget.authored && tag?.usable != true) =>
        'std.module.custom.unavailable',
      _ when app.repo.readOnly => 'std.module.custom.readOnly',
      null => 'std.module.custom.configNoCapability',
      _ when !field.hasWriteCapability || !uniqueKey =>
        'std.module.custom.configNoCapability',
      _ when !authorized => 'std.module.custom.configWriteBlocked',
      _
          when field.requiresReady &&
              !otherModel &&
              root?.state != ExecState.ready =>
        'std.module.custom.configReady',
      _
          when condition != null &&
              (enableTag?.usable != true ||
                  !condition.matches(enableTag!.value)) =>
        'std.module.custom.conditionBlocked',
      _ => null,
    };
    return (
      root: root,
      node: node,
      field: field,
      tag: tag,
      readable: readable,
      authorized: authorized,
      reason: reason,
    );
  }

  String _modelCode(ModuleNode? root) {
    if (root == null) return '';
    final index = widget.modelIndex;
    if (index == 0) return root.modelCode;
    return index > 0 && index <= root.availableModels.length
        ? root.availableModels[index - 1]
        : '';
  }

  void _synchronize() {
    final next = _resolve();
    final field = next.field;
    final identity = (
      next.root?.path,
      widget.nodePath,
      widget.item,
      field?.writeKey,
      field?.writeRevision,
      widget.modelIndex,
      field?.modelScoped == true ? _modelCode(next.root) : '',
    );
    if (widget.app.link != LinkState.live && _result == _WriteResult.pending) {
      _reset(_WriteResult.unknown);
    } else if (_identity != identity ||
        !next.readable ||
        !next.authorized ||
        widget.app.repo.readOnly) {
      _reset(_result == _WriteResult.unknown ? _result : _WriteResult.idle);
    }
    _identity = identity;
    _view = next;
    if (_result == _WriteResult.accepted &&
        _submitted != null &&
        field?.value != _editBase) {
      _readbackDiffers = field?.value != _submitted;
    }
    final visibleValue = next.readable && next.tag?.usable != false
        ? _candidate ?? field?.value ?? ''
        : '';
    _setText(visibleValue);
  }

  void _setText(String value) {
    if (_text.text == value) return;
    _syncingText = true;
    _text.text = value;
    _syncingText = false;
  }

  void _textChanged() {
    if (!_syncingText &&
        _view.reason == null &&
        _result != _WriteResult.pending &&
        _text.text != (_candidate ?? _view.field?.value)) {
      _change(_text.text);
    }
  }

  void _reset(_WriteResult result) {
    _writeEpoch++;
    _acceptedTimer?.cancel();
    _candidate = null;
    _editBase = null;
    _submitted = null;
    _readbackDiffers = false;
    _result = result;
  }

  void _change(String value) => setState(() {
        _acceptedTimer?.cancel();
        _candidate = value;
        _editBase ??= _view.field?.value;
        _result = _WriteResult.idle;
        _readbackDiffers = false;
        _setText(value);
      });

  Future<void> _write() async {
    if (widget.previewSession != null || _result == _WriteResult.pending) return;
    setState(_synchronize);
    final view = _view;
    final field = view.field;
    final candidate = _candidate?.trim();
    if (field == null ||
        view.reason != null ||
        candidate == null ||
        !field.accepts(candidate)) return;

    final epoch = ++_writeEpoch;
    setState(() => _result = _WriteResult.pending);
    var accepted = false;
    try {
      accepted = await widget.app.repo.writeConfig(
          widget.nodePath, field, candidate,
          modelIndex: widget.modelIndex);
    } on Object {
      // The link state distinguishes a refusal from a lost result.
    }
    if (!mounted || epoch != _writeEpoch) return;
    setState(() {
      if (widget.app.link != LinkState.live) {
        _reset(_WriteResult.unknown);
      } else if (accepted) {
        _candidate = null;
        _submitted = candidate;
        _result = _WriteResult.accepted;
        _synchronize();
      } else {
        _result = _WriteResult.rejected;
      }
    });
    if (widget.app.link != LinkState.live) return;
    if (!accepted) {
      await widget.app.showReleaseReportAction(
          view.root!.path, GatedAction.dataWrite, 'std.release.configBlocked');
      return;
    }
    widget.onWritten?.call();
    _acceptedTimer = Timer(const Duration(seconds: 3), () {
      if (!mounted || epoch != _writeEpoch) return;
      setState(() {
        _readbackDiffers = _view.field?.value != _submitted;
        _result = _WriteResult.idle;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final view = _view;
    final field = view.field;
    final pending = _result == _WriteResult.pending;
    final enabled = field != null && view.reason == null && !pending;
    final dirty = _candidate != null && _candidate != field?.value;
    final invalid = dirty && field?.accepts(_candidate!) != true;
    final conflicted = dirty && _editBase != field?.value;
    final label = widget.label.isNotEmpty
        ? widget.label
        : field?.labelKey.isNotEmpty == true
            ? field!.labelKey
            : widget.item;
    final unitKey = field?.unitKey ?? '';
    final unit = unitKey.isEmpty ? '' : context.tr(unitKey);
    final labelWidget = LText(label, overflow: TextOverflow.ellipsis);
    final hidden = widget.badQuality || !view.readable ||
        view.tag?.usable == false ||
        (widget.authored && !controlValueUsable(view.tag));
    final editor = field == null || hidden
        ? Text(hidden ? '—' : '${view.tag?.value ?? '—'}')
        : _input(field, enabled);
    final status = switch (_result) {
      _WriteResult.pending => 'std.module.custom.configPending',
      _WriteResult.accepted => 'std.module.custom.writeAccepted',
      _WriteResult.rejected => 'std.module.custom.writeRejected',
      _WriteResult.unknown => 'std.module.custom.configUnknown',
      _ => null,
    };
    final readback = !_readbackDiffers || !view.readable ? null : field?.value;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: LayoutBuilder(builder: (context, bounds) {
        final wide = bounds.maxWidth >= 520;
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (!wide) labelWidget,
          Row(children: [
            if (wide) SizedBox(width: 160, child: labelWidget),
            Expanded(child: editor),
            SizedBox(
              width: unit.isEmpty && !wide ? 0 : 64,
              child: Padding(
                padding: const EdgeInsetsDirectional.only(start: 8),
                child: Text(unit,
                    key: ValueKey('cfg-unit-${field?.name ?? widget.item}')),
              ),
            ),
            if (view.reason == null || pending)
              IconButton(
                key: ValueKey('cfg-apply-${widget.item}'),
                focusNode: _applyFocus,
                tooltip: context.tr('std.common.apply'),
                icon: pending
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : Icon(_result == _WriteResult.accepted
                        ? Icons.check
                        : Icons.save_outlined),
                onPressed: enabled && dirty && !invalid ? _write : null,
              ),
            if (widget.authored || view.reason != null)
              IconButton(
                tooltip: context.tr('std.module.custom.inspect'),
                onPressed: () => showControlInspection(context,
                    path: '${widget.nodePath}/${widget.item}',
                    tag: hidden ? null : view.tag,
                    field: hidden ? null : field,
                    reason: view.reason ??
                        (_result == _WriteResult.rejected
                            ? 'std.module.custom.writeRejected'
                            : null),
                    synchronized: view.root?.systemHealth?.time.synchronized),
                icon: const Icon(Icons.info_outline),
              ),
          ]),
          if (widget.authored &&
              field?.modelScoped == true &&
              _modelCode(view.root).isNotEmpty)
            PresetChip(child: Chip(label: Text(_modelCode(view.root)))),
          if (view.reason != null) LText(view.reason!),
          if (dirty && !pending)
            Wrap(
              spacing: kInlineItemGap,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (conflicted)
                  LText('std.module.custom.configConflict',
                      args: {'value': field?.value ?? '—'})
                else
                  const LText('std.module.custom.configDraft'),
                TextButton(
                  onPressed: () => setState(() {
                    _reset(_WriteResult.idle);
                    _synchronize();
                  }),
                  child: const LText('std.module.custom.configDiscard'),
                ),
              ],
            ),
          if (invalid && field != null)
            LText('std.module.custom.configInvalid', args: {
              'min': field.minimum ?? '—',
              'max': field.maximum ?? '—',
              'unit': unit
            }),
          if (status != null) Semantics(liveRegion: true, child: LText(status)),
          if (readback != null)
            LText('std.module.custom.configReadback',
                args: {'value': readback}),
        ]);
      }),
    );
  }

  Widget _input(CfgField field, bool enabled) {
    final value = _candidate ?? field.value;
    if (field.isWeekdayMask) {
      return WeekdaySelector(
        mask: int.tryParse(value) ?? 0,
        enabled: enabled,
        keyPrefix: 'cfg-weekday-${field.writeKey}',
        onChanged: (mask) => _change('$mask'),
      );
    }

    final settings = widget.settings;
    final variant = inputVariantFor(field, settings.variant);
    final change = enabled ? _change : null;
    switch (variant) {
      case ModuleInputVariant.checkbox:
      case ModuleInputVariant.toggle:
        final on = value.trim().toLowerCase() == 'true';
        void Function(bool?)? toggle =
            enabled ? (on) => _change(on == true ? 'TRUE' : 'FALSE') : null;
        return Align(
          alignment: AlignmentDirectional.centerStart,
          child: PresetToggle(
            child: variant == ModuleInputVariant.toggle
                ? Switch(value: on, onChanged: toggle)
                : Checkbox(
                    key: ValueKey('cfg-flag-${field.name}'),
                    value: on,
                    onChanged: toggle),
          ),
        );
      case ModuleInputVariant.radio:
        return RadioGroup<String>(
          groupValue: value,
          onChanged: (next) {
            if (enabled && next != null) _change(next);
          },
          child: Wrap(spacing: kInlineItemGap, children: [
            for (final choice in field.enumDomain)
              PresetToggle(
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                Radio<String>(
                    key: ValueKey('cfg-radio-${field.name}:$choice'),
                    value: choice,
                    enabled: enabled),
                Text(enumControlLabel(context, field.enumLabelKey, choice)),
              ])),
          ]),
        );
      case ModuleInputVariant.dropdown:
        return DropdownButtonFormField<String>(
          key: ValueKey('cfg-choice-${field.name}:$value'),
          initialValue: field.enumDomain.contains(value) ? value : null,
          isExpanded: true,
          decoration: const InputDecoration(isDense: true),
          items: [
            for (final choice in field.enumDomain)
              DropdownMenuItem(
                value: choice,
                child: Text(
                    enumControlLabel(context, field.enumLabelKey, choice),
                    overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: enabled
              ? (next) {
                  if (next != null) _change(next);
                }
              : null,
        );
      case ModuleInputVariant.slider:
        return _slider(field, value, change);
      case ModuleInputVariant.stepper:
        return Row(children: [
          Expanded(child: _textInput(field, enabled)),
          for (final direction in [-1, 1])
            IconButton(
              tooltip: context.tr(direction < 0
                  ? 'std.module.custom.configDecrease'
                  : 'std.module.custom.configIncrease'),
              onPressed: enabled && double.tryParse(value)?.isFinite == true
                  ? () => _step(field, value, direction)
                  : null,
              icon: Icon(direction < 0 ? Icons.remove : Icons.add),
            ),
        ]);
      case ModuleInputVariant.field:
      case ModuleInputVariant.auto:
        return _textInput(field, enabled);
    }
  }

  Widget _textInput(CfgField field, bool enabled) => TouchTextFormField(
        controller: _text,
        enabled: enabled,
        decoration: const InputDecoration(isDense: true),
        keyboardType: field.type == CfgType.text
            ? TextInputType.text
            : const TextInputType.numberWithOptions(
                decimal: true, signed: true),
        textInputAction: TextInputAction.next,
        onFieldSubmitted: (_) => _applyFocus.requestFocus(),
      );

  double get _stepSize =>
      widget.settings.step ??
      math.pow(10, -(widget.settings.format.decimals ?? 0)).toDouble();

  void _step(CfgField field, String value, int direction) {
    final next = double.parse(value) + direction * _stepSize;
    final minimum = field.minimum ?? -double.maxFinite;
    final maximum = field.maximum ?? double.maxFinite;
    final clamped = next.clamp(minimum, maximum).toDouble();
    final result = _candidateNumber(clamped, minimum, maximum);
    if (field.accepts(result)) _change(result);
  }

  Widget _slider(CfgField field, String value, ValueChanged<String>? change) {
    final minimum = field.minimum!;
    final maximum = field.maximum!;
    final parsed = double.tryParse(value);
    final position = parsed == null || !parsed.isFinite
        ? minimum
        : parsed.clamp(minimum, maximum).toDouble();
    final span = maximum - minimum;
    final step = _stepSize <= span ? _stepSize : span;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Slider(
        min: minimum,
        max: maximum,
        value: position,
        label: value,
        onChanged: change == null
            ? null
            : (fraction) {
                final count = (fraction - minimum) / step;
                final quantized = count.isFinite
                    ? minimum + count.roundToDouble() * step
                    : fraction;
                change(_candidateNumber(
                    (fraction == maximum ? maximum : quantized)
                        .clamp(minimum, maximum)
                        .toDouble(),
                    minimum,
                    maximum));
              },
      ),
      if (widget.settings.ticks >= 2)
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          for (var i = 0; i < widget.settings.ticks; i++)
            Flexible(
                child: Text(
                    _numberText(
                        minimum + span * i / (widget.settings.ticks - 1)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis)),
        ]),
      Text(value),
    ]);
  }

  String _candidateNumber(double value, double minimum, double maximum) {
    if (value == minimum || value == maximum) return value.toString();
    final normalized = double.parse(value.toStringAsPrecision(15));
    return normalized.clamp(minimum, maximum).toString();
  }

  String _numberText(double value) {
    final decimals = widget.settings.format.decimals;
    if (decimals != null) return value.toStringAsFixed(decimals);
    return double.parse(value.toStringAsPrecision(15)).toString();
  }
}

/// Resolve optional author preferences against the published field shape.
ModuleInputVariant inputVariantFor(
    CfgField field, ModuleInputVariant requested) {
  final numeric = field.type == CfgType.number || field.type == CfgType.time;
  final minimum = field.minimum;
  final maximum = field.maximum;
  final finiteRange = minimum != null &&
      maximum != null &&
      (maximum - minimum).isFinite &&
      maximum > minimum;
  final matches = switch (requested) {
    ModuleInputVariant.checkbox || ModuleInputVariant.toggle => field.isFlag,
    ModuleInputVariant.dropdown => field.isChoice,
    ModuleInputVariant.radio => field.isChoice && field.enumDomain.length <= 8,
    ModuleInputVariant.slider => numeric && !field.isChoice && finiteRange,
    ModuleInputVariant.stepper => numeric && !field.isChoice,
    ModuleInputVariant.field =>
      !field.isFlag && !field.isChoice && !field.isWeekdayMask,
    ModuleInputVariant.auto => false,
  };
  if (matches) return requested;
  if (field.isFlag) return ModuleInputVariant.checkbox;
  if (field.isChoice) return ModuleInputVariant.dropdown;
  return ModuleInputVariant.field;
}
