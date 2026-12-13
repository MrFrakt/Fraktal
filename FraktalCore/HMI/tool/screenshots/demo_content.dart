/// The integrated demo's authored content for the screenshot tool. The content
/// itself ships with the app (lib/data/sim_demo_content.dart), which publishes
/// it on a panel's first start on the simulator; captures publish the same
/// content, so a screenshot shows what a visitor sees.
library;

import 'package:fraktal_hmi/data/sim_demo_content.dart';

import 'hmi_driver.dart';

export 'package:fraktal_hmi/data/sim_demo_content.dart' show paintStationPicture;

/// Publishes the demo's authored content into [driver]'s panel, as ADMIN.
Future<void> seedDemoContent(HmiDriver driver) async {
  // Painting needs the real event loop, not the test's fake clock.
  late final picture;
  await driver.tester.runAsync(() async => picture = await paintStationPicture());
  await publishSimDemoContent(driver.content, picture);
  await driver.settle();
}
