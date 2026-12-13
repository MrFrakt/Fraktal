library;

import 'media_store_base.dart';

MediaStore createMediaStore(
        {int quotaBytes = MediaLimits.defaultQuotaBytes}) =>
    MemoryMediaStore(quotaBytes: quotaBytes);
