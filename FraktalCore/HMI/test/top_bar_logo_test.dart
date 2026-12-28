// The panel's own top-bar logo: an ADMIN's image that replaces the Fraktal
// logo, kept with the panel's content and shipped in the customization bundle.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_opcua_client/certificate_pin.dart' show sha256Hex;

import 'package:fraktal_hmi/content/content_store.dart';
import 'package:fraktal_hmi/content/module_content_controller.dart';
import 'package:fraktal_hmi/data/sim_repository.dart';
import 'package:fraktal_hmi/localization/localization_controller.dart';
import 'package:fraktal_hmi/main.dart';
import 'package:fraktal_hmi/state/app_state.dart';
import 'package:fraktal_hmi/ui/app_theme.dart';
import 'package:fraktal_hmi/ui/fraktal_logo.dart';
import 'package:fraktal_hmi/ui/settings_dialog.dart';
import 'package:fraktal_hmi/ui/top_bar_brand.dart';

/// A valid 1x1 PNG.
final _png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=');

ModuleContentController _content([ContentStore? store]) =>
    ModuleContentController(
        store: store,
        localization: LocalizationController(
            enabledLanguages: {'en'}, activeLanguage: 'en'));

Future<AppState> _pumpApp(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1400, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final app = AppState(SimRepository());
  app.localization.configure(enabled: const ['en'], active: 'en');
  await tester.pumpWidget(FraktalHmiApp(app: app));
  await tester.pump(const Duration(seconds: 2));
  return app;
}

/// A PNG signature followed by bytes that do not decode: it passes the
/// signature check and fails only when the image is drawn.
final _corruptPng =
    Uint8List.fromList([..._png.take(16), ...List.filled(64, 7)]);

/// A store that refuses to save once [failing] is set (a full Web store, a
/// failed write).
class _FailingStore extends MemoryContentStore {
  bool failing = false;

  @override
  Future<void> save(Map<String, Object?> value) async {
    if (failing) throw StateError('store full');
    await super.save(value);
  }
}

/// Lets the real event loop run so an image decode can finish (or fail).
Future<void> _decode(WidgetTester tester) async {
  for (var round = 0; round < 4; round++) {
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 80)));
    await tester.pump();
  }
}

Future<void> _titleOverride(AppState app, String text) =>
    app.localization.importPortableOverrides({
      'schemaVersion': 1,
      'standard': {
        'en': {'std.app.title': text},
      },
      'project': <String, Object?>{},
    });

/// Logs [user] in on every root, as the screenshot driver does.
Future<void> _login(WidgetTester tester, AppState app, String user, String pin) async {
  final sim = app.repo as SimRepository;
  for (final root in app.forest) {
    expect(await sim.login(root.path, user, pin), isTrue);
  }
  await tester.pump();
}

void main() {
  group('HmiLogo', () {
    test('accepts PNG, JPEG and WebP by signature, refuses anything else', () {
      expect(HmiLogo.isSupportedImage(_png), isTrue);
      expect(HmiLogo.isSupportedImage([0xFF, 0xD8, 0xFF, 0xE0, 0, 0]), isTrue);
      expect(
          HmiLogo.isSupportedImage(
              [...ascii.encode('RIFF'), 0, 0, 0, 0, ...ascii.encode('WEBP')]),
          isTrue);
      expect(HmiLogo.isSupportedImage(ascii.encode('GIF89a')), isFalse);
      expect(HmiLogo.isSupportedImage(ascii.encode('<svg/>')), isFalse);
      expect(HmiLogo.isSupportedImage(const []), isFalse);
      final oversized = Uint8List(HmiLogo.maxImageBytes + 1)
        ..setAll(0, _png.take(8));
      expect(HmiLogo.isSupportedImage(oversized), isFalse);
    });

    test('a panel refuses a file that is not an image and keeps its logo',
        () async {
      final content = _content();
      await content.setLogo(bytes: _png, fileName: 'line3.png');
      await expectLater(
          content.setLogo(
              bytes: Uint8List.fromList(utf8.encode('not an image')),
              fileName: 'notes.png'),
          throwsFormatException);
      expect(content.logo?.imageName, 'line3.png');
    });

    test('the logo survives a restart of the panel', () async {
      final store = MemoryContentStore();
      await _content(store).setLogo(bytes: _png, fileName: 'line3.png');
      final reloaded = _content(store);
      await reloaded.load();
      expect(reloaded.logo?.imageBase64, base64Encode(_png));
      expect(reloaded.logo?.imageName, 'line3.png');
    });
  });

  group('saving the logo', () {
    test('a store that refuses the change keeps the previous logo', () async {
      final store = _FailingStore();
      final content = _content(store);
      await content.setLogo(bytes: _png, fileName: 'line3.png');
      store.failing = true;
      await expectLater(
          content.setLogo(
              bytes: Uint8List.fromList([..._png]), fileName: 'line4.png'),
          throwsStateError);
      expect(content.logo?.imageName, 'line3.png');
      await expectLater(content.clearLogo(), throwsStateError);
      expect(content.logo?.imageName, 'line3.png');
    });

    test('a long file name is cut to what an import accepts', () async {
      final content = _content();
      await content.setLogo(bytes: _png, fileName: '${'x' * 300}.png');
      expect(content.logo!.imageName.length, HmiLogo.maxNameLength);
      final target = _content();
      await target.importBundle(content.exportBundle());
      expect(target.logo!.imageName, content.logo!.imageName);
    });

    testWidgets('an upload is checked by decoding it, not just its signature',
        (tester) async {
      await tester.runAsync(() async {
        expect(await isDecodableImage(_png), isTrue);
        expect(HmiLogo.isSupportedImage(_corruptPng), isTrue);
        expect(await isDecodableImage(_corruptPng), isFalse);
      });
    });
  });

  group('the customization bundle ships the logo', () {
    test('a schema 5 export carries it once, as an asset, and imports back',
        () async {
      final source = _content();
      // A published revision requires schema 5 (as in module_content_test).
      const caps = ModuleTabCapabilities();
      const control = ModuleControlDefinition(
          id: 'input',
          kind: ModuleControlKind.textInput,
          binding: 'StationCfg/Policy',
          settings: ModuleControlSettings(variant: ModuleInputVariant.radio));
      const tab = ModuleTabDefinition(
          id: 'authored',
          title: 'Authored',
          kind: ModuleTabKind.custom,
          controls: [control]);
      await source.publishTabs('Cell', [tab], caps, author: 'admin');
      await source.publishTabs('Cell', [
        tab.copyWith(controls: [
          control.copyWith(settings: const ModuleControlSettings()),
        ]),
      ], caps, author: 'admin');
      await source.setLogo(bytes: _png, fileName: 'line3.png');

      final bundle = source.exportBundle();
      final decoded = jsonDecode(bundle) as Map;
      expect(
          decoded['schemaVersion'], ModuleContentController.kPackedSchema);
      final logo = decoded['logo'] as Map;
      expect(logo.containsKey('imageBase64'), isFalse);
      expect(logo['imageRef'], 'sha256-${sha256Hex(_png)}');
      expect((decoded['assets'] as Map)[logo['imageRef']], base64Encode(_png));

      final target = _content();
      await target.importBundle(bundle);
      expect(target.logo?.imageBase64, base64Encode(_png));
      expect(target.logo?.imageName, 'line3.png');
    });

    test('export carries it and import restores it on another panel',
        () async {
      final source = _content();
      await source.setLogo(bytes: _png, fileName: 'line3.png');
      final bundle = source.exportBundle();
      expect((jsonDecode(bundle) as Map)['logo'], isNotNull);

      final target = _content();
      await target.importBundle(bundle);
      expect(target.logo?.imageBase64, base64Encode(_png));
      expect(target.logo?.imageName, 'line3.png');
    });

    test('a schema 5 bundle carries it once, as an asset reference',
        () async {
      final id = 'sha256-${sha256Hex(_png)}';
      final bundle = jsonEncode({
        'schemaVersion': ModuleContentController.kPackedSchema,
        'bundleType': 'fraktal-hmi-customization',
        'documents': [],
        'policies': {},
        'layouts': {},
        'layoutRevisions': {},
        'localization': {'schemaVersion': 1, 'standard': {}, 'project': {}},
        'logo': {'imageRef': id, 'imageName': 'line3.png'},
        'assets': {id: base64Encode(_png)},
      });
      final target = _content();
      await target.importBundle(bundle);
      expect(target.logo?.imageBase64, base64Encode(_png));
    });

    test('a bundle without a logo leaves the panel\'s own', () async {
      final target = _content();
      await target.setLogo(bytes: _png, fileName: 'line3.png');
      await target.importBundle(_content().exportBundle());
      expect(target.logo?.imageName, 'line3.png');
    });

    test('a removed logo is not exported', () async {
      final content = _content();
      await content.setLogo(bytes: _png, fileName: 'line3.png');
      await content.clearLogo();
      expect(content.logo, isNull);
      expect((jsonDecode(content.exportBundle()) as Map).containsKey('logo'),
          isFalse);
    });

    test('a bundle whose logo is not an image changes nothing', () async {
      final source = _content();
      await source.setLogo(bytes: _png, fileName: 'line3.png');
      final bundle = jsonDecode(source.exportBundle()) as Map<String, Object?>;
      bundle['logo'] = {
        'imageBase64': base64Encode(utf8.encode('<svg/>')),
        'imageName': 'logo.svg',
      };
      final target = _content();
      await expectLater(
          target.importBundle(jsonEncode(bundle)), throwsFormatException);
      expect(target.logo, isNull);
    });
  });

  group('top bar', () {
    testWidgets('the panel\'s logo replaces the Fraktal logo, labelled with '
        'the app title', (tester) async {
      final semantics = tester.ensureSemantics();
      final app = await _pumpApp(tester);
      await tester.runAsync(
          () => app.content.setLogo(bytes: _png, fileName: 'line3.png'));
      await tester.pump();
      final title = find.byKey(const Key('shell-title'));
      expect(
          find.descendant(
              of: title, matching: find.byKey(const Key('site-logo-image'))),
          findsOneWidget);
      expect(find.byType(FraktalLogo), findsNothing);
      expect(find.bySemanticsLabel('Fraktal HMI'), findsOneWidget);
      expect(tester.getSemantics(find.bySemanticsLabel('Fraktal HMI')),
          isSemantics(isImage: true));

      await tester.runAsync(app.content.clearLogo);
      await tester.pump();
      expect(find.descendant(of: title, matching: find.byType(FraktalLogo)),
          findsOneWidget);
      semantics.dispose();
      app.dispose();
    });

    testWidgets('the logo image wins over a site title, which labels it',
        (tester) async {
      final semantics = tester.ensureSemantics();
      final app = await _pumpApp(tester);
      await tester.runAsync(() async {
        await app.localization.importPortableOverrides({
          'schemaVersion': 1,
          'standard': {
            'en': {'std.app.title': 'Press line 3'},
          },
          'project': <String, Object?>{},
        });
        await app.content.setLogo(bytes: _png, fileName: 'line3.png');
      });
      await tester.pump();
      expect(find.byKey(const Key('site-logo-image')), findsOneWidget);
      expect(find.bySemanticsLabel('Press line 3'), findsOneWidget);
      semantics.dispose();
      app.dispose();
    });
  });

  group('top bar fallbacks', () {
    testWidgets('a logo that does not decode falls back to the site title, '
        'labelled once', (tester) async {
      final semantics = tester.ensureSemantics();
      final app = await _pumpApp(tester);
      await tester.runAsync(() async {
        await _titleOverride(app, 'Press line 3');
        await app.content.setLogo(bytes: _corruptPng, fileName: 'broken.png');
      });
      await _decode(tester);
      final title = find.byKey(const Key('shell-title'));
      expect(find.descendant(of: title, matching: find.text('Press line 3')),
          findsOneWidget);
      expect(find.bySemanticsLabel('Press line 3'), findsOneWidget);
      // The fallback title is read as text, not as an image.
      expect(tester.getSemantics(find.bySemanticsLabel('Press line 3')),
          isSemantics(isImage: false));
      expect(tester.takeException(), isNull);
      semantics.dispose();
      app.dispose();
    });

    testWidgets('without a site title it falls back to the Fraktal logo, '
        'labelled once', (tester) async {
      final semantics = tester.ensureSemantics();
      final app = await _pumpApp(tester);
      await tester.runAsync(() =>
          app.content.setLogo(bytes: _corruptPng, fileName: 'broken.png'));
      await _decode(tester);
      final title = find.byKey(const Key('shell-title'));
      expect(find.descendant(of: title, matching: find.byType(FraktalLogo)),
          findsOneWidget);
      expect(find.bySemanticsLabel('Fraktal HMI'), findsOneWidget);
      semantics.dispose();
      app.dispose();
    });

    testWidgets('a blank site title keeps the Fraktal logo', (tester) async {
      final semantics = tester.ensureSemantics();
      final app = await _pumpApp(tester);
      await tester.runAsync(() => _titleOverride(app, '   '));
      await tester.pump();
      final title = find.byKey(const Key('shell-title'));
      expect(find.descendant(of: title, matching: find.byType(FraktalLogo)),
          findsOneWidget);
      expect(find.bySemanticsLabel('Fraktal'), findsOneWidget);
      semantics.dispose();
      app.dispose();
    });
  });

  group('narrow screens', () {
    for (final scale in ControlScale.values) {
      testWidgets(
          'the logo and its setting fit a 390 px screen (${scale.name})',
          (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final app = AppState(SimRepository());
        app.localization.configure(enabled: const ['en'], active: 'en');
        app.controlScale = scale;
        await tester.pumpWidget(FraktalHmiApp(app: app));
        await tester.pump(const Duration(seconds: 2));
        await _login(tester, app, 'admin1', '2468');
        await tester.runAsync(
            () => app.content.setLogo(bytes: _png, fileName: 'line3.png'));
        await _decode(tester);
        expect(tester.takeException(), isNull);
        expect(tester.getRect(find.byKey(const Key('site-logo-image'))).right,
            lessThanOrEqualTo(390));

        unawaited(showSettingsDialog(
            tester.element(find.byKey(const Key('shell-title'))), app));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.byKey(const Key('edit-top-bar-logo')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        // The text keeps its width: the actions sit under it, not beside it.
        expect(tester.getSize(find.text('Top bar logo')).width,
            greaterThan(80));
        expect(
            tester.getRect(find.byKey(const Key('top-bar-logo-remove'))).right,
            lessThanOrEqualTo(390));
        app.dispose();
      });
    }
  });

  group('settings', () {
    testWidgets('an administrator sees the logo setting and can remove it',
        (tester) async {
      final app = await _pumpApp(tester);
      await _login(tester, app, 'admin1', '2468');
      await tester.runAsync(
          () => app.content.setLogo(bytes: _png, fileName: 'line3.png'));
      await tester.tap(find.byKey(const Key('settings')));
      await tester.pumpAndSettle();
      final setting = find.byKey(const Key('edit-top-bar-logo'));
      await tester.ensureVisible(setting);
      expect(find.byKey(const Key('top-bar-logo-choose')), findsOneWidget);
      await tester.tap(find.byKey(const Key('top-bar-logo-remove')));
      await tester.pump();
      expect(app.content.logo, isNull);
      expect(find.byKey(const Key('top-bar-logo-remove')), findsNothing);
      app.dispose();
    });

    testWidgets('an operator does not', (tester) async {
      final app = await _pumpApp(tester);
      await _login(tester, app, 'op1', '1111');
      await tester.tap(find.byKey(const Key('settings')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('edit-top-bar-logo')), findsNothing);
      app.dispose();
    });
  });
}
