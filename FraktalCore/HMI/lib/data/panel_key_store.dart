library;

import 'panel_key_store_base.dart';
import 'panel_key_store_stub.dart'
    if (dart.library.io) 'panel_key_store_io.dart' as platform;

export 'panel_key_store_base.dart';

PanelKeyStore createPanelKeyStore() => platform.createPanelKeyStore();
