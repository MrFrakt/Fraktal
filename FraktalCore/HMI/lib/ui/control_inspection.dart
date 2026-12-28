import 'dart:async';

import 'package:flutter/material.dart';

import '../domain/module_node.dart';
import '../domain/types.dart';
import '../localization/localized_text.dart';

/// Snapshot inspection uses values already present in the owning view.
void showControlInspection(
  BuildContext context, {
  required String path,
  PublishedTagValue? tag,
  CfgField? field,
  String? reason,
  bool? synchronized,
  CommandInfo? command,
}) {
  unawaited(showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const LText('std.module.custom.inspect'),
      content: SingleChildScrollView(
          child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SelectableText(path),
          if (field?.labelKey.isNotEmpty == true) LText(field!.labelKey),
          if (tag != null) ...[
            Text('${tag.typeName} · ${controlQualityText(context, tag)}'),
            if (tag.sourceTimestamp != null)
              LText('std.module.custom.sourceTime',
                  args: {'time': tag.sourceTimestamp!.toIso8601String()}),
          ],
          if (synchronized == false)
            const LText('std.module.custom.clockUnsynchronized'),
          if (field != null || tag?.usable == true)
            LText('std.module.custom.rawValue', args: {
              'value': field?.value ?? tag?.value ?? '—',
            }),
          if (field != null) ...[
            if (field.minimum != null || field.maximum != null)
              LText('std.module.custom.configLimits', args: {
                'min': field.minimum ?? '—',
                'max': field.maximum ?? '—',
                'unit': context.tr(field.unitKey),
              }),
            if (field.hasWriteCapability)
              Text('${field.writeKey} · #${field.writeRevision}'),
            if (field.writeLevel != null)
              LText('std.access.${field.writeLevel!.name}'),
            if (field.requiresReady)
              const LText('std.module.custom.configReady'),
          ],
          if (command != null) ...[
            LText(command.label),
            Text('#${command.value}'),
            LText('std.module.custom.commandStyle.${command.style.name}'),
          ],
          if (reason != null) LText(reason),
        ],
      )),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const LText('std.common.close')),
      ],
    ),
  ));
}

String controlQualityText(BuildContext context, PublishedTagValue? tag) {
  if (tag == null) return context.tr('std.module.custom.unavailable');
  final status =
      tag.statusCode.toUnsigned(32).toRadixString(16).padLeft(8, '0');
  return '${context.tr('std.module.custom.quality.${tag.quality.name}')} · 0x$status';
}
