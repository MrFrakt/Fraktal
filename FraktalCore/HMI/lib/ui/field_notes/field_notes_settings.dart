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
      title: const LText('Allow camera on this panel?'),
      content: const SizedBox(
        width: 480,
        child: LText(
            'Technicians can then take photos and record video for field '
            'notes. Follow your plant\'s photo policy: no people, no '
            'screens with personal data. Photos can be blurred before '
            'they are saved; videos cannot, and are recorded without '
            'sound.'),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const LText('Cancel')),
        FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const LText('Allow camera')),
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
              title: const LText('Camera for field notes'),
              subtitle: LText(cameraPlatformSupported
                  ? 'Photo and video capture on this panel. Viewing notes '
                      'never needs it.'
                  : 'This platform has no camera support; photos can be '
                      'chosen from files.'),
            ),
            ListTile(
              leading: const Icon(Icons.sd_storage_outlined),
              title: const LText('Media storage on this panel'),
              subtitle: used == null
                  ? null
                  : LText('{used} MiB used of {quota} MiB', args: {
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
            LText('Who may add notes (all panels)',
                style: theme.textTheme.labelLarge),
            _LevelRow(
              key: const Key('settings.faultNotesLevel'),
              label: 'Fault notes',
              value: app.content.faultNotesLevel,
              onChanged: (l) => app.content.setNoteLevels(faultNotes: l),
            ),
            _LevelRow(
              key: const Key('settings.guidanceNotesLevel'),
              label: 'Guidance step notes',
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
          ? const LText('Default')
          : null,
      trailing: DropdownButton<AccessLevel>(
        value: value,
        items: [
          for (final level in AccessLevel.values)
            if (level != AccessLevel.none)
              DropdownMenuItem(value: level, child: LText(level.name)),
        ],
        onChanged: (l) {
          if (l != null) onChanged(l);
        },
      ),
    );
  }
}
