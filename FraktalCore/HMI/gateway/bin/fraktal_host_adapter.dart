/// The Fraktal/AB V6.11 host adapter, one process per controller instance.
///
/// It answers the jobs the controller opens on its host-service ingress and
/// keeps and restores its live documents, from published facts alone. Every
/// failure is reported on stdout as one JSON line; discovery is repeated after
/// a pause, and nothing the controller did not acknowledge is ever resent.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:fraktal_gateway/host_adapter.dart';
import 'package:fraktal_opcua_client/cip_host_service.dart';

const _usage = '''
fraktal_host_adapter --host ADDRESS --expect-serial XXXXXXXX [options]

  --host ADDRESS          controller address (required)
  --port N                EtherNet/IP port (default 44818)
  --slot N                controller slot (default 0)
  --expect-serial HEX     exact eight-hex controller serial (required)
  --interval-ms N         milliseconds between reply polls (default 20)
  --once                  answer one round, print health, exit
''';

const _valued = {'--host', '--port', '--slot', '--expect-serial', '--interval-ms'};

Future<void> main(List<String> arguments) async {
  final options = <String, String>{}, flags = <String>{};
  for (var i = 0; i < arguments.length; i++) {
    final a = arguments[i];
    if (a == '--help' || a == '-h') {
      // Asked-for help is an answer, not an error (L16).
      stdout.write(_usage);
      return;
    } else if (a == '--once') {
      flags.add(a);
    } else if (_valued.contains(a) && i + 1 < arguments.length) {
      options[a] = arguments[++i];
    } else {
      // An unknown or misspelt option is refused, never ignored (L16).
      stderr.writeln('fraktal_host_adapter: unknown or incomplete option: $a');
      stderr.write(_usage);
      exit(64);
    }
  }
  final host = options['--host'], serial = options['--expect-serial'];
  final port = int.tryParse(options['--port'] ?? '44818'),
      slot = int.tryParse(options['--slot'] ?? '0'),
      interval = int.tryParse(options['--interval-ms'] ?? '20');
  if (host == null ||
      serial == null ||
      !RegExp(r'^[0-9A-Fa-f]{8}$').hasMatch(serial) ||
      port == null ||
      port < 1 ||
      port > 65535 ||
      slot == null ||
      slot < 0 ||
      slot > 255 ||
      interval == null ||
      interval < 1) {
    stderr.write(_usage);
    exit(64);
  }
  void report(Map<String, Object?> line) => stdout.writeln(jsonEncode(
      {'utc': DateTime.now().toUtc().toIso8601String(), ...line}));
  // A stop request closes the CIP session before the process ends, so the
  // controller does not hold a dead connection until it times out (L16).
  // The loops below see `stopping` and return; main then ends normally once
  // the signal subscriptions are cancelled (an open subscription keeps the
  // VM alive, which used to hang --once forever).
  CipHostDiscovery? active;
  var stopping = false;
  final stopped = Completer<void>();
  Future<void> pauseFor(Duration duration) =>
      Future.any([Future<void>.delayed(duration), stopped.future]);
  Future<void> shutdown(ProcessSignal signal) async {
    if (stopping) return;
    stopping = true;
    report({'state': 'stopping', 'signal': '$signal'});
    stopped.complete();
    try {
      await active?.close().timeout(const Duration(seconds: 5));
    } on Object {
      // Ending anyway: the controller times the session out.
    }
  }

  final signals = <StreamSubscription<ProcessSignal>>[
    ProcessSignal.sigint.watch().listen(shutdown),
    if (!Platform.isWindows) ProcessSignal.sigterm.watch().listen(shutdown),
  ];
  try {
    await _serve(
        host: host,
        port: port,
        slot: slot,
        serial: serial,
        interval: interval,
        once: flags.contains('--once'),
        report: report,
        stopping: () => stopping,
        pauseFor: pauseFor,
        setActive: (discovery) => active = discovery);
  } finally {
    for (final subscription in signals) {
      await subscription.cancel();
    }
  }
}

/// The adapter's discovery and serving loop. Returns when [stopping] turns
/// true or a --once round is done; a failed --once round sets exit code 1.
Future<void> _serve({
  required String host,
  required int port,
  required int slot,
  required String serial,
  required int interval,
  required bool once,
  required void Function(Map<String, Object?>) report,
  required bool Function() stopping,
  required Future<void> Function(Duration) pauseFor,
  required void Function(CipHostDiscovery?) setActive,
}) async {
  while (!stopping()) {
    CipHostDiscovery? found;
    // Discovery walks the whole namespace. After an error (a lost link, a
    // download in progress) it is retried soon; a controller that serves no
    // host services is only looked at again once a minute.
    var pause = const Duration(seconds: 5);
    try {
      found = await cipHostDiscover(
          host: host, port: port, slot: slot, expectSerial: serial.toUpperCase());
      if (stopping()) return;
      setActive(found);
      final ports = found.ingresses;
      // One adapter serving several roots keeps each in its own folder,
      // even under FRAKTAL_AB_CONFIG_SET_DIR (M43).
      final roots = {
        for (final p in ports) p.root,
        for (final r in found.events) r.root,
      };
      final shared = roots.length > 1;
      Directory folder(String root) =>
          directoryFor(root, serial.toUpperCase(), null, shared);
      if (found.isEmpty) {
        report({'state': 'no host services'});
        if (once) return;
        pause = const Duration(minutes: 1);
      } else {
        final services = [
          for (final p in ports)
            RootService(
                p,
                FileStore(folder(p.root)),
                p.rows.containsKey(CipHost.liveDocuments)
                    ? FileMedium(Directory(
                        '${folder(p.root).path}${Platform.pathSeparator}live'))
                    : null)
        ];
        // Each ring is delivered to its root's own events folder, read only when it changed.
        final events = [
          for (final r in found.events)
            HostEventsService.inDirectory(r, folder(r.root), serial.toUpperCase())
        ];
        report({
          'state': 'serving',
          'roots': [for (final p in ports) p.root],
          'eventRings': [for (final e in events) e.reader.root]
        });
        final last = <String, String>{};
        while (!stopping()) {
          for (final service in services) {
            await service.step();
            final health = jsonEncode(service.health.toJson());
            if (last[service.port.root] != health) {
              last[service.port.root] = health;
              report({'root': service.port.root, 'health': service.health.toJson()});
            }
          }
          for (final service in events) {
            await service.step();
            final health = jsonEncode(service.toJson());
            if (last['events:${service.reader.root}'] != health) {
              last['events:${service.reader.root}'] = health;
              report({'root': service.reader.root, 'events': service.toJson()});
            }
          }
          if (once) return;
          await pauseFor(Duration(milliseconds: interval));
        }
      }
    } on Object catch (error) {
      // A stop closes the session under the loop: that error is the stop,
      // not an unavailable controller.
      if (stopping()) return;
      report({'state': 'unavailable', 'error': '$error'});
      if (once) {
        // Not exit(1): returning lets the finally below close the CIP
        // session, and main cancel its signal subscriptions, first.
        exitCode = 1;
        return;
      }
    } finally {
      setActive(null);
      await found?.close();
    }
    await pauseFor(pause);
  }
}
