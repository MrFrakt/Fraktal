library;

import 'media_store_base.dart';
import 'media_store_stub.dart'
    if (dart.library.io) 'media_store_io.dart'
    if (dart.library.js_interop) 'media_store_web.dart' as platform;

export 'media_store_base.dart';

/// The panel's media store (HMI cluster spec §6.4). Native panels keep a
/// folder in the machine-local HMI data folder; Web keeps an IndexedDB
/// database and asks the browser for persistent storage
/// ([MediaStore.isPersistent] says whether it was granted).
MediaStore createMediaStore(
        {int quotaBytes = MediaLimits.defaultQuotaBytes}) =>
    platform.createMediaStore(quotaBytes: quotaBytes);
