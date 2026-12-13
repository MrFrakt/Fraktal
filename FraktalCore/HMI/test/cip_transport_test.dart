import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_opcua_client/src/cip_namespace.dart';
import 'package:fraktal_opcua_client/src/cip_transport.dart';
import 'package:fraktal_opcua_client/src/opcua_session_client.dart';

Uint8List u32(int n) =>
    (ByteData(4)..setUint32(0, n, Endian.little)).buffer.asUint8List();

class Peer {
  final ServerSocket server;
  Socket? socket;
  final connections = <Socket>[];
  final buffers = <Socket, Uint8List>{};
  final List<int> services = [];
  final List<Uint8List> tagWrites = [];
  int writeStatus = 0;
  bool hangWrite = false;
  bool split = false, hang = false;
  String? corrupt;
  int identitySerial = 0x601fc87b;
  Peer._(this.server) {
    server.listen((s) {
      socket = s;
      connections.add(s);
      buffers[s] = Uint8List(0);
      s.listen((chunk) => receive(s, chunk), onError: (Object _) {});
    });
  }
  static Future<Peer> open() async =>
      Peer._(await ServerSocket.bind(InternetAddress.loopbackIPv4, 0));
  Future<void> close() async {
    for (final socket in connections) {
      socket.destroy();
    }
    await server.close();
  }

  Future<CipSocketTransport> connect(
          {String serial = '601FC87B',
          Duration timeout = const Duration(seconds: 1)}) =>
      CipSocketTransport.connect(
          host: '127.0.0.1',
          port: server.port,
          expectSerial: serial,
          timeout: timeout);
  void receive(Socket source, Uint8List chunk) {
    var buffer = Uint8List.fromList([...buffers[source]!, ...chunk]);
    buffers[source] = buffer;
    while (buffer.length >= 24) {
      final size =
          24 + ByteData.sublistView(buffer).getUint16(2, Endian.little);
      if (buffer.length < size) return;
      final frame = Uint8List.sublistView(buffer, 0, size);
      buffer = Uint8List.fromList(buffer.sublist(size));
      buffers[source] = buffer;
      unawaited(reply(source, frame));
    }
  }

  Future<void> reply(Socket source, Uint8List frame) async {
    final header = ByteData.sublistView(frame);
    final command = header.getUint16(0, Endian.little);
    if (command == 0x66) return;
    Uint8List cpf(int address, int id, int kind, List<int> data) =>
        Uint8List.fromList([
          0,
          0,
          0,
          0,
          0,
          0,
          2,
          0,
          ...cipWords([address, address == 0 ? 0 : 4]),
          if (address != 0) ...u32(id),
          ...cipWords([kind, data.length]),
          ...data
        ]);
    late Uint8List payload;
    if (command == 0x65) {
      payload = Uint8List.fromList([1, 0, 0, 0]);
    } else if (command == 0x6f) {
      final cip = Uint8List.sublistView(frame, 40);
      final service = cip[0];
      services.add(service);
      final body = Uint8List.sublistView(cip, 6),
          b = ByteData.sublistView(body);
      if (service == 0x5b) {
        expect(cip.sublist(2, 6), [0x20, 6, 0x24, 1]);
        expect(b.getUint32(26, Endian.little) & 0xffff, 4000);
        final data = [
          ...u32(0x11223344),
          ...u32(0x55667788),
          ...body.sublist(10, 18),
          ...u32(10000),
          ...u32(10000),
          0,
          0
        ];
        payload = cpf(0, 0, 0xb2, [service | 0x80, 0, 0, 0, ...data]);
      } else {
        expect(service, 0x4e);
        payload = cpf(0, 0, 0xb2, [0xce, 0, 0, 0]);
      }
    } else {
      expect(command, 0x70);
      expect(header.getUint32(36, Endian.little), 0x11223344);
      final sequence = header.getUint16(44, Endian.little), service = frame[46];
      services.add(service);
      if (hang && service == 0x52) return;
      if (service == 0x4d) {
        tagWrites.add(Uint8List.fromList(frame.sublist(46)));
        if (hangWrite) return;
      }
      if (service == 0x0e)
        expect(frame.sublist(48), [0x20, 1, 0x24, 1, 0x30, 6]);
      final data = service == 0x4d
          ? Uint8List(0)
          : service == 0x0e
              ? u32(identitySerial)
              : Uint8List.fromList([0xc4, 0, ...u32(42)]);
      payload =
          cpf(0xa1, corrupt == 'connection' ? 0x55667789 : 0x55667788, 0xb1, [
        ...cipWords([corrupt == 'sequence' ? sequence + 1 : sequence]),
        service | 0x80,
        0,
        service == 0x4d ? writeStatus : 0,
        0,
        ...data
      ]);
    }
    final response = Uint8List.fromList([...frame.sublist(0, 24), ...payload]);
    final b = ByteData.sublistView(response);
    b.setUint16(2, payload.length, Endian.little);
    b.setUint32(4, 0x12343210, Endian.little);
    if (command == 0x70) {
      b.setUint32(12, 0, Endian.little);
      b.setUint32(16, 0, Endian.little);
    }
    if (corrupt == 'context' && command == 0x6f)
      b.setUint32(12, 1234567, Endian.little);
    try {
      if (split) {
        source.add(response.sublist(0, 7));
        await source.flush();
        await Future<void>.delayed(const Duration(milliseconds: 1));
        source.add(response.sublist(7));
      } else {
        source.add(response);
      }
      await source.flush();
    } on Object {/* Client must close a malformed or timed-out connection. */}
  }
}

void main() {
  test('the wall clock read is a bounded read of WallClockTime UTC', () {
    // Get_Attribute_Single on class 0x8B, instance 1, attribute 0x0B: a read
    // service the pool admits, never a set.
    expect(cipWallClockUtcPath, [0x20, 0x8b, 0x24, 0x01, 0x30, 0x0b]);
    expect(cipReadRequestAllowed(0x0e, cipWallClockUtcPath), isTrue);
    expect(cipReadRequestAllowed(0x10, cipWallClockUtcPath), isFalse);
    final micros = ByteData(8)..setInt64(0, 883673372636635, Endian.little);
    expect(cipWallClockUtcMicros(CipReply(0, const [], micros.buffer.asUint8List())),
        883673372636635);
    expect(() => cipWallClockUtcMicros(CipReply(0, const [], Uint8List(4))),
        throwsFormatException);
    // L-13: a negative count since 1970 is not a wall clock.
    final negative = ByteData(8)..setInt64(0, -1, Endian.little);
    expect(
        () => cipWallClockUtcMicros(
            CipReply(0, const [], negative.buffer.asUint8List())),
        throwsFormatException);
    final epoch = ByteData(8)..setInt64(0, 0, Endian.little);
    expect(
        cipWallClockUtcMicros(CipReply(0, const [], epoch.buffer.asUint8List())),
        0);
    expect(() => cipWallClockUtcMicros(CipReply(0x08, const [], Uint8List(8))),
        throwsA(isNot(isA<FormatException>())));
  });

  test('symbolic and array path encoding is physical, bounded and unambiguous',
      () {
    expect(cipSymbolPath('Root.Row[3].Name'), [
      0x91,
      4,
      82,
      111,
      111,
      116,
      0x91,
      3,
      82,
      111,
      119,
      0,
      0x28,
      3,
      0x91,
      4,
      78,
      97,
      109,
      101
    ]);
    expect(cipSymbolPath('Row[256]').sublist(6), [0x29, 0, 0, 1]);
    for (final name in [
      'Root..Value',
      'Root[foo]',
      'Root[-1]',
      'Root[4294967296]',
      'Root/Name',
      ''
    ]) {
      expect(() => cipSymbolPath(name), throwsFormatException);
    }
  });
  test(
      'register, large Forward Open, identity, fragmented TCP and exact native reads',
      () async {
    final peer = await Peer.open()
      ..split = true;
    addTearDown(peer.close);
    final client = await peer.connect();
    addTearDown(client.close);
    expect(client.controllerSerial, 0x601fc87b);
    expect(await CipNamespace.readDint(client, 'Counter'), 42);
    expect(peer.services, [0x5b, 0x0e, 0x52]);
    await client.close();
    expect(peer.services.last, 0x4e);
  });
  test('close is shared, and reads still queued fail as closed (M-28)',
      () async {
    final peer = await Peer.open();
    addTearDown(peer.close);
    final client = await peer.connect();
    final before = peer.services.length;
    // Queue reads, then close before the queue reaches them. They used to
    // start during the Forward Close, collide with its exchange and destroy
    // the socket; a second close aborted that Forward Close as well.
    final reads = [
      for (var i = 0; i < 3; i++)
        CipNamespace.readDint(client, 'Counter')
            .then<Object?>((value) => value, onError: (Object error) => error)
    ];
    final first = client.close(), second = client.close();
    expect(identical(first, second), isTrue);
    await first;
    for (final result in await Future.wait(reads)) {
      expect(result, isA<OpcUaTransportException>());
    }
    expect(peer.services.sublist(before), [0x4e],
        reason: 'one Forward Close and no read after it');
  });
  test(
      'read transport refuses write/mode/connection services before any wire request',
      () async {
    final peer = await Peer.open();
    addTearDown(peer.close);
    final client = await peer.connect();
    addTearDown(client.close);
    final before = peer.services.length;
    for (final service in [0x4d, 0x53, 0x4e, 0x54, 0x5b, 0x01]) {
      await expectLater(client.request(service, cipSymbolPath('Command')),
          throwsFormatException);
    }
    expect(peer.services.length, before);
  });
  test(
      'serial pin and reply context, connection and sequence mismatches fail closed',
      () async {
    final wrong = await Peer.open();
    addTearDown(wrong.close);
    await expectLater(
        wrong.connect(serial: '00000001'), throwsA(isA<Exception>()));
    final badContext = await Peer.open()
      ..corrupt = 'context';
    addTearDown(badContext.close);
    await expectLater(badContext.connect(), throwsFormatException);
    for (final error in ['connection', 'sequence']) {
      final peer = await Peer.open();
      addTearDown(peer.close);
      final client = await peer.connect();
      peer.corrupt = error;
      await expectLater(
          CipNamespace.readDint(client, 'Counter'), throwsFormatException);
      await expectLater(
          CipNamespace.readDint(client, 'Counter'), throwsFormatException);
      await client.close();
    }
  });
  test(
      'deadline closes socket and queued requests cannot consume a late response',
      () async {
    final peer = await Peer.open();
    addTearDown(peer.close);
    final client =
        await peer.connect(timeout: const Duration(milliseconds: 200));
    peer.hang = true;
    final first = CipNamespace.readDint(client, 'Counter');
    final second = CipNamespace.readDint(client, 'Other');
    await Future.wait([
      expectLater(first, throwsA(isA<TimeoutException>())),
      expectLater(second, throwsA(isA<TimeoutException>()))
    ]);
    expect(peer.services.where((s) => s == 0x52).length, 1);
    await client.close();
  });
}
