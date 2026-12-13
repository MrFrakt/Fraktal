/// Platform-neutral entry to the native data folders (see hmi_data_dir_io.dart).
library;

import 'hmi_data_dir_stub.dart' if (dart.library.io) 'hmi_data_dir_io.dart'
    as platform;

/// Resolves the mobile app folder before any store is created; a no-op on
/// desktop and Web.
Future<void> resolveHmiDataDirectories() =>
    platform.resolveHmiDataDirectories();
