library;

import 'content_store_base.dart';

ContentStore createContentStore() => MemoryContentStore();

ContentStore createFieldNotesStore() => MemoryContentStore();

ContentStore createClusterContentStore() => MemoryContentStore();
