library;

import 'content_store_base.dart';
import 'content_store_stub.dart'
    if (dart.library.io) 'content_store_io.dart'
    if (dart.library.js_interop) 'content_store_web.dart' as platform;

export 'content_store_base.dart';

ContentStore createContentStore() => platform.createContentStore();

/// The separate field-notes store (HMI cluster spec §6.7).
ContentStore createFieldNotesStore() => platform.createFieldNotesStore();

/// Where this panel is in the history the cluster's panels share (§5.2).
ContentStore createClusterContentStore() =>
    platform.createClusterContentStore();
