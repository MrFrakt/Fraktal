import 'dart:async';

import 'package:flutter/widgets.dart';
import 'data/connection_settings_store.dart';
import 'data/repository_factory.dart';
import 'content/content_store.dart';
import 'content/hmi_data_dir.dart';
import 'content/module_content_controller.dart';
import 'diagnostics/hmi_log.dart';
import 'localization/catalog_store.dart';
import 'localization/localization_controller.dart';
import 'state/field_notes_controller.dart';
import 'ui/field_notes/capture_scratch.dart';
import 'ui/connection_bootstrap.dart';

export 'ui/fraktal_hmi_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Android/iOS take their data folder from the platform; every store below
  // reads it synchronously. Desktop and Web return at once.
  await resolveHmiDataDirectories();
  installHmiDiagnostics();
  // Cluster spec §6.5: camera scratch files a crash left behind.
  unawaited(deleteLeftoverCaptureScratch());
  final localization = LocalizationController(store: createCatalogStore());
  runApp(ConnectionBootstrap(
    store: createConnectionSettingsStore(),
    repositoryFactory: createRepository,
    localization: localization,
    content: ModuleContentController(
      store: createContentStore(),
      localization: localization,
    ),
    notes: FieldNotesController.platform(),
  ));
}
