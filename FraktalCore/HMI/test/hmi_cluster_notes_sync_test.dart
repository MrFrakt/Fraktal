// HMI cluster spec §6.7: field notes reach every panel of the cluster, by push
// when saved and by comparison afterwards.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/content/canonical_json.dart';
import 'package:fraktal_hmi/content/field_notes.dart';
import 'package:fraktal_hmi/content/media_store.dart';
import 'package:fraktal_hmi/data/panel_key_store.dart';
import 'package:fraktal_hmi/data/sim_repository.dart';
import 'package:fraktal_hmi/domain/types.dart';
import 'package:fraktal_hmi/peer/peer_runtime.dart';
import 'package:fraktal_hmi/peer/peer_runtime_io.dart';
import 'package:fraktal_hmi/state/cluster_controller.dart';
import 'package:fraktal_hmi/state/field_notes_controller.dart';
import 'package:fraktal_hmi/state/notes_sync.dart';

const _ids = [
  '0a1b2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d',
  '1b2c3d4e-5f6a-4b7c-8d9e-0f1a2b3c4d5e',
  '2c3d4e5f-6a7b-4c8d-9e0f-1a2b3c4d5e6f',
];
const _author = NoteAuthor('tech1', AccessLevel.technician);
final _scope = FieldNoteScope.faultInstance('Press.Clamp', 2001);
const _subject = FieldNoteSubject(sourcePath: 'Press.Clamp');

class _Panel {
  _Panel(this.repo, this.id, {DateTime Function()? clock, int? batch})
      : notes = FieldNotesController(clock: clock) {
    cluster = ClusterController(
        runtime: NativePeerRuntime(),
        keyStore: MemoryPanelKeyStore(),
        heartbeatInterval: const Duration(days: 1))
      ..configure(panelId: id, settings: const ClusterSettings());
    notes.configure(
        panelId: id, quotaBytes: 1 << 26, captureEnabled: true);
    if (batch == null) {
      NotesSync(cluster, notes);
    } else {
      NotesSync(cluster, notes, maxBatchBytes: batch);
    }
    feed = repo.forest().listen((forest) =>
        cluster.observe(repo, forest.last.panels, live: true));
  }
  final SimRepository repo;
  final String id;
  final FieldNotesController notes;
  late final ClusterController cluster;
  late final StreamSubscription<Object?> feed;

  Future<void> join() async {
    final socket = await ServerSocket.bind(InternetAddress.anyIPv4, 0);
    final port = socket.port;
    await socket.close();
    expect(
        await cluster.switchOn(ClusterSettings(
            name: id.substring(0, 8), address: '127.0.0.1', port: port)),
        '');
    await pumpEventQueue();
  }

  Future<FieldNoteEntry> write(String text) => notes.addText(
      scope: _scope, subject: _subject, author: _author, text: text);

  List<String> get texts =>
      [for (final e in notes.book.entriesFor(_scope)) e.current.text]..sort();

  Future<void> dispose() async {
    await feed.cancel();
    cluster.dispose();
    notes.dispose();
  }
}

Future<void> _until(bool Function() done) async {
  for (var i = 0; i < 300 && !done(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
  expect(done(), isTrue);
}

void main() {
  test('one content has one text and one hash', () {
    expect(
        canonicalJson({
          'b': [1.0, -0.0, 1.5, 1e21, 1e-7, 12345678901234567890.0],
          'a': {'é': null, 'B': true, 'A': 'x"y\n'},
        }),
        r'{"a":{"A":"x\"y\n","B":true,"é":null},'
        '"b":[1,0,1.5,1000000000000000000000,1e-7,12345678901234567168]}');
    expect(canonicalHash({'x': 1, 'y': 2.0}), canonicalHash({'y': 2, 'x': 1.0}));
    expect(() => canonicalJson(double.nan), throwsArgumentError);
  });

  group('between panels', () {
    late SimRepository repo;
    final panels = <_Panel>[];

    Future<_Panel> add(int index, {DateTime Function()? clock, int? batch}) async {
      final panel = _Panel(repo, _ids[index], clock: clock, batch: batch);
      panels.add(panel);
      await pumpEventQueue();
      return panel;
    }

    setUp(() async {
      repo = SimRepository();
      final demo = (await repo.forest().first).last.panels!;
      for (final row in demo.rows) {
        await repo.removePanel('StationA', row.panelId);
      }
    });
    tearDown(() async {
      for (final panel in panels) {
        await panel.dispose();
      }
      panels.clear();
      repo.dispose();
    });

    test('joining brings both sides together, then a save arrives by itself',
        () async {
      final a = await add(0);
      final b = await add(1);
      await a.write('from a');
      await b.write('from b');
      await a.join();
      await b.join();
      await _until(() =>
          a.texts.length == 2 &&
          b.texts.length == 2 &&
          a.notes.syncHash == b.notes.syncHash);
      expect(a.texts, ['from a', 'from b']);

      final note = await a.write('new');
      await _until(() => b.notes.book[note.id] != null);
      await b.notes.editText(note.id, 'edited at b', _author);
      await _until(
          () => a.notes.book[note.id]!.current.text == 'edited at b');
      expect(a.notes.book[note.id]!.revisions, hasLength(2));
      await a.notes.delete(note.id, _author);
      await _until(() => b.notes.book[note.id]!.deleted);
      expect(a.notes.syncHash, b.notes.syncHash);
    });

    test('a panel that was off catches up, whatever its clock says', () async {
      final a = await add(0);
      final b = await add(1, clock: () => DateTime.utc(1990));
      await a.join();
      await b.join();
      await _until(() => a.notes.syncHash == b.notes.syncHash);
      await b.feed.cancel();
      await b.cluster.runtime.stop();
      final kept = await a.write('while b was off');
      await a.cluster.syncPeers();
      expect(a.cluster.peers[_ids[1]], PeerState.unreachable);
      expect(b.notes.book[kept.id], isNull);

      // b starts again: its settings and key are as it left them.
      final again = ClusterController(
          runtime: NativePeerRuntime(),
          keyStore: b.cluster.keyStore,
          heartbeatInterval: const Duration(days: 1))
        ..configure(panelId: _ids[1], settings: b.cluster.settings);
      addTearDown(again.dispose);
      NotesSync(again, b.notes);
      again.observe(repo, (await repo.forest().first).last.panels, live: true);
      await _until(() => b.notes.book[kept.id] != null);
    });

    test('many notes go in several messages', () async {
      final a = await add(0, batch: 2000);
      final b = await add(1, batch: 2000);
      for (var i = 0; i < 40; i++) {
        await a.write('a $i ${'x' * 200}');
        await b.write('b $i ${'x' * 200}');
      }
      await a.join();
      await b.join();
      await _until(() =>
          a.notes.syncHash == b.notes.syncHash && a.texts.length == 80);
    });

    test('a photo is fetched when opened, checked, and kept', () async {
      final a = await add(0);
      final b = await add(1);
      await a.join();
      await b.join();
      final video = Uint8List.fromList(List.generate(300000, (i) => i % 251));
      final note = await a.notes.addVideo(
          scope: _scope,
          subject: _subject,
          author: _author,
          mp4: video,
          durationMs: 1000);
      await _until(() => b.notes.book[note.id] != null);
      final ref = note.current.media!;
      expect(await b.notes.media.read(ref.sha256), isNull, reason: 'lazy');
      expect(await b.notes.readMedia(ref), video);
      expect(await b.notes.media.read(ref.sha256), video);
      final unknown = MediaRef(
          sha256: '00' * 32, kind: MediaKind.photo, byteSize: 10);
      expect(await b.notes.readMedia(unknown), isNull);
    });

    test('a panel with the switch off neither sends nor takes', () async {
      final a = await add(0);
      final b = await add(1);
      final c = await add(2);
      await a.join();
      await b.join();
      await _until(() => a.notes.syncHash == b.notes.syncHash);
      await b.cluster.switchOff();
      await a.write('a only');
      await b.write('b only');
      await c.join();
      await _until(() => c.texts.contains('a only'));
      expect(b.texts, ['b only']);
      expect(a.texts, ['a only']);
      expect(c.texts, ['a only']);
    });
  });

  test('a purged deletion does not come back', () async {
    var now = DateTime.utc(2026);
    final a = FieldNotesController(clock: () => now)
      ..configure(panelId: _ids[0], quotaBytes: 1 << 20, captureEnabled: false);
    final note = await a.addText(
        scope: _scope, subject: _subject, author: _author, text: 'x');
    await a.delete(note.id, _author);
    expect(a.syncIndex(), hasLength(1));
    now = DateTime.utc(2026, 9);
    expect(a.syncIndex(), isEmpty);
    final b = FieldNotesController(clock: () => now);
    expect(await b.mergeRemote([a.book[note.id]!]), 0);
    expect(b.book.entries, isEmpty);
    a.dispose();
    b.dispose();
  });
}
