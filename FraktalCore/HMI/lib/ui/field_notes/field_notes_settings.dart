/// ADMIN settings for field notes (HMI cluster spec §2, §6.2, §6.4):
///
/// - camera capture on this panel (local, logged, off by default);
/// - this panel's media quota (local; default 2 GiB);
/// - the minimum levels for fault and guidance notes (in the customization
///   bundle, so every panel of a cluster agrees).
library;

import 'dart:async';

import 'package:flutter/material.dart';

import '../../content/module_content_controller.dart';
import '../../domain/connection_settings.dart';
import '../../domain/types.dart';
import '../../localization/localized_text.dart';
import '../../state/app_state.dart';
import 'camera_capture_screen.dart' show cameraPlatformSupported;

const List<int> kMediaQuotaChoicesMiB = [512, 1024, 2048, 4096, 8192, 16384];

class FieldNotesSettings extends StatefulWidget {
  const FieldNotesSettings({super.key, required this.app});
  final AppState app;

  @override
  State<FieldNotesSettings> createState() => _FieldNotesSettingsState();
}

/// Asks before camera capture is switched on, with the plant photo policy
/// shown first (cluster spec §6.3). True when the ADMIN allows it.
Future<bool> confirmAllowCamera(BuildContext context) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const LText('std.notes.cameraAllowTitle'),
      content: const SizedBox(
        width: 480,
        child: LText(
            'std.notes.cameraAllowHelp'),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const LText('std.common.cancel')),
        FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const LText('std.notes.cameraAllow')),
      ],
    ),
  );
  return ok == true;
}

class _FieldNotesSettingsState extends State<FieldNotesSettings> {
  int? _usedBytes;

  @override
  void initState() {
    super.initState();
    _refreshUsage();
  }

  void _refreshUsage() {
    unawaited(widget.app.notes.media.usedBytes().then((used) {
      if (mounted) setState(() => _usedBytes = used);
    }, onError: (Object _) {}));
  }

  Future<void> _setCapture(bool enabled) async {
    if (enabled) {
      if (!await confirmAllowCamera(context)) return;
    }
    widget.app.setMediaCaptureEnabled(enabled);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([app.notes, app.content]),
      builder: (context, _) {
        // Read inside the builder, so a quota change from anywhere shows.
        final quotaMiB = app.notes.quotaBytes ~/ (1024 * 1024);
        final choices = {...kMediaQuotaChoicesMiB, quotaMiB}.toList()..sort();
        final used = _usedBytes;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SwitchListTile(
              key: const Key('settings.mediaCapture'),
              value: app.notes.captureEnabled,
              onChanged: cameraPlatformSupported ? _setCapture : null,
              secondary: const Icon(Icons.photo_camera_outlined),
              title: const LText('std.notes.cameraSetting'),
              subtitle: LText(cameraPlatformSupported
                  ? 'std.notes.cameraSettingHelp'
                  : 'std.notes.cameraUnsupported'),
            ),
            ListTile(
              leading: const Icon(Icons.sd_storage_outlined),
              title: const LText('std.notes.storage'),
              subtitle: used == null
                  ? null
                  : LText('std.notes.storageUsed', args: {
                      'used': (used / (1024 * 1024)).toStringAsFixed(1),
                      'quota': quotaMiB,
                    }),
              trailing: DropdownButton<int>(
                key: const Key('settings.mediaQuota'),
                value: quotaMiB,
                items: [
                  for (final mib in choices)
                    DropdownMenuItem(
                        value: mib,
                        child: Text(mib % 1024 == 0
                            ? '${mib ~/ 1024} GiB'
                            : '$mib MiB')),
                ],
                onChanged: (mib) {
                  if (mib == null) return;
                  final clamped = mib.clamp(ConnectionSettings.minMediaQuotaMiB,
                      ConnectionSettings.maxMediaQuotaMiB);
                  app.setMediaQuotaMiB(clamped);
                  _refreshUsage();
                },
              ),
            ),
            const SizedBox(height: 8),
            LText('std.notes.levels',
                style: theme.textTheme.labelLarge),
            _LevelRow(
              key: const Key('settings.faultNotesLevel'),
              label: 'std.notes.levelFault',
              value: app.content.faultNotesLevel,
              onChanged: (l) => app.content.setNoteLevels(faultNotes: l),
            ),
            _LevelRow(
              key: const Key('settings.guidanceNotesLevel'),
              label: 'std.notes.levelGuidance',
              value: app.content.guidanceNotesLevel,
              onChanged: (l) => app.content.setNoteLevels(guidanceNotes: l),
            ),
          ]);
      },
    );
  }
}

class _LevelRow extends StatelessWidget {
  const _LevelRow(
      {super.key,
      required this.label,
      required this.value,
      required this.onChanged});
  final String label;
  final AccessLevel value;
  final ValueChanged<AccessLevel> onChanged;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      title: LText(label),
      subtitle: value == ModuleContentController.defaultNoteLevel
          ? const LText('std.common.default')
          : null,
      trailing: DropdownButton<AccessLevel>(
        value: value,
        items: [
          for (final level in AccessLevel.values)
            if (level != AccessLevel.none)
              DropdownMenuItem(value: level, child: LText('std.accessLevel.${level.name}')),
        ],
        onChanged: (l) {
          if (l != null) onChanged(l);
        },
      ),
    );
  }
}
