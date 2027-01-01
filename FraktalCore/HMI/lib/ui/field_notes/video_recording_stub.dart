/// Native panels: the platform camera writes H.264 MP4.
library;

bool get canRecordMp4 => true;

Future<void> startMp4Recording(Future<void> Function() start) => start();
