library;

import 'embedded_image.dart';
import 'dart:async';
import 'dart:math' as math;

import 'background_canvas.dart';
import 'image_overlay.dart';

import 'package:flutter/material.dart';
import 'theme_surfaces.dart';

import '../content/module_content_controller.dart';
import '../data/plc_repository.dart';
import '../domain/module_node.dart';
import '../domain/types.dart';
import '../localization/localized_text.dart';
import '../state/app_state.dart';
import '../state/hmi_clock.dart';
import 'authored_trend.dart';
import 'app_theme.dart';
import 'control_palette.dart';
import 'control_graphics.dart';
import 'facet_cards.dart';
import 'held_manual_button.dart';
import 'config_field_editor.dart';
import 'control_inspection.dart';
import 'control_readout.dart';
import 'touch_text_field.dart';

ModuleTabCapabilities moduleTabCapabilities(ModuleNode node) {
  final keys = node.hmiTags.keys.map((key) => key.toLowerCase()).toList();
  final identity = '${node.name} ${node.displayNameKey} ${node.descriptionKey}'
      .toLowerCase();
  bool hasKey(String suffix) => keys.any((key) => key.endsWith(suffix));
  return ModuleTabCapabilities(
    unit: node.isUnit,
    configuration: node.config.isNotEmpty,
    // The PLC owns this one: SequenceViewEnabled is published per module,
    // so a type too simple to draw suppresses its own tab (§3.13).
    // Keyed on the COUNT, not the rows: the rows are an on-demand subtree read
    // only while this tab is open, so requiring them here would mean the tab could
    // never appear to be opened. The count is live at the module root.
    sequence: node.sequenceViewEnabled && node.sequenceStepCount > 0,
    motion: node.motion != null,
    vision: identity.contains('vision') ||
        identity.contains('camera') ||
        hasKey('outcmd/judgeok') ||
        hasKey('outcmd/resultdata'),
    codeReader: identity.contains('codereader') ||
        identity.contains('barcode') ||
        identity.contains('dmc') ||
        hasKey('outcmd/code') ||
        hasKey('parcfg/triggercmd'),
    rfid: identity.contains('rfid') ||
        hasKey('outcmd/uid') ||
        hasKey('outimm/tagpresent') ||
        hasKey('outimm/lastuid'),
    curve: node.curve != null,
  );
}

/// The renderer and detail-demand owner must agree on what can be seen.
bool customControlShown(
  ModuleNode node,
  ModuleTabDefinition tab,
  ModuleControlDefinition control,
  Set<String> hiddenLayers, {
  required bool editing,
  bool badQuality = false,
  bool preview = false,
}) {
  if (editing) return true;

  bool visible(ModuleControlDefinition item) {
    if (hiddenLayers.contains(item.layer)) return false;
    for (final condition in [tab.layerConditions[item.layer], item.visibleWhen]) {
      if (condition == null || badQuality) continue;
      final tag = node.tagAt(condition.binding);
      // Unavailable data never hides an indicator.
      if (tag != null && (preview || tag.usable) && !condition.matches(tag.value)) {
        return false;
      }
    }
    return true;
  }

  final parentId = control.groupId;
  final parent = tab.group(parentId);
  return visible(control) && (parentId == null || (parent != null && visible(parent)));
}

Set<String> hiddenCustomLayers(
  AppState app,
  ModuleNode node,
  ModuleTabDefinition tab,
) => app.moduleView(node.path).hiddenFor<String>('custom-layers:${tab.id}');

class CustomLayerBar extends StatelessWidget {
  final Iterable<String> layers;
  final Set<String> hidden;
  final VoidCallback onChanged;

  const CustomLayerBar({
    super.key, required this.layers, required this.hidden, required this.onChanged,
  });

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: kInlineItemGap,
    runSpacing: kInlineItemGap,
    children: [
      for (final layer in layers)
        PresetChip(child: FilterChip(
          key: ValueKey('layer-$layer'),
          label: LText(layer),
          selected: !hidden.contains(layer),
          onSelected: (show) {
            if (show) {
              hidden.remove(layer);
            } else {
              hidden.add(layer);
            }
            onChanged();
          },
        )),
    ],
  );
}

typedef AuthoredNavigation = String? Function(ModuleNavigateTarget target, {required bool open});

Set<String> hiddenTrendSeries(
  AppState app, ModuleNode node, ModuleTabDefinition tab, ModuleControlDefinition control,
) => app.moduleView(node.path).hiddenFor<String>(('trend', tab.id, control.id));

class CustomModuleTabView extends StatefulWidget {
  final AppState app;
  final ModuleNode node;
  final ModuleTabDefinition tab;
  final bool editing;
  final TabController? tabController;
  final int tabIndex;
  final VoidCallback? onLayerVisibilityChanged;
  final AuthoredNavigation? onNavigate;

  /// When mounted as a card, render just this group without a scroll surface.
  final String? groupId;
  final AccessSession? previewSession;
  final bool badQuality;
  final ValueChanged<ModuleControlDefinition>? onEditControl;
  final ValueChanged<String>? onRemoveControl;
  final ValueChanged<int>? onMoveControlUp;
  final ValueChanged<int>? onMoveControlDown;
  final void Function(int oldIndex, int newIndex)? onReorderControl;

  /// A control moved on the tab's picture, or taken off it (null).
  final void Function(String id, ModulePlacement? placement)? onPlaceControl;

  /// A new control dropped from the palette onto the picture.
  final void Function(ModuleControlKind kind, ModulePlacement placement)?
      onAddControlAt;

  /// The view's grid container changed while editing (a cell, a size, a
  /// variant).
  final ValueChanged<ModuleGrid>? onGridChanged;

  const CustomModuleTabView({
    super.key,
    required this.app,
    required this.node,
    required this.tab,
    this.editing = false,
    this.tabController,
    this.tabIndex = 0,
    this.onLayerVisibilityChanged,
    this.onNavigate,
    this.groupId,
    this.previewSession,
    this.badQuality = false,
    this.onEditControl,
    this.onRemoveControl,
    this.onMoveControlUp,
    this.onMoveControlDown,
    this.onReorderControl,
    this.onPlaceControl,
    this.onAddControlAt,
    this.onGridChanged,
  });

  @override
  State<CustomModuleTabView> createState() => _CustomModuleTabViewState();
}

class _CustomModuleTabViewState extends State<CustomModuleTabView> {
  Set<String> get _hiddenLayers => widget.previewSession == null
      ? hiddenCustomLayers(widget.app, widget.node, widget.tab)
      : const {};

  bool get _active =>
      widget.tabController == null ||
      widget.tabController!.index == widget.tabIndex;

  bool _shown(ModuleControlDefinition control) => customControlShown(
    widget.node,
    widget.tab,
    control,
    _hiddenLayers,
    editing: widget.editing,
    badQuality: widget.badQuality,
    preview: widget.previewSession != null,
  );

  /// Whether [control]'s bound opacity dims it now. Unavailable data never
  /// dims: a faded indicator reads as "not relevant", which unknown is not.
  bool _dimmed(ModuleControlDefinition control) {
    final condition = control.dimmedWhen;
    if (widget.editing || condition == null) return false;
    final tag = _tag(condition.binding);
    return tag?.usable == true && condition.matches(tag!.value);
  }

  Widget _withOpacity(ModuleControlDefinition control, Widget child) =>
      _dimmed(control)
          ? Opacity(
              opacity: ModuleControlDefinition.dimmedOpacity, child: child)
          : child;

  List<ModuleControlDefinition> get _controls => [
        for (final control in widget.tab.controls)
          if (control.groupId == null && _shown(control)) control
      ];

  FraktalControlPalette _palette(BuildContext context) =>
      FraktalControlPalette.of(context, widget.tab.viewClass);

  Widget? _layerBar(BuildContext context) {
    final layers = widget.tab.layers;
    if (widget.editing || layers.isEmpty || widget.previewSession != null) return null;
    return CustomLayerBar(
      layers: layers,
      hidden: _hiddenLayers,
      onChanged: () {
        setState(_sampleCharts);
        widget.onLayerVisibilityChanged?.call();
      },
    );
  }

  @override
  void initState() {
    super.initState();
    widget.tabController?.addListener(_selectionChanged);
    _sampleCharts();
  }

  @override
  void didUpdateWidget(covariant CustomModuleTabView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tabController != widget.tabController) {
      oldWidget.tabController?.removeListener(_selectionChanged);
      widget.tabController?.addListener(_selectionChanged);
    }
    if (oldWidget.node.path != widget.node.path ||
        oldWidget.tab.id != widget.tab.id || oldWidget.groupId != widget.groupId) {
      _pauseCharts(oldWidget);
    }
    _sampleCharts();
  }

  void _selectionChanged() => setState(_sampleCharts);

  @override
  void dispose() {
    widget.tabController?.removeListener(_selectionChanged);
    _pauseCharts(widget);
    super.dispose();
  }

  Iterable<ModuleControlDefinition> _charts(CustomModuleTabView view) =>
      view.tab.controls.where((control) => control.kind == ModuleControlKind.chart &&
          (view.groupId == null || control.groupId == view.groupId));

  void _pauseCharts(CustomModuleTabView view) {
    if (view.previewSession != null) return;
    for (final control in _charts(view)) {
      view.app.trends.peek((view.node.path, view.tab.id, control.id))?.pause();
    }
  }

  bool _readAllowed(String binding) {
    final session = widget.previewSession ??
        widget.app.rootOf(widget.node.path)?.access ?? const AccessSession();
    return widget.node.configAt(binding)?.canReadIn(session) ?? true;
  }

  void _sampleCharts() {
    if (widget.previewSession != null) return;
    final app = widget.app;
    final now = hmiNow();
    for (final control in _charts(widget)) {
      final key = (widget.node.path, widget.tab.id, control.id);
      if (!_active || widget.editing || !_shown(control) ||
          app.selectedPath != widget.node.path || app.showOverview ||
          app.showFieldbus || app.link != LinkState.live) {
        app.trends.peek(key)?.pause();
        continue;
      }
      final hidden = hiddenTrendSeries(app, widget.node, widget.tab, control);
      final denied = control.linkedBindings.where((binding) => !_readAllowed(binding));
      final excluded = {...hidden, ...denied};
      final buffer = app.trends.peek(key);
      for (final binding in denied) {
        buffer?.drop(binding);
      }
      if (control.linkedBindings.every(excluded.contains)) {
        buffer?.pause();
        continue;
      }
      app.trends.use(key, control).sample(now, excluded, _tag);
    }
  }

  /// A custom tab with a picture is a canvas: placed controls sit on the
  /// picture, the rest beside it. Never over it - a card floating over the
  /// machine would hide the very door or sensor it is next to.
  bool get _hasCanvas {
    final background = widget.tab.background;
    return widget.tab.kind.acceptsBackground &&
        background != null &&
        background.imageBase64.isNotEmpty;
  }

  /// While editing a grid: the variant being edited (null = the base).
  String? _gridScale;

  @override
  Widget build(BuildContext context) {
    if (widget.groupId case final id?) {
      final group = widget.tab.group(id);
      return group == null
          ? const SizedBox.shrink()
          : _withOpacity(group, _renderGroup(context, group));
    }
    if (_hasCanvas) return _canvasLayout(context);
    final grid = widget.tab.grid;
    if (grid != null) return _gridLayout(context, grid);
    if (widget.tab.controls.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: LText(widget.editing
              ? 'std.module.editor.emptyTab'
              : 'std.module.custom.empty'),
        ),
      );
    }
    if (widget.editing) {
      return ReorderableListView.builder(
        padding: const EdgeInsets.all(16),
        buildDefaultDragHandles: false,
        itemCount: widget.tab.controls.length,
        onReorderItem: (oldIndex, newIndex) =>
            widget.onReorderControl?.call(oldIndex, newIndex),
        itemBuilder: (context, index) =>
            _editableControl(context, widget.tab.controls[index], index),
      );
    }
    final layerBar = _layerBar(context);
    return LayoutBuilder(builder: (context, constraints) {
      final available = math.max(0.0, constraints.maxWidth - 32);
      return SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            if (layerBar != null) SizedBox(width: available, child: layerBar),
            for (final control in _controls)
              SizedBox(
                width: _responsiveControlWidth(available, control.width),
                child: _withOpacity(control, _renderControl(context, control)),
              ),
          ],
        ),
      );
    });
  }

  /// A grid container (LOCALIZATION §7.2). Every cell is a fraction of the
  /// tab, so a layout without a variant for this panel's control scale is the
  /// base grid scaled, not reflowed. Controls without a cell list beneath it.
  Widget _gridLayout(BuildContext context, ModuleGrid grid) {
    final editing = widget.editing;
    final ModuleGridLayout? layout = editing
        ? (_gridScale == null ? grid.base : grid.variants[_gridScale])
        : grid.layoutFor(widget.app.controlScale.name);
    final shown = editing ? widget.tab.controls : _controls;
    final placed = [
      for (final control in shown)
        if (control.groupId == null && layout?.cells[control.id] != null) control,
    ];
    final unplaced = [
      for (final control in shown)
        if (control.groupId != null || layout?.cells[control.id] == null) control,
    ];
    final layerBar = _layerBar(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (layerBar != null)
        Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0), child: layerBar),
      if (editing) _gridBar(context, grid, layout),
      Expanded(
        child: layout == null
            ? const Center(child: LText('std.module.grid.noVariant'))
            : Padding(
                padding: const EdgeInsets.all(12),
                child: LayoutBuilder(builder: (context, box) {
                  final w = box.maxWidth, h = box.maxHeight;
                  return Stack(children: [
                    if (editing) _gridLines(context, layout, w, h),
                    for (final control in placed)
                      Builder(builder: (context) {
                        final f = layout.cells[control.id]!
                            .fractionIn(layout.columns, layout.rows);
                        return Positioned(
                          key: ValueKey('grid-cell-${control.id}'),
                          left: f.x * w,
                          top: f.y * h,
                          width: f.width * w,
                          height: f.height * h,
                          child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: editing
                                ? _gridEditTile(context, grid, layout, control)
                                : _gridControl(
                                    context, control, f.width * w - 8),
                          ),
                        );
                      }),
                  ]);
                }),
              ),
      ),
      if (unplaced.isNotEmpty && layout != null)
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 220),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            children: [
              if (editing)
                LText('std.module.grid.unplaced',
                    style: Theme.of(context).textTheme.titleSmall),
              for (final control in unplaced)
                editing
                    ? ListTile(
                        key: ValueKey('grid-unplaced-${control.id}'),
                        dense: true,
                        leading: Icon(_controlIcon(control.kind)),
                        title: LText(control.label.isEmpty
                            ? control.kind.name
                            : control.label),
                        trailing: control.groupId == null
                            ? TextButton.icon(
                                onPressed: () =>
                                    _editCell(context, grid, layout, control),
                                icon: const Icon(Icons.grid_on),
                                label: const LText('std.module.grid.place'),
                              )
                            : IconButton(
                                tooltip: context.tr('std.common.edit'),
                                onPressed: () => widget.onEditControl?.call(control),
                                icon: const Icon(Icons.edit_outlined),
                              ),
                      )
                    : Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _withOpacity(
                            control, _renderControl(context, control)),
                      ),
            ],
          ),
        ),
    ]);
  }

  /// A placed control, drawn at its cell's width and scaled down - never
  /// reflowed - when the cell is shorter than the control.
  Widget _gridControl(BuildContext context, ModuleControlDefinition control,
          double width) =>
      ClipRect(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: math.max(1.0, width),
            child: _withOpacity(control, _renderControl(context, control)),
          ),
        ),
      );

  Widget _gridLines(
      BuildContext context, ModuleGridLayout layout, double w, double h) {
    final line = Theme.of(context).colorScheme.outlineVariant;
    return Positioned.fill(
      child: IgnorePointer(
        child: CustomPaint(
          painter: _GridPainter(layout.columns, layout.rows, line),
        ),
      ),
    );
  }

  Widget _gridEditTile(BuildContext context, ModuleGrid grid,
      ModuleGridLayout layout, ModuleControlDefinition control) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.primaryContainer.withValues(alpha: 0.6),
      shape: RoundedRectangleBorder(
        side: BorderSide(color: colors.primary),
        borderRadius: BorderRadius.circular(8),
      ),
      child: InkWell(
        onTap: () => _editCell(context, grid, layout, control),
        // A dense grid has short cells: the tile shrinks, it never overflows.
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.topLeft,
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(_controlIcon(control.kind),
                      size: 18, color: colors.onPrimaryContainer),
                  const SizedBox(width: 6),
                  LText(
                    control.label.isEmpty ? control.kind.name : control.label,
                    style: TextStyle(color: colors.onPrimaryContainer),
                  ),
                ]),
                Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(
                    tooltip: context.tr('std.common.edit'),
                    onPressed: () => widget.onEditControl?.call(control),
                    icon: const Icon(Icons.edit_outlined),
                  ),
                  IconButton(
                    key: ValueKey('grid-remove-${control.id}'),
                    tooltip: context.tr('std.module.grid.takeOff'),
                    onPressed: () => widget.onGridChanged?.call(grid.withLayout(
                        _gridScale, layout.place(control.id, null))),
                    icon: const Icon(Icons.grid_off),
                  ),
                ]),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The variant being edited, its size, and creating or removing it.
  Widget _gridBar(
      BuildContext context, ModuleGrid grid, ModuleGridLayout? layout) {
    void change(ModuleGridLayout next) =>
        widget.onGridChanged?.call(grid.withLayout(_gridScale, next));
    Widget stepper(String label, int value, int max, ValueChanged<int> set) =>
        Row(mainAxisSize: MainAxisSize.min, children: [
          LText(label),
          IconButton(
            onPressed: value > 1 ? () => set(value - 1) : null,
            icon: const Icon(Icons.remove),
          ),
          Text('$value'),
          IconButton(
            onPressed: value < max ? () => set(value + 1) : null,
            icon: const Icon(Icons.add),
          ),
        ]);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Wrap(
        spacing: kInlineItemGap,
        runSpacing: kInlineItemGap,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SegmentedButton<String>(
            key: const ValueKey('grid-variant'),
            showSelectedIcon: false,
            segments: [
              const ButtonSegment(
                  value: '', label: LText('std.module.grid.base')),
              for (final scale in ModuleGrid.scales)
                ButtonSegment(
                  value: scale,
                  label: LText(
                      'std.settings.size${scale[0].toUpperCase()}${scale.substring(1)}'),
                  icon: grid.variants.containsKey(scale)
                      ? const Icon(Icons.check, size: 16)
                      : null,
                ),
            ],
            selected: {_gridScale ?? ''},
            onSelectionChanged: (value) => setState(
                () => _gridScale = value.first.isEmpty ? null : value.first),
          ),
          if (layout != null) ...[
            stepper(
                'std.module.grid.columns',
                layout.columns,
                ModuleGridLayout.maxColumns,
                (value) => change(layout.copyWith(columns: value))),
            stepper(
                'std.module.grid.rows',
                layout.rows,
                ModuleGridLayout.maxRows,
                (value) => change(layout.copyWith(rows: value))),
          ],
          if (_gridScale != null && layout == null)
            FilledButton.tonalIcon(
              key: const ValueKey('grid-add-variant'),
              onPressed: () => widget.onGridChanged
                  ?.call(grid.withLayout(_gridScale, grid.base)),
              icon: const Icon(Icons.add),
              label: const LText('std.module.grid.addVariant'),
            ),
          if (_gridScale != null && layout != null)
            TextButton.icon(
              onPressed: () =>
                  widget.onGridChanged?.call(grid.withoutVariant(_gridScale!)),
              icon: const Icon(Icons.delete_outline),
              label: const LText('std.module.grid.removeVariant'),
            ),
        ],
      ),
    );
  }

  Future<void> _editCell(BuildContext context, ModuleGrid grid,
      ModuleGridLayout layout, ModuleControlDefinition control) async {
    final cell = await showGridCellEditor(context,
        layout: layout, existing: layout.cells[control.id]);
    if (cell != null && mounted) { // L4
      widget.onGridChanged
          ?.call(grid.withLayout(_gridScale, layout.place(control.id, cell)));
    }
  }

  Widget _canvasLayout(BuildContext context) {
    final placed = [
      for (final control in _controls)
        if (control.placement != null) control,
    ];
    final flow = [
      for (final control in _controls)
        if (control.placement == null) control,
    ];
    final layerBar = _layerBar(context);
    final picture = BackgroundCanvas(
      background: widget.tab.background!,
      overlay: (context, image) => widget.editing
          ? PlacementEditor(
              image: image,
              controls: placed,
              render: (control) => _overlayControl(context, control),
              onPlace: widget.onPlaceControl,
              onAddAt: widget.onAddControlAt,
              onEdit: widget.onEditControl,
              onRemove: widget.onRemoveControl,
              onRestack: (id, front) {
                final all = widget.tab.controls;
                final from = all.indexWhere((control) => control.id == id);
                final to = front ? all.length - 1 : 0;
                if (from >= 0 && from != to) {
                  widget.onReorderControl?.call(from, to);
                }
              },
            )
          : Stack(children: [
              for (final control in placed)
                Positioned.fromRect(
                  rect: placementRect(control.placement!, image),
                  child: _overlayControl(context, control),
                ),
            ]),
    );
    final Widget? side = widget.editing
        ? _canvasEditPanel(context, [
            for (final control in widget.tab.controls)
              if (control.placement == null) control,
          ])
        : flow.isEmpty
            ? null
            : ListView(padding: const EdgeInsets.all(12), children: [
                for (final control in flow)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    // dimmedWhen applies beside the picture too (L1).
                    child: _withOpacity(
                        control, _renderControl(context, control)),
                  ),
              ]);
    final canvas = layerBar == null
        ? picture
        : Stack(fit: StackFit.expand, children: [
            picture,
            Positioned(left: 8, top: 8, right: 8, child: layerBar),
          ]);
    if (side == null) return canvas;
    return LayoutBuilder(builder: (context, constraints) {
      if (constraints.maxWidth >= 900) {
        return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(child: canvas),
          SizedBox(width: 320, child: side),
        ]);
      }
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(child: canvas),
        SizedBox(
          height: math.max(160.0, constraints.maxHeight * 0.38),
          child: side,
        ),
      ]);
    });
  }

  Widget _canvasEditPanel(
      BuildContext context, List<ModuleControlDefinition> flow) {
    final text = Theme.of(context).textTheme;
    return ListView(padding: const EdgeInsets.all(12), children: [
      LText('std.module.editor.paletteTitle', style: text.titleSmall),
      const SizedBox(height: 4),
      LText('std.module.editor.paletteHelp', style: text.bodySmall),
      const SizedBox(height: 10),
      Wrap(spacing: kInlineItemGap, runSpacing: kInlineItemGap, children: [
        for (final kind in kOverlayPaletteKinds)
          OverlayDragSource(
            key: ValueKey('palette-${kind.name}'),
            data: NewControlDrop(kind),
            feedback: _paletteChip(kind),
            child: _paletteChip(kind),
          ),
      ]),
      if (flow.isNotEmpty) ...[
        const SizedBox(height: 18),
        LText('std.module.editor.notOnImage', style: text.titleSmall),
        const SizedBox(height: 8),
        for (final control in flow)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _editableControl(
              context,
              control,
              widget.tab.controls.indexOf(control),
              reorderable: false,
            ),
          ),
      ],
    ]);
  }

  Widget _paletteChip(ModuleControlKind kind) => Chip(
        avatar: Icon(_controlIcon(kind), size: 18),
        label: LText(_controlKindKey(kind)),
      );

  /// A control drawn on the picture, filling its placed box.
  Widget _overlayControl(
      BuildContext context, ModuleControlDefinition control) {
    final tags = [
      for (final binding in control.linkedBindings) _tag(binding)
    ];
    // Bad/Uncertain data renders unavailable, never as a state: a door drawn
    // green from a stale value is worse than a door drawn "unknown".
    final usable =
        (control.kind == ModuleControlKind.shape &&
            control.action == ModuleActionKind.navigate && tags.isEmpty) ||
        (tags.isNotEmpty && tags.every(controlValueUsable));
    final values = [for (final tag in tags) tag?.value];
    final token = usable ? control.resolveState(values) : null;
    final palette = _palette(context);
    final color = token == null
        ? null
        : palette.tokenStroke(token, palette.surface);
    final label = control.label.isEmpty
        ? control.primaryBinding
        : control.label;
    final field = widget.node.configAt(control.primaryBinding);
    final primaryTag = tags.firstOrNull;
    final unitText = controlUnit(context, control, field, primaryTag);
    final unit = unitText.isEmpty ? '' : ' $unitText';
    final Widget body = switch (control.kind) {
      ModuleControlKind.shape => _OverlayShape(
        shape: control.shape,
        settings: control.settings,
        palette: palette,
        color: color,
        glyph: usable ? control.glyphFor(values) : ModuleGlyph.none,
      ),
      ModuleControlKind.level => ModuleLevelGraphic(
        control: control, tag: primaryTag, field: field, palette: palette,
        overlay: true,
      ),
      ModuleControlKind.image => _ImageControl(
        control: control, tag: primaryTag, overlay: true,
      ),
      ModuleControlKind.indicator => _OverlayLed(
        on: usable ? _asBool(values.first) != control.settings.invert : null,
        palette: palette,
        onToken: control.settings.onToken,
      ),
      ModuleControlKind.value => _OverlayChip(
        text: usable
            ? '${formatBoundControlValue(context, control, primaryTag, field)}$unit'
            : '?',
        unavailable: !usable,
      ),
      ModuleControlKind.text => _OverlayChip(
          text: context.tr(control.text.isEmpty ? label : control.text),
          unavailable: false,
        ),
      _ => FittedBox(
          child: SizedBox(width: 280, child: _renderControl(context, control)),
        ),
    };
    final state = switch (control.kind) {
      ModuleControlKind.text => '',
      _ when tags.isEmpty => '',
      _ when !usable => controlQualityText(
        context,
        tags.firstWhere((tag) => tag?.usable != true, orElse: () => null),
      ),
      ModuleControlKind.shape ||
      ModuleControlKind.level => context.tr(_stateTokenKey(token!)),
      ModuleControlKind.indicator => context.tr(
          (_asBool(values.first) != control.settings.invert)
              ? (control.text.isEmpty ? 'std.module.custom.on' : control.text)
              : (control.settings.offText.isEmpty
                  ? 'std.module.custom.off' : control.settings.offText)),
      ModuleControlKind.value =>
        '${formatBoundControlValue(context, control, primaryTag, field)}$unit',
      _ => '${formatControlValue(context, values.first)}$unit',
    };
    final name = context.tr(label);
    final rotation = control.rotation;
    final Widget turned = rotation == null
        ? body
        : Transform.rotate(
            angle: rotation.degreesFor(_usableValue(rotation.binding)) *
                math.pi /
                180,
            child: body,
          );
    final painted = Tooltip(
      message: state.isEmpty ? name : '$name: $state',
      child: _withOpacity(
        control,
        usable && control.ruleFor(values)?.blink == true
            ? _Blink(child: turned)
            : turned,
      ),
    );
    if (control.kind != ModuleControlKind.shape || widget.editing) return painted;
    if (control.action == ModuleActionKind.navigate) {
      return _withShapeNavigation(context, control, painted);
    }
    return IgnorePointer(child: painted);
  }

  /// [binding]'s value, or null while it is unavailable.
  Object? _usableValue(String binding) {
    final tag = widget.node.tagAt(binding);
    return tag?.usable == true ? tag!.value : null;
  }

  Widget _editableControl(
      BuildContext context, ModuleControlDefinition control, int index,
      {bool reorderable = true}) {
    final rendered = _renderControl(context, control);
    if (!widget.editing) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: _withOpacity(control, rendered),
      );
    }
    return FraktalCard(
      key: ValueKey('edit-control-${control.id}'),
      shape: RoundedRectangleBorder(
        side: BorderSide(color: Theme.of(context).colorScheme.primary),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(children: [
        Row(children: [
          const SizedBox(width: 8),
          if (reorderable)
            ReorderableDragStartListener(
              index: index,
              child: const Padding(
                padding: EdgeInsets.all(8),
                child: Icon(Icons.drag_indicator),
              ),
            )
          else if (control.groupId == null &&
              kOverlayPaletteKinds.contains(control.kind))
            // Beside a picture the handle places the control ON the picture.
            OverlayDragSource(
              data: ExistingControlDrop(control),
              feedback: _paletteChip(control.kind),
              child: Tooltip(
                message: context.tr('std.module.editor.dragOntoImage'),
                child: const Padding(
                  padding: EdgeInsets.all(8),
                  child: Icon(Icons.open_with),
                ),
              ),
            ),
          Icon(_controlIcon(control.kind), size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: LText(
                control.label.isEmpty ? control.kind.name : control.label),
          ),
          if (reorderable) ...[
            IconButton(
              tooltip: context.tr('std.common.moveUp'),
              onPressed:
                  index == 0 ? null : () => widget.onMoveControlUp?.call(index),
              icon: const Icon(Icons.arrow_upward),
            ),
            IconButton(
              tooltip: context.tr('std.common.moveDown'),
              onPressed: index == widget.tab.controls.length - 1
                  ? null
                  : () => widget.onMoveControlDown?.call(index),
              icon: const Icon(Icons.arrow_downward),
            ),
          ],
          IconButton(
            tooltip: context.tr('std.common.edit'),
            onPressed: () => widget.onEditControl?.call(control),
            icon: const Icon(Icons.edit_outlined),
          ),
          IconButton(
            tooltip: context.tr('std.common.delete'),
            onPressed: () => widget.onRemoveControl?.call(control.id),
            icon: const Icon(Icons.delete_outline),
          ),
        ]),
        IgnorePointer(child: rendered),
      ]),
    );
  }

  PublishedTagValue? _tag(String binding) {
    final node = widget.node;
    final session = widget.previewSession ??
        widget.app.rootOf(node.path)?.access ?? const AccessSession();
    if (node.config.where((field) => field.name == binding)
        .any((field) => !field.canReadIn(session))) return null;
    final tag = node.tagAt(binding);
    if (tag != null && widget.previewSession != null) {
      return tag.forPreview(badQuality: widget.badQuality);
    }
    return tag;
  }

  Widget _renderGroup(BuildContext context, ModuleControlDefinition group) {
    return FraktalCard(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: LayoutBuilder(builder: (context, bounds) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (group.label.isNotEmpty)
                LText(group.label, style: Theme.of(context).textTheme.titleMedium),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final child in widget.tab.childrenOf(group.id))
                    if (_shown(child))
                      SizedBox(
                        key: ValueKey(child.id),
                        width: _responsiveControlWidth(bounds.maxWidth, child.width),
                        child: _withOpacity(child, _renderControl(context, child)),
                      ),
                ],
              ),
            ],
          );
        }),
      ),
    );
  }

  Widget _renderControl(BuildContext context, ModuleControlDefinition control) {
    final tag = _tag(control.primaryBinding);
    return switch (control.kind) {
      ModuleControlKind.text => _TextControl(control: control),
      ModuleControlKind.value => _ValueControl(
        control: control, tag: tag,
        path: widget.node.path,
        field: tag == null ? null : widget.node.configAt(control.primaryBinding),
        timeSynchronized: widget.app.rootOf(widget.node.path)?.systemHealth?.time.synchronized,
      ),
      ModuleControlKind.indicator => _IndicatorControl(
        control: control,
        tag: tag,
        palette: _palette(context),
      ),
      ModuleControlKind.chart => AuthoredTrend(
        control: control,
        node: widget.node,
        palette: _palette(context),
        buffer: widget.previewSession == null && !widget.editing
            ? widget.app.trends.peek((widget.node.path, widget.tab.id, control.id))
            : null,
        hidden: widget.previewSession != null || widget.editing ? const {}
            : hiddenTrendSeries(widget.app, widget.node, widget.tab, control),
        interactive: _active && widget.previewSession == null && !widget.editing,
        onToggle: (binding) {
          final hidden = hiddenTrendSeries(widget.app, widget.node, widget.tab, control);
          setState(() {
            if (!hidden.remove(binding)) hidden.add(binding);
            widget.app.trends.peek((widget.node.path, widget.tab.id, control.id))?.hide(binding);
            _sampleCharts();
          });
          widget.onLayerVisibilityChanged?.call();
        },
        current: {
          for (final binding in control.linkedBindings)
            if (_readAllowed(binding)) binding: _tag(binding),
        },
      ),
      ModuleControlKind.button => control.action == ModuleActionKind.navigate
          ? _navigationControl(context, control)
          : _ActionControl(
              app: widget.app,
              node: widget.node,
              control: control,
              active: _active && !widget.editing && widget.previewSession == null,
              palette: _palette(context),
              feedback: tag,
            ),
      ModuleControlKind.textInput => FraktalCard(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: ConfigFieldEditor(
            key: ValueKey(control.id),
            app: widget.app,
            nodePath: widget.node.path,
            item: control.primaryBinding,
            label: control.label,
            settings: control.settings,
            authored: true,
            enabledWhen: control.enabledWhen,
            previewSession: widget.previewSession,
            badQuality: widget.badQuality,
          ),
        ),
      ),
      ModuleControlKind.image => _ImageControl(control: control, tag: tag),
      ModuleControlKind.group => _renderGroup(context, control),
      ModuleControlKind.level => FraktalCard(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            LText(control.label.isEmpty ? control.primaryBinding : control.label,
                style: Theme.of(context).textTheme.titleSmall),
            SizedBox(
              height: control.settings.levelVariant == ModuleLevelVariant.gauge
                  ? 188
                  : control.settings.orientation == ModuleLevelOrientation.vertical ? 148 : 74,
              child: ModuleLevelGraphic(
                control: control, tag: tag, palette: _palette(context),
                field: widget.node.configAt(control.primaryBinding),
              ),
            ),
          ]),
        ),
      ),
      ModuleControlKind.shape => _withShapeNavigation(context, control, _StateCard(
        control: control,
        palette: _palette(context),
        tags: [
          for (final binding in control.linkedBindings)
            _tag(binding),
        ],
      )),
    };
  }

  Widget _withShapeNavigation(BuildContext context,
      ModuleControlDefinition control, Widget painted) =>
      control.action == ModuleActionKind.navigate
          ? _navigationControl(context, control, shape: painted)
          : painted;

  Widget _navigationControl(BuildContext context, ModuleControlDefinition control,
      {Widget? shape}) {
    final target = control.settings.navigateTarget;
    final navigate = widget.onNavigate;
    final canInspect = _active && !widget.editing && widget.previewSession == null;
    final label = control.label.isEmpty ? 'std.module.custom.action.navigate' : control.label;
    String? reason({required bool open}) {
      if (!canInspect || target == null || navigate == null) {
        return 'std.module.custom.navigationUnavailable';
      }
      if (!_enabledByBinding(widget.node, control)) return 'std.module.custom.conditionBlocked';
      return navigate(target, open: open);
    }
    void press() {
      final blocked = reason(open: true);
      if (blocked != null) {
        widget.app.showLocalReleaseReason('std.module.custom.action.navigate', blocked);
      }
    }

    final blocked = reason(open: false);
    if (shape != null) {
      return Semantics(
        label: context.tr(label),
        button: true,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: canInspect ? press : null,
            child: shape,
          ),
        ),
      );
    }
    return FraktalCard(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: OutlinedButton.icon(
          onPressed: canInspect ? press : null,
          icon: Icon(blocked == null ? Icons.open_in_new : Icons.info_outline),
          label: LText(label),
        ),
      ),
    );
  }
}

class MotionModuleTab extends StatelessWidget {
  final ModuleNode node;
  const MotionModuleTab({super.key, required this.node});

  @override
  Widget build(BuildContext context) {
    final motion = node.motion;
    if (motion == null)
      return const Center(child: LText('std.module.motion.notPublished'));
    final error = motion.targetPosition - motion.actualPosition;
    return ListView(padding: const EdgeInsets.all(16), children: [
      Wrap(spacing: 12, runSpacing: 12, children: [
        _MetricCard(
            label: 'std.module.motion.actualPosition',
            value: _formatNumber(motion.actualPosition),
            unit: motion.unit,
            icon: Icons.straighten),
        _MetricCard(
            label: 'std.module.motion.targetPosition',
            value: _formatNumber(motion.targetPosition),
            unit: motion.unit,
            icon: Icons.flag_outlined),
        _MetricCard(
            label: 'std.module.motion.velocity',
            value: _formatNumber(motion.actualVelocity),
            unit: '${motion.unit}/s',
            icon: Icons.speed),
        _MetricCard(
            label: 'std.module.motion.positionError',
            value: _formatNumber(error),
            unit: motion.unit,
            icon: Icons.compare_arrows),
      ]),
      const SizedBox(height: 12),
      FraktalCard(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            LText('std.module.motion.axisState',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            Wrap(
                spacing: kInlineItemGap,
                runSpacing: kInlineItemGap,
                children: [
                  _StateChip(
                      label: 'std.module.motion.homed',
                      active: motion.homed,
                      abnormalWhenFalse: true),
                  _StateChip(
                      label: 'std.module.motion.moving', active: motion.moving),
                  _StateChip(
                      label: 'std.module.motion.fault',
                      active: node.faultActive,
                      abnormalWhenTrue: true),
                ]),
            const SizedBox(height: 12),
            const LText('std.module.motion.nonSafetyNotice'),
          ]),
        ),
      ),
      if (node.motion != null) MotionCard(m: node.motion!),
    ]);
  }
}

class VisionModuleTab extends StatelessWidget {
  final AppState app;
  final ModuleNode node;
  const VisionModuleTab({super.key, required this.app, required this.node});

  @override
  Widget build(BuildContext context) {
    final judged = node.valueAt('OutCmd/JudgeOk') != null;
    final judgeOk = _asBool(node.valueAt('OutCmd/JudgeOk'));
    final result = _firstValue(node, const [
      'OutCmd/ResultData',
      'OutImm/LastResponse',
    ]);
    final trigger = node.commands.where((command) {
      final label = command.label.toLowerCase();
      return label.contains('trigger') ||
          label.contains('inspect') ||
          label.contains('acquire');
    }).firstOrNull;
    final colors = Theme.of(context).colorScheme;
    return ListView(padding: const EdgeInsets.all(16), children: [
      FraktalCard(
        color: !judged
            ? colors.surfaceContainerLow
            : judgeOk
                ? colors.primaryContainer
                : colors.errorContainer,
        // A filled Card does not restyle its content, so pair the foreground
        // explicitly or the text keeps inheriting onSurface (app_theme).
        child: onContainer(
          context,
          !judged
              ? colors.surfaceContainerLow
              : judgeOk
                  ? colors.primaryContainer
                  : colors.errorContainer,
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(children: [
              Row(children: [
                Icon(judgeOk
                    ? Icons.check_circle_outline
                    : Icons.highlight_off_outlined),
                const SizedBox(width: 10),
                Expanded(
                  child: LText(
                    !judged
                        ? 'std.module.vision.noResult'
                        : judgeOk
                            ? 'std.module.vision.ok'
                            : 'std.module.vision.ng',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ),
                if (trigger != null)
                  FilledButton.tonalIcon(
                    onPressed: () =>
                        _manualCommand(context, app, node, trigger),
                    icon: const Icon(Icons.camera_alt_outlined),
                    label: const LText('std.module.vision.trigger'),
                  ),
              ]),
              const SizedBox(height: 16),
              Align(
                alignment: Alignment.centerLeft,
                child: SelectableText(
                  result == null || '$result'.isEmpty ? '—' : '$result',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontFamily: 'monospace',
                      ),
                ),
              ),
            ]),
          ),
        ),
      ),
      const SizedBox(height: 12),
      const FraktalCard(
        child: ListTile(
          leading: Icon(Icons.image_outlined),
          title: LText('std.module.vision.imageUnavailable'),
          subtitle: LText('std.module.vision.imagePublicationHelp'),
        ),
      ),
      if (node.link != null) LinkCard(link: node.link!),
    ]);
  }
}

class CodeReaderModuleTab extends StatelessWidget {
  final AppState app;
  final ModuleNode node;
  const CodeReaderModuleTab({super.key, required this.app, required this.node});

  @override
  Widget build(BuildContext context) {
    final code = _firstValue(node, const [
      'OutCmd/Code',
      'OutImm/LastCode',
      'OutImm/LastResponse',
    ]);
    final noRead = _asBool(_firstValue(node, const ['OutCmd/NoRead']));
    final matchOk = _asBool(_firstValue(node, const ['OutCmd/MatchOk']));
    final triggers = _asInt(_firstValue(node, const [
      'OutImm/TriggerCount',
      'OutImm/Triggers',
    ]));
    final good = _asInt(_firstValue(node, const [
      'OutImm/GoodReads',
      'OutImm/ReadCount',
    ]));
    final failures = _asInt(_firstValue(node, const [
      'OutImm/NoReads',
      'OutImm/NoReadCount',
    ]));
    final trigger = node.commands.where((command) {
      final label = command.label.toLowerCase();
      return label.contains('trigger') || label.contains('read');
    }).firstOrNull;
    return ListView(padding: const EdgeInsets.all(16), children: [
      Wrap(spacing: 12, runSpacing: 12, children: [
        _MetricCard(
            label: 'std.module.reader.triggers',
            value: '$triggers',
            icon: Icons.bolt_outlined),
        _MetricCard(
            label: 'std.module.reader.goodReads',
            value: '$good',
            icon: Icons.check_circle_outline),
        _MetricCard(
            label: 'std.module.reader.noReads',
            value: '$failures',
            icon: Icons.error_outline),
      ]),
      const SizedBox(height: 12),
      FraktalCard(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Icon(Icons.qr_code_scanner),
              const SizedBox(width: 8),
              LText('std.module.reader.lastResult',
                  style: Theme.of(context).textTheme.titleMedium),
              const Spacer(),
              if (trigger != null)
                FilledButton.tonalIcon(
                  onPressed: () => _manualCommand(context, app, node, trigger),
                  icon: const Icon(Icons.play_arrow),
                  label: const LText('std.module.reader.trigger'),
                ),
            ]),
            const SizedBox(height: 14),
            SelectableText(
              code == null || '$code'.isEmpty ? '—' : '$code',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.w600,
                  ),
            ),
            const SizedBox(height: 12),
            Wrap(
                spacing: kInlineItemGap,
                runSpacing: kInlineItemGap,
                children: [
                  _StateChip(
                      label: 'std.module.reader.noRead',
                      active: noRead,
                      abnormalWhenTrue: true),
                  _StateChip(
                      label: 'std.module.reader.matchOk',
                      active: matchOk,
                      abnormalWhenFalse: true),
                  if (node.link != null)
                    _StateChip(
                        label: 'std.module.reader.linked',
                        active: node.link!.linked,
                        abnormalWhenFalse: true),
                ]),
          ]),
        ),
      ),
    ]);
  }
}

class RfidModuleTab extends StatelessWidget {
  final AppState app;
  final ModuleNode node;
  const RfidModuleTab({super.key, required this.app, required this.node});

  @override
  Widget build(BuildContext context) {
    final uid = _firstValue(node, const [
      'OutCmd/Uid',
      'OutImm/LastUid',
      'OutImm/Uid',
      'Part/Uid',
    ]);
    final present = _asBool(_firstValue(node, const [
      'OutImm/TagPresent',
      'Part/Present',
    ]));
    final quality = _firstValue(node, const [
      'OutImm/ReadQuality',
      'OutImm/Quality',
    ]);
    final read = node.commands.where((command) {
      final label = command.label.toLowerCase();
      return label.contains('read') || label.contains('scan');
    }).firstOrNull;
    return ListView(padding: const EdgeInsets.all(16), children: [
      FraktalCard(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Icon(Icons.contactless_outlined),
              const SizedBox(width: 8),
              LText('std.module.rfid.currentTag',
                  style: Theme.of(context).textTheme.titleMedium),
              const Spacer(),
              if (read != null)
                FilledButton.tonalIcon(
                  onPressed: () => _manualCommand(context, app, node, read),
                  icon: const Icon(Icons.rss_feed),
                  label: const LText('std.module.rfid.read'),
                ),
            ]),
            const SizedBox(height: 14),
            SelectableText(
              uid == null || '$uid'.isEmpty ? '—' : '$uid',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.w600,
                  ),
            ),
            const SizedBox(height: 12),
            Wrap(
                spacing: kInlineItemGap,
                runSpacing: kInlineItemGap,
                children: [
                  _StateChip(
                      label: 'std.module.rfid.tagPresent', active: present),
                  if (quality != null)
                    Chip(
                        label: Text(
                            '${context.tr('std.module.rfid.quality')}: $quality')),
                  if (node.link != null)
                    _StateChip(
                        label: 'std.module.reader.linked',
                        active: node.link!.linked,
                        abnormalWhenFalse: true),
                ]),
          ]),
        ),
      ),
    ]);
  }
}

TextAlign _textAlignment(ModuleTextAlignment alignment) => switch (alignment) {
      ModuleTextAlignment.start => TextAlign.start,
      ModuleTextAlignment.center => TextAlign.center,
      ModuleTextAlignment.end => TextAlign.end,
    };

class _TextControl extends StatelessWidget {
  final ModuleControlDefinition control;
  const _TextControl({required this.control});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final body = switch (control.settings.textRole) {
      ModuleTextRole.body => theme.bodyMedium,
      ModuleTextRole.title => theme.titleMedium,
      ModuleTextRole.caption => theme.bodySmall,
    };
    return FraktalCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (control.label.isNotEmpty) ...[
            LText(control.label, style: theme.titleMedium,
                textAlign: _textAlignment(control.settings.alignment)),
            const SizedBox(height: 8),
          ],
          LText(control.text, style: body,
              textAlign: _textAlignment(control.settings.alignment)),
        ]),
      ),
    );
  }
}

class _ValueControl extends StatelessWidget {
  final ModuleControlDefinition control;
  final PublishedTagValue? tag;
  final String path;
  final CfgField? field;
  final bool? timeSynchronized;
  const _ValueControl({required this.control, required this.tag,
    required this.path, this.field, this.timeSynchronized});

  @override
  Widget build(BuildContext context) {
    final usable = controlValueUsable(tag);
    final isInstant = control.settings.format.kind == ModuleValueFormat.instant;
    final unit = controlUnit(context, control, field, tag);
    final value = usable ? formatBoundControlValue(context, control, tag, field)
        : controlQualityText(context, tag);
    final warning = isInstant && timeSynchronized == false;
    void inspect() => showControlInspection(context,
        path: '$path/${control.primaryBinding}', tag: tag,
        field: usable ? field : null,
        synchronized: timeSynchronized);
    return FraktalCard(child: GestureDetector(
      onSecondaryTap: inspect,
      child: ListTile(
        onLongPress: inspect,
        leading: Icon(usable ? Icons.data_object : Icons.warning_amber_rounded),
        title: LText(control.label.isEmpty ? control.primaryBinding : control.label),
        subtitle: Text(unit.isEmpty ? value : '$value $unit',
            textAlign: _textAlignment(control.settings.alignment)),
        trailing: IconButton(
          tooltip: context.tr(warning ? 'std.module.custom.clockUnsynchronized'
              : 'std.module.custom.inspect'),
          icon: Icon(warning ? Icons.schedule_outlined : Icons.info_outline),
          onPressed: inspect,
        ),
      ),
    ));
  }
}

class _IndicatorControl extends StatelessWidget {
  final ModuleControlDefinition control;
  final PublishedTagValue? tag;
  final FraktalControlPalette palette;
  const _IndicatorControl({
    required this.control,
    required this.tag,
    required this.palette,
  });

  @override
  Widget build(BuildContext context) {
    final usable = controlValueUsable(tag);
    final active = usable && (_asBool(tag?.value) != control.settings.invert);
    return FraktalCard(
      child: ListTile(
        leading: SizedBox.square(
          dimension: 18,
          child: _OverlayLed(on: usable ? active : null, palette: palette,
              onToken: control.settings.onToken),
        ),
        title: LText(
          control.label.isEmpty ? control.primaryBinding : control.label,
        ),
        subtitle: Text(
          !usable
              ? controlQualityText(context, tag)
              : active
              ? context.tr(
                  control.text.isEmpty ? 'std.module.custom.on' : control.text,
                )
              : context.tr(control.settings.offText.isEmpty
                  ? 'std.module.custom.off' : control.settings.offText),
        ),
        trailing: usable ? null : const Icon(Icons.warning_amber_rounded),
      ),
    );
  }
}

/// The same semantic shape and glyph used in the canvas, shown in a card.
class _StateCard extends StatelessWidget {
  final ModuleControlDefinition control;
  final List<PublishedTagValue?> tags;
  final FraktalControlPalette palette;

  const _StateCard({
    required this.control, required this.tags, required this.palette,
  });

  @override
  Widget build(BuildContext context) {
    final unusable = tags.where((tag) => !controlValueUsable(tag)).toList();
    if ((tags.isEmpty && control.action != ModuleActionKind.navigate) || unusable.isNotEmpty) {
      return _UnavailableTagCard(control: control, tag: unusable.firstOrNull);
    }
    final values = [for (final tag in tags) tag!.value];
    final token = control.resolveState(values);
    return FraktalCard(
      child: ListTile(
        leading: SizedBox(width: 28, height: 32, child: _OverlayShape(
          shape: control.shape, settings: control.settings,
          color: palette.tokenStroke(token, palette.surface), palette: palette,
          glyph: control.glyphFor(values),
        )),
        title: LText(control.label.isEmpty ? control.primaryBinding : control.label),
        subtitle: LText(_stateTokenKey(token)),
      ),
    );
  }
}

/// Flashes [child] about once a second - for the one state that must catch
/// the eye. Steady when the platform asks for reduced motion.
class _Blink extends StatefulWidget {
  final Widget child;
  const _Blink({required this.child});

  @override
  State<_Blink> createState() => _BlinkState();
}

class _BlinkState extends State<_Blink> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 500),
    lowerBound: 0.25,
  )..repeat(reverse: true);

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MediaQuery.disableAnimationsOf(context)
      ? widget.child
      : FadeTransition(opacity: _pulse, child: widget.child);
}

/// A themed outline over a picture, with a translucent state fill.
class _OverlayShape extends StatelessWidget {
  final ModuleShape shape;
  final ModuleControlSettings settings;
  final FraktalControlPalette palette;

  /// Null = the data is unavailable.
  final Color? color;

  /// The bound icon of the state in force, drawn in the state's colour.
  final ModuleGlyph glyph;
  const _OverlayShape({
    required this.shape,
    required this.settings,
    required this.palette,
    required this.color,
    this.glyph = ModuleGlyph.none,
  });

  @override
  Widget build(BuildContext context) {
    final tint = color;
    final unavailable = palette.unavailableOn(palette.surface);
    final icon = tint == null ? Icons.help_outline : moduleGlyphIcon(glyph);
    final face = icon == null ? null : Center(child: FittedBox(child: Padding(
      padding: const EdgeInsets.all(4),
      child: Icon(icon, key: tint == null ? null : ValueKey('glyph-${glyph.name}'),
          color: tint ?? unavailable),
    )));
    if (shape == ModuleShape.ellipse || shape == ModuleShape.triangle ||
        shape == ModuleShape.line) {
      return CustomPaint(
        painter: ModuleShapePainter(shape: shape, settings: settings,
            stroke: tint ?? unavailable, available: tint != null),
        child: face ?? const SizedBox.expand(),
      );
    }
    final box = DecoratedBox(
      decoration: BoxDecoration(
        color: tint == null
            ? palette.surface.withValues(alpha: 0.35)
            : tint.withValues(alpha: 0.32),
        shape: shape == ModuleShape.circle
            ? BoxShape.circle
            : BoxShape.rectangle,
        borderRadius: shape == ModuleShape.rounded
            ? palette.rounding(12)
            : null,
        border: Border.all(color: tint ?? unavailable, width: 2),
        boxShadow: palette.glow(tint),
      ),
      child: tint == null
          ? FittedBox(
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(Icons.help_outline, color: unavailable),
              ),
            )
          : (moduleGlyphIcon(glyph) == null
              ? const SizedBox.expand()
              : FittedBox(
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(moduleGlyphIcon(glyph),
                        key: ValueKey('glyph-${glyph.name}'), color: tint),
                  ),
                )),
    );
    if (shape != ModuleShape.circle) return box;
    return Center(child: AspectRatio(aspectRatio: 1, child: box));
  }
}

/// The same state lamp appears on the canvas and in the indicator card.
class _OverlayLed extends StatelessWidget {
  final bool? on;
  final FraktalControlPalette palette;
  final ModuleStateToken onToken;
  const _OverlayLed({required this.on, required this.palette,
      this.onToken = ModuleStateToken.ok});

  @override
  Widget build(BuildContext context) {
    final lit = on == true;
    final base = palette.surface;
    final fill = palette.tokenStroke(onToken, base);
    final edge = on == null
        ? palette.unavailableOn(base)
        : lit
        ? fill
        : palette.tokenStroke(ModuleStateToken.off, base);
    return Center(
      child: AspectRatio(
        aspectRatio: 1,
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: lit ? fill : base,
            border: Border.all(color: edge, width: 1.5),
            boxShadow: palette.glow(lit ? fill : null),
          ),
          child: on == null
              ? FittedBox(child: Icon(Icons.help_outline, color: edge))
              : null,
        ),
      ),
    );
  }
}

/// A value or caption over a picture, on a translucent plate that keeps it
/// readable over any image.
class _OverlayChip extends StatelessWidget {
  final String text;
  final bool unavailable;

  const _OverlayChip({
    required this.text,
    required this.unavailable,
  });

  @override
  Widget build(BuildContext context) {
    final palette = FraktalControlPalette.of(
      context,
      ModuleViewClass.operating,
    );
    final fill = palette.surface;
    final chip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: palette.rounding(8),
        border: Border.all(
          color: unavailable
              ? palette.unavailableOn(fill)
              : palette.outlineOn(fill),
        ),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          text,
          maxLines: 1,
          style: palette.numberStyle(fill, unavailable: unavailable),
        ),
      ),
    );
    return SizedBox.expand(child: Center(child: chip));
  }
}

class _UnavailableTagCard extends StatelessWidget {
  final ModuleControlDefinition control;
  final PublishedTagValue? tag;

  const _UnavailableTagCard({required this.control, required this.tag});

  @override
  Widget build(BuildContext context) => FraktalCard(
    child: ListTile(
      leading: Icon(
        Icons.warning_amber_rounded,
        color: Theme.of(context).colorScheme.error,
      ),
      title: LText(
        control.label.isEmpty ? control.primaryBinding : control.label,
      ),
      subtitle: Text(controlQualityText(context, tag)),
      trailing: Text(tag?.typeName ?? '--'),
    ),
  );
}

class _ActionControl extends StatefulWidget {
  final AppState app;
  final ModuleNode node;
  final ModuleControlDefinition control;
  final bool active;
  final FraktalControlPalette palette;
  final PublishedTagValue? feedback;
  const _ActionControl({
    required this.app,
    required this.node,
    required this.control,
    required this.active,
    required this.palette,
    this.feedback,
  });

  @override
  State<_ActionControl> createState() => _ActionControlState();
}

class _ActionControlState extends State<_ActionControl> {
  bool _busy = false;
  bool _dispatching = false;
  String? _result;
  Timer? _resultTimer;

  @override
  void initState() {
    super.initState();
    _app.addListener(_checkPendingLink);
  }

  @override
  void didUpdateWidget(covariant _ActionControl oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.app, widget.app)) {
      oldWidget.app.removeListener(_checkPendingLink);
      _app.addListener(_checkPendingLink);
    }
    if (oldWidget.node.path != _path || !identical(oldWidget.control, _control)) {
      _resultTimer?.cancel();
      _result = null;
      _dispatching = false;
    }
  }

  @override
  void dispose() {
    _app.removeListener(_checkPendingLink);
    _resultTimer?.cancel();
    super.dispose();
  }

  void _checkPendingLink() {
    if (_dispatching && _app.link != LinkState.live && _result == null) {
      setState(() => _result = 'std.module.custom.actionUnknown');
    }
  }

  void _showResult(String key) {
    _resultTimer?.cancel();
    setState(() => _result = key);
    if (key != 'std.module.custom.actionUnknown') {
      _resultTimer = Timer(const Duration(seconds: 3),
          () { if (mounted) setState(() => _result = null); });
    }
  }

  AppState get _app => widget.app;
  ModuleControlDefinition get _control => widget.control;
  String get _path => widget.node.path;
  ModuleNode? get _root =>
      _app.visibleRoots.where((root) => root.find(_path) != null).firstOrNull;
  ModuleNode? get _node => _root?.find(_path);

  CommandInfo? get _command => _node?.commands
      .where((command) => command.value == _control.actionValue)
      .firstOrNull;

  String get _label => _control.label.isEmpty
      ? 'std.module.custom.action.${_control.action.name}'
      : _control.label;

  GatedAction get _gate => switch (_control.action) {
    ModuleActionKind.manualCommand => GatedAction.manual,
    ModuleActionKind.operatorReset => GatedAction.alarmReset,
    _ => GatedAction.startStop,
  };

  String get _reportTitle => switch (_control.action) {
    ModuleActionKind.manualCommand => 'std.release.manualBlocked',
    ModuleActionKind.unitStart => 'std.release.startBlocked',
    ModuleActionKind.unitStop => 'std.release.stopBlocked',
    ModuleActionKind.operatorReset => 'std.release.resetBlocked',
    _ => 'std.module.custom.actionBlocked',
  };

  bool get _catalogAvailable => switch (_control.action) {
    ModuleActionKind.none || ModuleActionKind.writeConfig => false,
    ModuleActionKind.manualCommand => _command != null,
    ModuleActionKind.decisionAnswer => () {
      final decision = _root?.decision;
      return decision?.pending == true &&
          _control.actionValue >= 1 &&
          _control.actionValue <= decision!.options.length;
    }(),
    _ => true,
  };

  String? get _unavailableReason {
    if (_root == null || !widget.active) {
      return 'std.module.custom.targetUnavailable';
    }
    if (_app.link != LinkState.live) return 'std.release.transportUnavailable';
    if (_app.repo.readOnly) return 'std.module.custom.readOnly';
    if (!_catalogAvailable) return 'std.module.custom.catalogUnavailable';
    if (!_enabledByBinding(_node!, _control)) {
      return 'std.module.custom.conditionBlocked';
    }
    final session = _root!.access ?? const AccessSession();
    if (session.permits(_gate) &&
        !_app.permitsLocal(_gate, forSession: session)) {
      return 'std.module.custom.panelAccessBlocked';
    }
    return null;
  }

  bool get _canAct {
    final root = _root;
    return _unavailableReason == null &&
        root != null &&
        _app.permitsLocal(
          _gate,
          forSession: root.access ?? const AccessSession(),
        ) &&
        (_control.action != ModuleActionKind.manualCommand ||
            root.modeActive == UnitMode.manual);
  }

  Future<void> _explain() async {
    final reason = _unavailableReason;
    if (reason != null) {
      _app.showLocalReleaseReason(_reportTitle, reason);
      return;
    }
    final root = _root!;
    switch (_control.action) {
      case ModuleActionKind.manualCommand:
        await _app.showReleaseReportManual(
          root.path,
          _path,
          _control.actionValue,
        );
      case ModuleActionKind.unitStart:
        await _app.showReleaseReportStart(root.path);
      default:
        await _app.showReleaseReportAction(root.path, _gate, _reportTitle);
    }
  }

  @override
  Widget build(BuildContext context) {
    final held =
        _control.action == ModuleActionKind.manualCommand &&
        _command?.style == CommandStyle.held;
    final reason = _unavailableReason;
    final feedback = widget.feedback;
    void inspect() => showControlInspection(context,
        path: _path, command: _command,
        reason: reason ?? _result);
    final Widget action = held
        ? HeldManualButton(
            key: ValueKey((_path, _control.actionValue)),
            app: _app, node: _path, command: _command!,
            label: _label,
            canHold: () => _canAct && _command?.style == CommandStyle.held,
            explain: _explain,
          )
        : FilledButton.tonalIcon(
            onPressed: _busy ? null : _invoke,
            icon: _dispatching
                ? const SizedBox.square(
                    dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : Icon(switch (_result) {
                    'std.module.custom.actionAccepted' => Icons.check,
                    'std.module.custom.actionRejected' => Icons.close,
                    _ => Icons.touch_app_outlined,
                  }),
            label: LText(_label),
          );
    return Align(
      alignment: Alignment.centerLeft,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: kInlineItemGap,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              action,
              if (_control.primaryBinding.isNotEmpty)
                Semantics(
                  label: context.tr('std.module.custom.feedback'),
                  value: feedback?.usable == true && feedback?.value is bool
                      ? formatControlValue(context, feedback!.value)
                      : context.tr('std.module.custom.unavailable'),
                  child: SizedBox.square(
                    dimension: 18,
                    child: _OverlayLed(
                      palette: widget.palette,
                      on: feedback?.usable == true && feedback?.value is bool
                          ? feedback!.value as bool : null,
                    ),
                  ),
                ),
              if (widget.active)
                IconButton(
                  tooltip: context.tr('std.module.custom.inspect'),
                  onPressed: inspect,
                  icon: const Icon(Icons.info_outline),
                ),
            ],
          ),
          if (_result != null)
            Semantics(liveRegion: true, child: LText(_result!)),
          if (reason != null && widget.active)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: LText(reason, style: Theme.of(context).textTheme.bodySmall),
            ),
        ],
      ),
    );
  }

  Future<void> _invoke() async {
    if (_busy) return;
    if (!_canAct) {
      await _explain();
      return;
    }
    final control = _control;
    final path = _path;
    _resultTimer?.cancel();
    setState(() {
      _busy = true;
      _result = null;
    });
    try {
      if (control.confirmation == ModuleActionConfirmation.confirm) {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const LText('std.module.custom.confirmActionTitle'),
            content: LText(
              'std.module.custom.confirmActionBody',
              args: {'action': context.tr(_label)},
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const LText('std.common.cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const LText('std.common.confirm'),
              ),
            ],
          ),
        );
        if (confirmed != true ||
            !mounted ||
            path != _path ||
            !identical(control, _control)) {
          return;
        }
      }
      if (!_canAct ||
          (control.action == ModuleActionKind.manualCommand &&
              _command?.style != CommandStyle.oneShot)) {
        await _explain();
        return;
      }
      final rootPath = _root!.path;
      setState(() => _dispatching = true);
      final accepted = await _dispatch(rootPath);
      if (!mounted || _path != path || !identical(control, _control) ||
          _result == 'std.module.custom.actionUnknown') return;
      if (_app.link != LinkState.live) {
        _showResult('std.module.custom.actionUnknown');
      } else {
        _showResult(accepted ? 'std.module.custom.actionAccepted'
            : 'std.module.custom.actionRejected');
        if (!accepted) await _explain();
      }
    } on Object {
      if (mounted && _path == path && identical(control, _control)) {
        if (_app.link != LinkState.live || _result == 'std.module.custom.actionUnknown') {
          _showResult('std.module.custom.actionUnknown');
        } else {
          _showResult('std.module.custom.actionRejected');
          await _explain();
        }
      }
    } finally {
      if (mounted) setState(() {
        _busy = false;
        _dispatching = false;
      });
    }
  }

  Future<bool> _dispatch(String root) => switch (_control.action) {
    ModuleActionKind.manualCommand => _app.repo.manualCommand(
      root,
      _path,
      _control.actionValue,
    ),
    ModuleActionKind.unitStart => _app.repo.start(root),
    ModuleActionKind.unitStop => _app.repo.stop(root),
    ModuleActionKind.operatorReset => _app.repo.operatorReset(root),
    ModuleActionKind.decisionAnswer => _app.repo.setDecisionAnswer(
      root,
      _control.actionValue,
    ),
    _ => Future.value(false),
  };
}

class _ImageControl extends StatelessWidget {
  final ModuleControlDefinition control;
  final PublishedTagValue? tag;
  final bool overlay;
  const _ImageControl({required this.control, this.tag, this.overlay = false});

  @override
  Widget build(BuildContext context) {
    final settings = control.settings;
    final bound = settings.states.isNotEmpty;
    final state = tag?.usable == true
        ? switch (tag!.value) {
            bool value => value ? 1 : 0,
            int value => value,
            _ => null,
          }
        : null;
    final String selected;
    if (bound && state == null) {
      selected = '';
    } else {
      selected = settings.states.where((entry) => entry.equals == state)
          .firstOrNull?.imageBase64 ?? control.imageBase64;
    }
    final image = embeddedImage(selected, maxWidth: 1600);
    final unavailable = Column(mainAxisSize: MainAxisSize.min, children: [
      Icon(bound ? Icons.help_outline : Icons.broken_image_outlined),
      if (bound) const LText('std.module.custom.unavailable'),
    ]);
    if (overlay) {
      return image == null ? Center(child: FittedBox(child: unavailable))
          : Image(image: image, fit: backgroundBoxFit(settings.fit),
              alignment: backgroundAlignment(settings.position));
    }
    return FraktalCard(
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (image == null)
          SizedBox(height: 120, child: Center(child: unavailable))
        else
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 460),
            child: Image(image: image, fit: backgroundBoxFit(settings.fit),
                alignment: backgroundAlignment(settings.position)),
          ),
        if (control.label.isNotEmpty)
          Padding(padding: const EdgeInsets.all(12), child: LText(control.label)),
      ]),
    );
  }
}

class _MetricCard extends StatelessWidget {
  final String label;
  final String value;
  final String unit;
  final IconData icon;
  const _MetricCard({
    required this.label,
    required this.value,
    this.unit = '',
    required this.icon,
  });

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 220,
        child: FraktalCard(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(icon, size: 18),
                const SizedBox(width: 7),
                Expanded(child: LText(label, overflow: TextOverflow.ellipsis)),
              ]),
              const SizedBox(height: 10),
              Text('$value${unit.isEmpty ? '' : ' $unit'}',
                  style: Theme.of(context).textTheme.headlineSmall),
            ]),
          ),
        ),
      );
}

class _StateChip extends StatelessWidget {
  final String label;
  final bool active;
  final bool abnormalWhenTrue;
  final bool abnormalWhenFalse;
  const _StateChip({
    required this.label,
    required this.active,
    this.abnormalWhenTrue = false,
    this.abnormalWhenFalse = false,
  });

  @override
  Widget build(BuildContext context) {
    final abnormal =
        (active && abnormalWhenTrue) || (!active && abnormalWhenFalse);
    final colors = Theme.of(context).colorScheme;
    return Chip(
      avatar: Icon(
        active ? Icons.circle : Icons.circle_outlined,
        size: 15,
        color: abnormal
            ? colors.error
            : (active ? colors.primary : colors.outline),
      ),
      label: LText(label),
      side: abnormal ? BorderSide(color: colors.error) : null,
    );
  }
}

/// A button's or input's bound `enabled` (LOCALIZATION §7.3). An unavailable
/// tag disables: Bad/Uncertain data never enables an input.
bool _enabledByBinding(ModuleNode node, ModuleControlDefinition control) {
  final condition = control.enabledWhen;
  if (condition == null) return true;
  final tag = node.tagAt(condition.binding);
  return tag?.usable == true && condition.matches(tag!.value);
}

String _controlKindKey(ModuleControlKind kind) =>
    'std.module.control.${kind.name}';

String _stateTokenKey(ModuleStateToken token) =>
    'std.module.state.${token.name}';

double _responsiveControlWidth(double available, ModuleControlWidth width) {
  if (available <= 0 || available < 600) return available;
  final fraction = available < 900
      ? switch (width) {
          ModuleControlWidth.quarter ||
          ModuleControlWidth.third ||
          ModuleControlWidth.half =>
            0.5,
          ModuleControlWidth.twoThirds || ModuleControlWidth.full => 1.0,
        }
      : switch (width) {
          ModuleControlWidth.quarter => 0.25,
          ModuleControlWidth.third => 1 / 3,
          ModuleControlWidth.half => 0.5,
          ModuleControlWidth.twoThirds => 2 / 3,
          ModuleControlWidth.full => 1.0,
        };
  return ((available + 10) * fraction - 10)
      .clamp(math.min(240.0, available), available)
      .toDouble();
}

IconData _controlIcon(ModuleControlKind kind) => switch (kind) {
      ModuleControlKind.text => Icons.notes,
      ModuleControlKind.value => Icons.data_object,
      ModuleControlKind.indicator => Icons.lightbulb_outline,
      ModuleControlKind.chart => Icons.show_chart,
      ModuleControlKind.button => Icons.smart_button_outlined,
      ModuleControlKind.textInput => Icons.input,
      ModuleControlKind.image => Icons.image_outlined,
      ModuleControlKind.shape => Icons.crop_square,
      ModuleControlKind.level => Icons.battery_5_bar,
      ModuleControlKind.group => Icons.view_agenda_outlined,
    };

Object? _firstValue(ModuleNode node, List<String> paths) {
  for (final path in paths) {
    final value = node.valueAt(path);
    if (value != null) return value;
  }
  return null;
}

bool _asBool(Object? value) => switch (value) {
      bool result => result,
      num result => result != 0,
      String result => result.toLowerCase() == 'true' || result == '1',
      _ => false,
    };

int _asInt(Object? value) => value is num ? value.toInt() : 0;

String _formatNumber(double value) {
  if (value.abs() >= 1000) return value.toStringAsFixed(0);
  if (value.abs() >= 10) return value.toStringAsFixed(1);
  return value.toStringAsFixed(2);
}

Future<void> _manualCommand(BuildContext context, AppState app, ModuleNode node,
    CommandInfo command) async {
  final root = app.rootOf(node.path);
  if (root == null) return;
  if (!app.permitsLocal(GatedAction.manual)) {
    await app.showReleaseReportManual(root.path, node.path, command.value);
    return;
  }
  final accepted =
      await app.repo.manualCommand(root.path, node.path, command.value);
  if (!accepted) {
    await app.showReleaseReportManual(root.path, node.path, command.value);
  }
}

/// The icon of a [ModuleGlyph]; null for [ModuleGlyph.none].
IconData? moduleGlyphIcon(ModuleGlyph glyph) => switch (glyph) {
      ModuleGlyph.none => null,
      ModuleGlyph.check => Icons.check,
      ModuleGlyph.close => Icons.close,
      ModuleGlyph.warning => Icons.warning_amber,
      ModuleGlyph.info => Icons.info_outline,
      ModuleGlyph.lock => Icons.lock_outline,
      ModuleGlyph.lockOpen => Icons.lock_open,
      ModuleGlyph.arrowUp => Icons.arrow_upward,
      ModuleGlyph.arrowDown => Icons.arrow_downward,
      ModuleGlyph.arrowLeft => Icons.arrow_back,
      ModuleGlyph.arrowRight => Icons.arrow_forward,
      ModuleGlyph.play => Icons.play_arrow,
      ModuleGlyph.pause => Icons.pause,
      ModuleGlyph.stop => Icons.stop,
      ModuleGlyph.block => Icons.block,
      ModuleGlyph.power => Icons.power_settings_new,
    };

/// The editing grid: one line per column and row boundary.
class _GridPainter extends CustomPainter {
  final int columns;
  final int rows;
  final Color color;
  const _GridPainter(this.columns, this.rows, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    for (var c = 0; c <= columns; c++) {
      final x = size.width * c / columns;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (var r = 0; r <= rows; r++) {
      final y = size.height * r / rows;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(_GridPainter old) =>
      old.columns != columns || old.rows != rows || old.color != color;
}

/// Asks for a control's cell in [layout]: column, row and spans, counted from
/// 1 as a person reads them. Null = cancelled.
Future<ModuleGridCell?> showGridCellEditor(
  BuildContext context, {
  required ModuleGridLayout layout,
  ModuleGridCell? existing,
}) =>
    showDialog<ModuleGridCell>(
      context: context,
      builder: (_) => _GridCellDialog(layout: layout, existing: existing),
    );

class _GridCellDialog extends StatefulWidget {
  final ModuleGridLayout layout;
  final ModuleGridCell? existing;
  const _GridCellDialog({required this.layout, this.existing});

  @override
  State<_GridCellDialog> createState() => _GridCellDialogState();
}

class _GridCellDialogState extends State<_GridCellDialog> {
  final _form = GlobalKey<FormState>();
  late final _column =
      TextEditingController(text: '${(widget.existing?.column ?? 0) + 1}');
  late final _row =
      TextEditingController(text: '${(widget.existing?.row ?? 0) + 1}');
  late final _columnSpan =
      TextEditingController(text: '${widget.existing?.columnSpan ?? 1}');
  late final _rowSpan =
      TextEditingController(text: '${widget.existing?.rowSpan ?? 1}');

  @override
  void dispose() {
    for (final controller in [_column, _row, _columnSpan, _rowSpan]) {
      controller.dispose();
    }
    super.dispose();
  }

  ModuleGridCell? _read() {
    final c = int.tryParse(_column.text.trim());
    final r = int.tryParse(_row.text.trim());
    final cs = int.tryParse(_columnSpan.text.trim());
    final rs = int.tryParse(_rowSpan.text.trim());
    if (c == null || r == null || cs == null || rs == null) return null;
    final cell =
        ModuleGridCell(column: c - 1, row: r - 1, columnSpan: cs, rowSpan: rs);
    return cell.fits(widget.layout.columns, widget.layout.rows) ? cell : null;
  }

  Widget _field(TextEditingController controller, String label) => Expanded(
        child: TouchTextFormField(
          key: ValueKey('grid-cell-$label'),
          controller: controller,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(labelText: context.tr(label)),
        ),
      );

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const LText('std.module.grid.cell'),
        content: Form(
          key: _form,
          child: SizedBox(
            width: 380,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('${widget.layout.columns} x ${widget.layout.rows}',
                  style: Theme.of(context).textTheme.bodySmall),
              Row(children: [
                _field(_column, 'std.module.grid.column'),
                const SizedBox(width: 8),
                _field(_row, 'std.module.grid.row'),
              ]),
              Row(children: [
                _field(_columnSpan, 'std.module.grid.columnSpan'),
                const SizedBox(width: 8),
                _field(_rowSpan, 'std.module.grid.rowSpan'),
              ]),
              FormField<void>(
                validator: (_) => _read() == null
                    ? context.tr('std.module.grid.cellInvalid')
                    : null,
                builder: (state) => state.hasError
                    ? Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(state.errorText!,
                            style: TextStyle(
                                color: Theme.of(context).colorScheme.error)),
                      )
                    : const SizedBox.shrink(),
              ),
            ]),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const LText('std.common.cancel'),
          ),
          FilledButton(
            key: const ValueKey('grid-cell-save'),
            onPressed: () {
              if (_form.currentState?.validate() ?? false) {
                Navigator.pop(context, _read());
              }
            },
            child: const LText('std.common.save'),
          ),
        ],
      );
}
