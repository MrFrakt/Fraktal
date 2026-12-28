/// "Panels": the cluster panels the controller keeps (Core §3.10.3, cluster
/// spec §3). The PLC owns the table and gates every change; this page shows it
/// and asks for removals.
library;

import 'package:flutter/material.dart';

import '../domain/hmi_panel.dart';
import '../domain/types.dart';
import '../localization/localized_text.dart';
import '../peer/peer_runtime_base.dart';
import '../state/app_state.dart';
import '../state/cluster_controller.dart';
import '../state/content_sync.dart';
import '../state/hmi_clock.dart';
import 'cluster_merge_form.dart';
import 'touch_text_field.dart';

Future<void> showPanelsPage(BuildContext context, AppState app) =>
    showDialog<void>(
        context: context, builder: (context) => PanelsPage(app: app));

class PanelsPage extends StatefulWidget {
  const PanelsPage({super.key, required this.app});
  final AppState app;

  @override
  State<PanelsPage> createState() => _PanelsPageState();
}

class _PanelsPageState extends State<PanelsPage> {
  String? _refusal;
  String? _busyPanel;

  @override
  void initState() {
    super.initState();
    // Off the build: the check announces its first state at once.
    WidgetsBinding.instance
        .addPostFrameCallback((_) => widget.app.cluster?.checkPeers());
  }

  Future<void> _switchCluster(bool on) async {
    final app = widget.app;
    final cluster = app.cluster!;
    ClusterSettings? wanted;
    if (on) {
      final detected = await cluster.detectedAddress();
      if (!mounted) return;
      wanted = await showDialog<ClusterSettings>(
          context: context,
          builder: (context) => _JoinDialog(
              settings: cluster.settings,
              detectedAddress: detected,
              nameOnly: cluster.viaGateway));
      if (wanted == null || !mounted) return;
    }
    setState(() => _refusal = null);
    final refusal = await app.setClusterUpdate(on,
        as: wanted,
        ask: (review) async =>
            mounted ? showClusterMergeForm(context, app, review) : null);
    if (!mounted) return;
    setState(() => _refusal = refusal.isEmpty ? null : refusal);
    if (refusal.isEmpty && on) await cluster.checkPeers();
  }

  Future<void> _remove(PanelRegistry registry, HmiPanel panel) async {
    final app = widget.app;
    if (!app.permitsRegistryChange) {
      Navigator.of(context).pop();
      await app.showReleaseReportAction(registry.ownerPath,
          GatedAction.accessPolicy, 'std.panels.removeBlocked');
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const LText('std.panels.removeTitle'),
        content: SizedBox(
          width: 420,
          child: LText('std.panels.removeConfirm', args: {'name': panel.name}),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const LText('std.common.cancel')),
          FilledButton(
              key: const Key('panels.remove.confirm'),
              onPressed: () => Navigator.pop(context, true),
              child: const LText('std.panels.remove')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _busyPanel = panel.panelId;
      _refusal = null;
    });
    final refusal =
        await app.repo.removePanel(registry.ownerPath, panel.panelId);
    if (!mounted) return;
    setState(() {
      _busyPanel = null;
      _refusal = refusal.isEmpty ? null : refusal;
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final cluster = app.cluster;
    final theme = Theme.of(context);
    return Dialog(
      insetPadding: EdgeInsets.zero,
      child: Scaffold(
        appBar: AppBar(
          title: const LText('std.panels.title'),
          leading: IconButton(
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        ),
        body: SafeArea(
          child: ListenableBuilder(
            listenable: Listenable.merge([app, cluster, app.contentSync]),
            builder: (context, _) {
              final registry = app.panelRegistry;
              final changes = app.panelAddressLog.changes;
              return SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const LText('std.panels.help'),
                        const SizedBox(height: 16),
                        if (registry == null)
                          const LText('std.error.panelRegistryAbsent')
                        else ...[
                          if (app.registryIsOpen) ...[
                            const _Notice(
                                key: Key('panels.openWarning'),
                                icon: Icons.lock_open_outlined,
                                text: 'std.panels.openWarning'),
                            const SizedBox(height: 12),
                          ],
                          if (_refusal != null) ...[
                            _Notice(
                                key: const Key('panels.refusal'),
                                icon: Icons.error_outline,
                                text: _refusal!),
                            const SizedBox(height: 12),
                          ],
                          if (cluster != null) ...[
                            _ClusterSwitch(
                              cluster: cluster,
                              admin: app.session.level == AccessLevel.admin,
                              readOnly: app.repoReadOnly,
                              onChanged: _switchCluster,
                            ),
                            const SizedBox(height: 16),
                          ],
                          LText('std.panels.count',
                              style: theme.textTheme.titleMedium,
                              args: {
                                'count': registry.rows.length,
                                'capacity': registry.capacity,
                              }),
                          if (registry.rows.isEmpty)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 12),
                              child: LText('std.panels.empty'),
                            ),
                          for (final panel in registry.rows)
                            _PanelRow(
                              key: ValueKey('panels.row.${panel.panelId}'),
                              panel: panel,
                              isThis: panel.panelId ==
                                  (cluster?.memberId ?? app.notes.panelId),
                              busy: _busyPanel == panel.panelId,
                              peer: cluster?.peers[panel.panelId],
                              content: cluster?.enabled ?? false
                                  ? app.contentSync?.standing[panel.panelId]
                                  : null,
                              onRemove: app.repoReadOnly || _busyPanel != null
                                  ? null
                                  : () => _remove(registry, panel),
                            ),
                          if (changes.isNotEmpty) ...[
                            const Divider(height: 32),
                            LText('std.panels.addressChanges',
                                style: theme.textTheme.titleMedium),
                            const LText('std.panels.addressChangesHelp'),
                            for (final change in changes)
                              ListTile(
                                dense: true,
                                leading: const Icon(Icons.swap_horiz),
                                title: Text(change.panelName),
                                subtitle:
                                    Text('${change.from} → ${change.to}'),
                                trailing: Text(_time(change.at)),
                              ),
                          ],
                        ],
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

String _time(DateTime value) {
  final t = value.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${t.year}-${two(t.month)}-${two(t.day)} '
      '${two(t.hour)}:${two(t.minute)}';
}

class _Notice extends StatelessWidget {
  const _Notice({super.key, required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
          color: scheme.errorContainer, borderRadius: BorderRadius.circular(8)),
      child: Row(children: [
        Icon(icon, color: scheme.onErrorContainer),
        const SizedBox(width: 12),
        Expanded(
            child:
                LText(text, style: TextStyle(color: scheme.onErrorContainer))),
      ]),
    );
  }
}

class _PanelRow extends StatelessWidget {
  const _PanelRow({
    super.key,
    required this.panel,
    required this.isThis,
    required this.busy,
    required this.onRemove,
    this.peer,
    this.content,
  });
  final HmiPanel panel;
  final bool isThis;
  final bool busy;
  final VoidCallback? onRemove;

  /// What this panel found when it asked that one; null = not asked.
  final PeerState? peer;

  /// Whether that panel shows the same layouts as this one; null = not known.
  final ContentStanding? content;

  @override
  Widget build(BuildContext context) {
    final seen = panel.lastSeen;
    final changed = panel.keyChanged;
    final marks = <String>[
      if (isThis) 'std.panels.markThis',
      if (panel.isStatic) 'std.panels.markStatic',
      if (panel.isStale(hmiNow())) 'std.panels.markStale',
      if (panel.viaGateway) 'std.panels.markGateway',
      if (!panel.isStatic && !panel.peerServiceUp) 'std.panels.markServiceDown',
      if (peer case final state?)
        switch (state) {
          PeerState.checking => 'std.panels.peerChecking',
          PeerState.reachable => 'std.panels.peerReachable',
          PeerState.unreachable => 'std.panels.peerUnreachable',
          PeerState.untrusted => 'std.panels.peerUntrusted',
        },
      // What it held when it last answered says nothing while it is away.
      if (content case final standing?
          when peer == null || peer == PeerState.reachable)
        switch (standing) {
          ContentStanding.inStep => 'std.panels.contentInStep',
          ContentStanding.waiting => 'std.panels.contentWaiting',
          ContentStanding.off => 'std.panels.contentOff',
          ContentStanding.otherVersion => 'std.panels.contentOtherVersion',
          ContentStanding.failed => 'std.panels.contentFailed',
        },
    ];
    return Card(
      margin: const EdgeInsets.only(top: 10),
      child: ListTile(
        leading: Icon(
            panel.viaGateway ? Icons.language_outlined : Icons.monitor_outlined),
        title: Text(panel.name),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${panel.address}:${panel.port}'),
            if (seen != null)
              LText(
                  panel.timeSynchronized
                      ? 'std.panels.lastSeen'
                      : 'std.panels.lastSeenUnsynchronized',
                  args: {'time': _time(seen)}),
            if (changed != null)
              LText('std.panels.keyChanged', args: {'time': _time(changed)}),
            if (marks.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final mark in marks)
                    Chip(
                        visualDensity: VisualDensity.compact,
                        label: LText(mark)),
                ]),
              ),
          ],
        ),
        trailing: busy
            ? const SizedBox.square(
                dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
            : IconButton(
                key: ValueKey('panels.remove.${panel.panelId}'),
                tooltip: context.tr('std.panels.remove'),
                icon: const Icon(Icons.delete_outline),
                onPressed: onRemove),
      ),
    );
  }
}

/// "Cluster update" on this panel, and why it is not fully working if so.
class _ClusterSwitch extends StatelessWidget {
  const _ClusterSwitch({
    required this.cluster,
    required this.admin,
    required this.readOnly,
    required this.onChanged,
  });
  final ClusterController cluster;
  final bool admin;
  final bool readOnly;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final supported = cluster.available;
    final problem = cluster.problem;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchListTile(
          key: const Key('panels.cluster'),
          contentPadding: EdgeInsets.zero,
          title: const LText('std.panels.clusterUpdate'),
          subtitle: LText(!supported
              ? 'std.panels.unsupported'
              : !admin
                  ? 'std.settings.adminOnly'
                  : 'std.panels.clusterUpdateHelp'),
          value: cluster.enabled,
          onChanged: supported && admin && !readOnly && !cluster.busy
              ? onChanged
              : null,
        ),
        if (cluster.busy) const LinearProgressIndicator(),
        if (cluster.enabled && problem != null)
          _Notice(
              key: const Key('panels.problem'),
              icon: Icons.sync_problem,
              text: problem),
        if (cluster.enabled && cluster.serving)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              key: const Key('panels.check'),
              onPressed: cluster.checkPeers,
              icon: const Icon(Icons.refresh),
              label: const LText('std.panels.check'),
            ),
          ),
      ],
    );
  }
}

/// Asks how this panel appears to the others before it joins.
class _JoinDialog extends StatefulWidget {
  const _JoinDialog(
      {required this.settings,
      required this.detectedAddress,
      required this.nameOnly});
  final ClusterSettings settings;
  final String detectedAddress;

  /// A gateway's address is its site's, set where it is installed.
  final bool nameOnly;

  @override
  State<_JoinDialog> createState() => _JoinDialogState();
}

class _JoinDialogState extends State<_JoinDialog> {
  late final _name = TextEditingController(text: widget.settings.name);
  late final _address = TextEditingController(
      text: widget.settings.address.isEmpty
          ? widget.detectedAddress
          : widget.settings.address);
  late final _port =
      TextEditingController(text: '${widget.settings.port}');
  String? _nameError;
  String? _addressError;
  String? _portError;

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    _port.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _name.text.trim();
    // Fields that are not shown are not judged either.
    final hidden = widget.nameOnly;
    final address = _address.text.trim();
    final port = hidden
        ? widget.settings.port
        : int.tryParse(_port.text.trim()) ?? 0;
    setState(() {
      _nameError = PanelRequest.isName(name) ? null : 'std.panels.nameInvalid';
      _addressError = hidden || PanelRequest.isAddress(address)
          ? null
          : 'std.panels.addressInvalid';
      _portError = hidden || PanelRequest.isPort(port)
          ? null
          : 'std.panels.portInvalid';
    });
    if (_nameError != null || _addressError != null || _portError != null) {
      return;
    }
    Navigator.pop(
        context,
        ClusterSettings(
          name: name,
          // Left as detected, the panel follows its address when it moves.
          address: address == widget.detectedAddress ? '' : address,
          port: port,
        ));
  }

  Widget _field(String key, TextEditingController controller, String label,
          String help, String? error,
          {TextInputType? keyboard}) =>
      Padding(
        padding: const EdgeInsets.only(top: 14),
        child: TouchTextField(
          key: Key(key),
          controller: controller,
          keyboardType: keyboard,
          maxLines: 1,
          decoration: InputDecoration(
            border: const OutlineInputBorder(),
            labelText: context.tr(label),
            helperText: context.tr(help),
            helperMaxLines: 3,
            errorText: error == null ? null : context.tr(error),
            errorMaxLines: 3,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const LText('std.panels.joinTitle'),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const LText('std.panels.joinHelp'),
                _field('panels.join.name', _name, 'std.panels.name',
                    'std.panels.nameHelp', _nameError),
                if (!widget.nameOnly) ...[
                  _field('panels.join.address', _address, 'std.panels.address',
                      'std.panels.addressHelp', _addressError),
                  _field('panels.join.port', _port, 'std.panels.port',
                      'std.panels.portHelp', _portError,
                      keyboard: TextInputType.number),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const LText('std.common.cancel')),
          FilledButton(
              key: const Key('panels.join.confirm'),
              onPressed: _submit,
              child: const LText('std.panels.join')),
        ],
      );
}
