import 'dart:io';

import 'package:fraktal_gateway/src/cluster_blobs.dart';
import 'package:test/test.dart';

/// A folder that was there when asked and gone when read.
class _Vanished implements Directory {
  @override
  String get path => '${Directory.systemTemp.path}/fraktal-vanished';
  @override
  Future<bool> exists() async => true;
  @override
  Stream<FileSystemEntity> list(
          {bool recursive = false, bool followLinks = true}) =>
      Stream.error(FileSystemException('Directory listing failed', path));
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      super.noSuchMethod(invocation);
}

void main() {
  // The heartbeat does not await its clean-up: an error thrown here would be
  // unhandled and end the gateway.
  test('a clean-up survives a media folder that goes while it is read',
      () async {
    await ClusterBlobs(_Vanished()).collect(const {});
  });
}
