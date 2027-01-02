library;

import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:fraktal_cluster/src/content_history.dart'
    show contentMediaOf, kContentRefPrefix;
import 'package:fraktal_opcua_client/certificate_pin.dart' show sha256Hex;
import '../diagnostics/hmi_log.dart';
import '../domain/types.dart';
import '../localization/localization_controller.dart';
import 'bundle_merge.dart';
import 'canonical_json.dart';
import 'content_store.dart';
import 'ids.dart';
import 'module_image_codec.dart';
import 'module_layout.dart';
import 'write_queue.dart';

export 'module_layout.dart';

part 'module_content_cluster.dart';

enum ModuleSection {
  information,
  operations,
  diagnostics,
  configuration,
  documentation,
  history,
}

bool _isPdf(List<int> bytes) =>
    bytes.length >= 5 &&
    bytes[0] == 0x25 &&
    bytes[1] == 0x50 &&
    bytes[2] == 0x44 &&
    bytes[3] == 0x46 &&
    bytes[4] == 0x2d;

class ModuleDocument {
  final String id;
  final String modulePath;
  final String fileName;
  final String titleKey;
  final String titleDefault;
  final Uint8List bytes;
  final DateTime uploadedAt;
  final String uploadedBy;

  const ModuleDocument({
    required this.id,
    required this.modulePath,
    required this.fileName,
    required this.titleKey,
    required this.titleDefault,
    required this.bytes,
    required this.uploadedAt,
    required this.uploadedBy,
  });

  ModuleDocument copyWith({String? modulePath}) => ModuleDocument(
        id: id,
        modulePath: modulePath ?? this.modulePath,
        fileName: fileName,
        titleKey: titleKey,
        titleDefault: titleDefault,
        bytes: bytes,
        uploadedAt: uploadedAt,
        uploadedBy: uploadedBy,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'modulePath': modulePath,
        'fileName': fileName,
        'titleKey': titleKey,
        'titleDefault': titleDefault,
        'bytes': base64Encode(bytes),
        'uploadedAt': uploadedAt.toIso8601String(),
        'uploadedBy': uploadedBy,
      };

  static ModuleDocument? fromJson(Object? source) {
    if (source is! Map) return null;
    try {
      final titleKey = source['titleKey'];
      final encoded = source['bytes'];
      if (titleKey is! String ||
          !titleKey.startsWith('project.') ||
          encoded is! String ||
          encoded.length > (ModuleContentController.maxPdfBytes * 4 / 3).ceil() + 16) {
        return null;
      }
      final bytes = base64Decode(encoded);
      if (bytes.length > ModuleContentController.maxPdfBytes || !_isPdf(bytes)) {
        return null;
      }
      return ModuleDocument(
        id: source['id'] as String,
        modulePath: source['modulePath'] as String,
        fileName: source['fileName'] as String,
        titleKey: titleKey,
        titleDefault:
            source['titleDefault'] as String? ?? source['fileName'] as String,
        bytes: bytes,
        uploadedAt: DateTime.parse(source['uploadedAt'] as String),
        uploadedBy: source['uploadedBy'] as String,
      );
    } on Object {
      return null;
    }
  }
}

/// The panel's own logo: an ADMIN's image that takes the Fraktal logo's place
/// in the top bar, carried in the customization bundle like the other images.
/// It sits in a toolbar, so it is a small raster: PNG, JPEG or WebP, at most
/// [maxImageBytes].
class HmiLogo {
  static const maxImageBytes = 1024 * 1024;
  static const maxNameLength = 255;

  final String imageBase64;
  final String imageName;

  const HmiLogo({required this.imageBase64, this.imageName = ''});

  Map<String, Object?> toJson() =>
      {'imageBase64': imageBase64, 'imageName': imageName};

  /// Null for anything but a bounded PNG, JPEG or WebP image.
  static HmiLogo? fromJson(Object? source) {
    if (source is! Map) return null;
    final image = source['imageBase64'];
    if (image is! String ||
        image.isEmpty ||
        image.length > (maxImageBytes * 4 / 3).ceil() + 16) {
      return null;
    }
    final List<int> bytes;
    try {
      bytes = base64Decode(image);
    } on FormatException {
      return null;
    }
    if (!isSupportedImage(bytes)) return null;
    final name = source['imageName'];
    return HmiLogo(
        imageBase64: image,
        imageName:
            name is String && name.length <= maxNameLength ? name : '');
  }

  /// A PNG, JPEG or WebP image by its signature, within [maxImageBytes]. The
  /// extension a file was picked by proves nothing.
  static bool isSupportedImage(List<int> bytes) {
    if (bytes.isEmpty || bytes.length > maxImageBytes) return false;
    bool at(int offset, List<int> signature) {
      if (bytes.length < offset + signature.length) return false;
      for (var i = 0; i < signature.length; i++) {
        if (bytes[offset + i] != signature[i]) return false;
      }
      return true;
    }

    return at(0, const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) ||
        at(0, const [0xFF, 0xD8, 0xFF]) ||
        (at(0, const [0x52, 0x49, 0x46, 0x46]) &&
            at(8, const [0x57, 0x45, 0x42, 0x50]));
  }
}

class CustomizationImportReport {
  final List<String> exactPaths;
  final Map<String, String> remappedPaths;
  final List<String> deferredPaths;

  const CustomizationImportReport({
    this.exactPaths = const [],
    this.remappedPaths = const {},
    this.deferredPaths = const [],
  });
}

class ModuleLayoutRevision {
  final String id;
  final DateTime createdAt;
  final String author;
  final String comment;
  final List<ModuleTabDefinition> tabs;

  const ModuleLayoutRevision({
    required this.id,
    required this.createdAt,
    required this.author,
    required this.comment,
    required this.tabs,
  });

  Map<String, Object?> toJson() => {
        'id': id,
        'createdAt': createdAt.toUtc().toIso8601String(),
        'author': author,
        'comment': comment,
        'tabs': [for (final tab in tabs) tab.toJson()],
      };

  static ModuleLayoutRevision? fromJson(Object? source) {
    if (source is! Map || source['tabs'] is! List) return null;
    try {
      final tabs = <ModuleTabDefinition>[];
      for (final item in source['tabs'] as List) {
        final tab = ModuleTabDefinition.fromJson(item);
        if (tab == null) return null;
        tabs.add(tab);
      }
      if (tabs.isEmpty || tabs.length > 32) return null;
      return ModuleLayoutRevision(
        id: source['id'] as String,
        createdAt: DateTime.parse(source['createdAt'] as String).toUtc(),
        author: source['author'] as String? ?? '',
        comment: source['comment'] as String? ?? '',
        tabs: List.unmodifiable(tabs),
      );
    } on Object {
      return null;
    }
  }
}

/// The first failing location in a portable layout (RFC 6901).
class LayoutParseTrace {
  final String path;
  const LayoutParseTrace([this.path = '']);

  LayoutParseTrace at(Object key) => LayoutParseTrace(
      "$path/${key.toString().replaceAll('~', '~0').replaceAll('/', '~1')}");

  Never fail(String message) => throw FormatException('$path: $message');
}

class ModuleContentController extends ChangeNotifier {
  /// Customization schema 6 (cluster spec §6.2, §5.2): the note levels, and
  /// the reserved push envelope fields so Release 2 needs no second bump.
  /// Readers keep accepting 1–5; a writer stamps the lowest schema that
  /// carries what it holds.
  static const kHmiContentSchema = 6;

  /// The first schema that carries the note levels. Fixed, unlike
  /// [kHmiContentSchema], so a later schema still reads an omitted policy as
  /// the default levels.
  static const kNotePolicySchema = 6;

  /// Schema 5: images packed into a shared asset table, authored cards,
  /// control settings.
  static const kPackedSchema = 5;

  /// Default minimum level for adding a fault or guidance note (§6.2).
  static const AccessLevel defaultNoteLevel = AccessLevel.technician;

  /// Push envelope fields (cluster spec §5.2): identity, not content. A
  /// schema 6 reader accepts and ignores them until Release 2 fills them.
  static const reservedEnvelopeKeys = {
    'contentHash',
    'parentHashes',
    'panelId',
    'publishSeq',
    'ancestors',
    'tombstones',
  };
  static const maxAssets = 256;
  static const maxAssetBytes = 48 * 1024 * 1024;
  static const maxPdfBytes = 20 * 1024 * 1024;
  static const maxImportBytes = 64 * 1024 * 1024;
  static const maxLayoutRevisions = 20;
  final ContentStore store;
  /// Store writes, in call order: each carries the whole state as it was
  /// when it was asked for, so the last one to land is the newest state.
  final WriteQueue _writes = WriteQueue();

  final LocalizationController localization;
  final Map<String, List<ModuleDocument>> _documents = {};
  final Map<String, Map<ModuleSection, AccessLevel>> _policies = {};
  final Map<String, List<ModuleTabDefinition>> _layouts = {};

  /// Station tile profiles by scope (a root Unit path or a type scope).
  final Map<String, ModuleTileProfile> _tiles = {};
  final Map<String, List<ModuleLayoutRevision>> _revisions = {};
  HmiLogo? _logo;

  /// Hashes already taken, so asking again costs nothing: by image, and by
  /// document id (a document never changes under its id).
  final Map<String, String> _shaOfImage = {};
  final Map<String, String> _shaOfDocument = {};

  /// The demo content items this panel was offered already (see
  /// [demoPending]). Kept in this panel's store only, never in a bundle.
  final Set<String> _demoSeeded = {};
  AccessLevel _faultNotesLevel = defaultNoteLevel;
  AccessLevel _guidanceNotesLevel = defaultNoteLevel;

  ModuleContentController({
    ContentStore? store,
    required this.localization,
  }) : store = store ?? MemoryContentStore();

  // Queued with every commit: a load never interleaves with a save, so a
  // failed save cannot roll back over state this load just read.
  Future<void> load() => _writes.run(() => withModuleImageDecodeCache(() async {
    final data = _unpackImages(await store.load());
    _documents.clear();
    _policies.clear();
    _layouts.clear();
    _revisions.clear();
    _tiles.clear();
    _logo = HmiLogo.fromJson(data['logo']);
    _demoSeeded.clear();
    final seeded = data['demoSeeded'];
    // An early build stored `true` before publishing anything, so a failed
    // publish left nothing behind it: read only the per-item list.
    if (seeded is List) _demoSeeded.addAll(seeded.whereType<String>());
    final storedPolicy = _readNotePolicy(data['notePolicy']);
    _faultNotesLevel = storedPolicy?.$1 ?? defaultNoteLevel;
    _guidanceNotesLevel = storedPolicy?.$2 ?? defaultNoteLevel;
    final tiles = data['tiles'];
    if (tiles is Map) {
      for (final entry in tiles.entries) {
        final profile = ModuleTileProfile.fromJson(entry.value);
        if (entry.key is String && profile != null && !profile.isEmpty) {
          _tiles[entry.key as String] = profile;
        }
      }
    }
    final docs = data['documents'];
    if (docs is List) {
      for (final source in docs) {
        final document = ModuleDocument.fromJson(source);
        if (document == null) continue;
        localization.registerProjectDefault(
            document.titleKey, document.titleDefault);
        _documents.putIfAbsent(document.modulePath, () => []).add(document);
      }
    }
    final policies = data['policies'];
    if (policies is Map) {
      for (final module in policies.entries) {
        if (module.key is! String || module.value is! Map) continue;
        final sectionPolicy = <ModuleSection, AccessLevel>{};
        for (final item in (module.value as Map).entries) {
          final section = ModuleSection.values
              .where((value) => value.name == item.key)
              .firstOrNull;
          final level = AccessLevel.values
              .where((value) => value.name == item.value)
              .firstOrNull;
          if (section != null && level != null) sectionPolicy[section] = level;
        }
        _policies[module.key as String] = sectionPolicy;
      }
    }
    final layouts = data['layouts'];
    if (layouts is Map) {
      for (final module in layouts.entries) {
        if (module.key is! String || module.value is! List) continue;
        final tabs = <ModuleTabDefinition>[];
        for (final source in module.value as List) {
          final tab = ModuleTabDefinition.fromJson(source);
          if (tab != null) tabs.add(tab);
        }
        if (tabs.isNotEmpty) _layouts[module.key as String] = tabs;
      }
    }
    final revisions = data['layoutRevisions'];
    if (revisions is Map) {
      for (final module in revisions.entries) {
        if (module.key is! String || module.value is! List) continue;
        final parsed = <ModuleLayoutRevision>[];
        for (final source
            in (module.value as List).take(maxLayoutRevisions)) {
          final revision = ModuleLayoutRevision.fromJson(source);
          if (revision != null) parsed.add(revision);
        }
        parsed.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        if (parsed.isNotEmpty) {
          _revisions[module.key as String] =
              parsed.take(maxLayoutRevisions).toList();
        }
      }
    }
  }));

  /// The panel's own top-bar logo, or null for the Fraktal logo.
  HmiLogo? get logo => _logo;

  Future<void> setLogo({
    required Uint8List bytes,
    required String fileName,
  }) async {
    if (!HmiLogo.isSupportedImage(bytes)) {
      throw const FormatException('Not a PNG, JPEG or WebP image of at most 1 MiB');
    }
    await _replaceLogo(HmiLogo(
        imageBase64: base64Encode(bytes),
        imageName: fileName.length <= HmiLogo.maxNameLength
            ? fileName
            : fileName.substring(0, HmiLogo.maxNameLength)));
  }

  Future<void> clearLogo() async {
    if (_logo != null) await _replaceLogo(null);
  }

  /// The logo the panel shows is the one it stored: when the store refuses
  /// the change (a full Web store, a failed write), the previous logo stays.
  Future<void> _replaceLogo(HmiLogo? logo) => _commit(() => _logo = logo);

  /// Minimum level to add a fault note (§6.2), the same on every panel of
  /// the cluster because it travels in the bundle (Q6).
  AccessLevel get faultNotesLevel => _faultNotesLevel;

  /// Minimum level to add a guidance step note (§7).
  AccessLevel get guidanceNotesLevel => _guidanceNotesLevel;

  bool get _notePolicyIsDefault =>
      _faultNotesLevel == defaultNoteLevel &&
      _guidanceNotesLevel == defaultNoteLevel;

  Future<void> setNoteLevels(
      {AccessLevel? faultNotes, AccessLevel? guidanceNotes}) async {
    // A note always has a logged-in author (cluster spec §5.3).
    if (faultNotes == AccessLevel.none || guidanceNotes == AccessLevel.none) {
      throw ArgumentError('a note level needs a logged-in user');
    }
    final nextFault = faultNotes ?? _faultNotesLevel;
    final nextGuidance = guidanceNotes ?? _guidanceNotesLevel;
    if ((_faultNotesLevel, _guidanceNotesLevel) == (nextFault, nextGuidance)) {
      return;
    }
    return _commit(() {
      _faultNotesLevel = nextFault;
      _guidanceNotesLevel = nextGuidance;
    });
  }

  /// Null when absent; throws [FormatException] for a malformed policy.
  static (AccessLevel, AccessLevel)? _readNotePolicy(Object? raw,
      {bool strict = false}) {
    if (raw == null) return null;
    // `none` is refused: a note always has a logged-in author (§5.3), and
    // the settings list cannot show it.
    AccessLevel? level(Object? name) => AccessLevel.values
        .where((l) => l != AccessLevel.none && l.name == name)
        .firstOrNull;
    if (raw is Map) {
      final fault = raw['faultNotes'] == null
          ? defaultNoteLevel
          : level(raw['faultNotes']);
      final guidance = raw['guidanceNotes'] == null
          ? defaultNoteLevel
          : level(raw['guidanceNotes']);
      if (fault != null && guidance != null) return (fault, guidance);
    }
    if (strict) {
      const LayoutParseTrace('/notePolicy').fail('Invalid note policy');
    }
    return null;
  }

  List<ModuleDocument> documentsFor(String modulePath) =>
      List.unmodifiable(_documents[modulePath] ?? const []);

  AccessLevel requiredLevel(String modulePath, ModuleSection section) =>
      _policies[modulePath]?[section] ?? _defaultLevel(section);

  bool permits(String modulePath, ModuleSection section, AccessLevel current) =>
      current.index >= requiredLevel(modulePath, section).index;

  Future<void> setRequiredLevel(
          String modulePath, ModuleSection section, AccessLevel level) =>
      _commit(() =>
          _policies.putIfAbsent(modulePath, () => {})[section] = level);

  /// The layout scope shared by every module publishing [typeKey]
  /// (LOCALIZATION §7.1). `:` cannot occur in a module path, so a type scope
  /// can never collide with one.
  static String typeScope(String typeKey) => 'type:$typeKey';

  static bool isTypeScope(String scope) => scope.startsWith('type:');

  /// A layout scope: a module path, or a [typeScope]. A module's own layout
  /// (the override) replaces its type's WHOLE - never merged, because a
  /// half-inherited layout is not reviewable - and the type's layout replaces
  /// the defaults. So twenty identical clamps need one layout, not twenty.
  List<ModuleTabDefinition> tabsFor(
    String scope,
    ModuleTabCapabilities capabilities, {
    String typeKey = '',
  }) {
    final defaults = ModuleTabDefinition.defaults(capabilities);
    final configured = _layouts[scope] ??
        (typeKey.isEmpty ? null : _layouts[typeScope(typeKey)]);
    if (configured == null) return List.unmodifiable(defaultFirst(defaults));

    // The stored order is the administrator's (tabs are dragged into it); a
    // built-in tab the layout predates is appended rather than dropped. Stored
    // specialized/custom tabs are kept even if the current snapshot is
    // temporarily missing that capability: their access policy and content
    // must not disappear during a device reconnect.
    final stored = {for (final tab in configured) tab.id};
    final merged = <ModuleTabDefinition>[
      ...configured,
      for (final tab in defaults)
        if (!stored.contains(tab.id)) tab,
    ];
    return List.unmodifiable(defaultFirst(merged));
  }

  /// The default tab leads, whatever order the rest are in; without one the
  /// order is kept as it is.
  static List<ModuleTabDefinition> defaultFirst(List<ModuleTabDefinition> tabs) {
    final index = tabs.indexWhere((tab) => tab.isDefault);
    if (index <= 0) return tabs;
    return [tabs[index], ...tabs.take(index), ...tabs.skip(index + 1)];
  }

  Future<void> setTabs(
      String modulePath, List<ModuleTabDefinition> tabs) async {
    _validateTabs(tabs);
    return _commit(() => _layouts[modulePath] = List.unmodifiable(tabs));
  }

  /// A station's tile profile: its own, else its type's (§7.5 slot contents
  /// are type-authored), else none - the built-in tile.
  ModuleTileProfile? tileFor(String rootPath, {String typeKey = ''}) =>
      _tiles[rootPath] ??
      (typeKey.isEmpty ? null : _tiles[typeScope(typeKey)]);

  /// Publishes [profile] for [scope]; an empty one removes it.
  Future<void> publishTile(String scope, ModuleTileProfile profile) async {
    if (!profile.isValid) {
      throw const FormatException('std.module.editor.tileInvalid');
    }
    return _commit(() {
      if (profile.isEmpty) {
        _tiles.remove(scope);
      } else {
        _tiles[scope] = profile;
      }
    });
  }

  /// Whether [scope] carries a layout of its own (for a module: an override).
  bool hasLayout(String scope) => _layouts.containsKey(scope);

  /// Drops [scope]'s own layout, so a module falls back to its type's. The
  /// dropped layout is kept as a revision, so this is as undoable as a publish.
  Future<void> clearLayout(
    String scope,
    ModuleTabCapabilities capabilities, {
    required String author,
  }) async {
    final current = _layouts[scope];
    if (current == null) return;
    return _commit(() {
      _recordRevision(scope, current,
          author: author, comment: 'Before using the type layout');
      _layouts.remove(scope);
    });
  }

  List<ModuleLayoutRevision> revisionsFor(String modulePath) =>
      List.unmodifiable(_revisions[modulePath] ?? const []);

  Future<void> publishTabs(
    String modulePath,
    List<ModuleTabDefinition> tabs,
    ModuleTabCapabilities capabilities, {
    required String author,
    String comment = '',
    String typeKey = '',
  }) async {
    hmiTimedSync('publish $modulePath: validate', () => _validateTabs(tabs));
    // What the module SHOWED before - its type's layout, when this is the
    // first override - not the defaults.
    final shown = tabsFor(modulePath, capabilities, typeKey: typeKey);
    await hmiTimed(
      'publish $modulePath: persist',
      () => _commit(() {
        _recordRevision(
          modulePath,
          shown,
          author: author,
          comment: comment.trim().isEmpty
              ? 'Before published layout change'
              : 'Before: ${comment.trim()}',
        );
        _layouts[modulePath] = List.unmodifiable(tabs);
      }),
    );
  }

  Future<void> restoreRevision(
    String modulePath,
    String revisionId,
    ModuleTabCapabilities capabilities, {
    required String author,
  }) async {
    final revision = (_revisions[modulePath] ?? const [])
        .where((item) => item.id == revisionId)
        .firstOrNull;
    if (revision == null) {
      throw const FormatException('Unknown module layout revision');
    }
    final shown = tabsFor(modulePath, capabilities);
    return _commit(() {
      _recordRevision(
        modulePath,
        shown,
        author: author,
        comment: 'Before restoring revision ${revision.id}',
      );
      _layouts[modulePath] = List.unmodifiable(revision.tabs);
    });
  }

  void _recordRevision(
    String modulePath,
    List<ModuleTabDefinition> tabs, {
    required String author,
    required String comment,
  }) {
    final revisions = _revisions.putIfAbsent(modulePath, () => []);
    revisions.insert(
      0,
      ModuleLayoutRevision(
        id: newUuidV4(),
        createdAt: DateTime.now().toUtc(),
        author: author,
        comment: comment,
        tabs: List.unmodifiable(tabs),
      ),
    );
    if (revisions.length > maxLayoutRevisions) {
      revisions.removeRange(maxLayoutRevisions, revisions.length);
    }
  }

  static void _validateTabs(List<ModuleTabDefinition> tabs) {
    if (tabs.isEmpty || tabs.length > 32) {
      throw const FormatException('Invalid module tab count');
    }
    final ids = <String>{};
    if (tabs.where((tab) => tab.isDefault).length > 1) {
      throw const FormatException('std.module.editor.oneDefaultTab');
    }
    for (final tab in tabs) {
      if (tab.columns < 0 ||
          tab.columns > ModuleTabDefinition.maxColumns ||
          tab.cards.length > ModuleTabDefinition.maxCards) {
        throw const FormatException('Invalid module card layout');
      }
      if (!ids.add(tab.id) || tab.controls.length > ModuleTabDefinition.maxControls) {
        throw const FormatException('Invalid or duplicate module tab');
      }
      final invalidComposition = tab.invalidComposition;
      if (invalidComposition != null) {
        final location = const LayoutParseTrace().at(tab.id);
        LayoutParseTrace('${location.path}$invalidComposition')
            .fail('Invalid control group or authored card');
      }
      for (final control in tab.controls) {
        final invalidSetting = control.invalidSetting;
        if (invalidSetting != null) {
          final location = const LayoutParseTrace().at(tab.id).at(control.id);
          LayoutParseTrace('${location.path}$invalidSetting')
              .fail('Invalid control setting');
        }
        if (!control.bindingsAreValid) {
          throw const FormatException('Invalid module control bindings');
        }
      }
      // §7.4: an operating view is a primary production display; imagery is
      // refused there, so a picture view has to say it is a maintenance one.
      if (tab.viewClass == ModuleViewClass.operating && tab.hasImagery) {
        throw const FormatException('std.module.editor.operatingNoImagery');
      }
      // §7.3: the read budget is refused at publish.
      if (tab.boundReads > tab.effectiveReadBudget) {
        throw const FormatException('std.module.editor.overBudget');
      }
    }
  }

  Future<void> upsertTab(
    String modulePath,
    ModuleTabDefinition tab,
    ModuleTabCapabilities capabilities,
  ) async {
    final tabs = tabsFor(modulePath, capabilities).toList();
    final index = tabs.indexWhere((item) => item.id == tab.id);
    if (index < 0) {
      tabs.add(tab);
    } else {
      tabs[index] = tab;
    }
    await setTabs(modulePath, tabs);
  }

  Future<void> removeTab(
    String modulePath,
    String tabId,
    ModuleTabCapabilities capabilities,
  ) async {
    final tabs = tabsFor(modulePath, capabilities).toList();
    final tab = tabs.where((item) => item.id == tabId).firstOrNull;
    if (tab == null || tab.builtIn) return;
    tabs.removeWhere((item) => item.id == tabId);
    await setTabs(modulePath, tabs);
  }

  int get requiredSchema {
    if (!_notePolicyIsDefault) return kNotePolicySchema;
    final allTabs = [
      for (final tabs in _layouts.values) ...tabs,
      for (final revisions in _revisions.values)
        for (final revision in revisions) ...revision.tabs,
    ];
    return (allTabs.any((tab) => tab.requiresSchema5) ||
            _tiles.values.any((tile) =>
                tile.metrics.any((control) => control.requiresSchema5)))
        ? kPackedSchema
        : 4;
  }

  String exportBundle() {
    final bundle = _data()
      ..['schemaVersion'] = requiredSchema
      ..['bundleType'] = 'fraktal-hmi-customization'
      ..['localization'] = localization.exportPortableOverrides();
    const encoder = JsonEncoder.withIndent('  ');
    if (requiredSchema == 4) {
      final inline = encoder.convert(bundle);
      if (utf8.encode(inline).length <= maxImportBytes) return inline;
    }
    bundle['schemaVersion'] = requiredSchema < kPackedSchema
        ? kPackedSchema
        : requiredSchema;
    final packed = encoder.convert(_packImages(bundle, portable: true));
    if (utf8.encode(packed).length > maxImportBytes) {
      throw const FormatException('/assets: customization bundle is too large');
    }
    return packed;
  }

  Future<CustomizationImportReport> importBundle(
    String source, {
    Iterable<String>? availableModulePaths,
  }) => withModuleImageDecodeCache(() async {
    if (utf8.encode(source).length > maxImportBytes) {
      throw const FormatException('HMI content bundle is too large');
    }
    final parsed = jsonDecode(source);
    if (parsed is! Map) {
      throw const FormatException('HMI content bundle must be a JSON object');
    }
    final rawSchema = parsed['schemaVersion'];
    final schema = rawSchema is num && rawSchema.isFinite &&
            rawSchema == rawSchema.truncate()
        ? rawSchema.toInt()
        : 0;
    if (schema < 1 || schema > kHmiContentSchema) {
      const LayoutParseTrace('/schemaVersion').fail('Unsupported HMI content schema');
    }
    final decoded = schema >= kPackedSchema
        ? _unpackImages(Map<String, Object?>.from(parsed), portable: true)
        : parsed;
    if (schema.toInt() >= 3 &&
        decoded['bundleType'] != 'fraktal-hmi-customization') {
      throw const FormatException('Invalid HMI customization bundle');
    }

    final documents = <String, List<ModuleDocument>>{};
    final rawDocuments = decoded['documents'];
    if (rawDocuments is! List) {
      throw const FormatException('Invalid HMI document list');
    }
    for (final source in rawDocuments) {
      final document = ModuleDocument.fromJson(source);
      if (document == null || document.bytes.length > maxPdfBytes) {
        throw const FormatException('Invalid HMI document');
      }
      documents.putIfAbsent(document.modulePath, () => []).add(document);
    }

    final policies = <String, Map<ModuleSection, AccessLevel>>{};
    final rawPolicies = decoded['policies'];
    if (rawPolicies is! Map) {
      throw const FormatException('Invalid HMI access policy');
    }
    for (final module in rawPolicies.entries) {
      if (module.key is! String || module.value is! Map) {
        throw const FormatException('Invalid HMI access policy');
      }
      final sectionPolicy = <ModuleSection, AccessLevel>{};
      for (final item in (module.value as Map).entries) {
        final section = ModuleSection.values
            .where((value) => value.name == item.key)
            .firstOrNull;
        final level = AccessLevel.values
            .where((value) => value.name == item.value)
            .firstOrNull;
        if (section == null || level == null) {
          throw const FormatException('Invalid HMI access policy value');
        }
        sectionPolicy[section] = level;
      }
      policies[module.key as String] = sectionPolicy;
    }

    final layouts = <String, List<ModuleTabDefinition>>{};
    final revisions = <String, List<ModuleLayoutRevision>>{};
    final rawLayouts = decoded['layouts'];
    if (schema.toInt() >= 2 && rawLayouts is! Map) {
      throw const FormatException('Invalid HMI module layouts');
    }

    final localizationProfile = decoded['localization'];
    if (schema.toInt() >= 3 && localizationProfile is! Map) {
      throw const FormatException('Invalid HMI localization profile');
    }
    if (rawLayouts is Map) {
      for (final module in rawLayouts.entries) {
        if (module.key is! String || module.value is! List) {
          throw const FormatException('Invalid HMI module layout');
        }
        final sources = module.value as List;
        if (sources.isEmpty || sources.length > 32) {
          throw const FormatException('Invalid HMI module tab count');
        }
        final tabs = <ModuleTabDefinition>[];
        final ids = <String>{};
        final scope = const LayoutParseTrace('/layouts').at(module.key);
        for (final (index, source) in sources.indexed) {
          final trace = scope.at(index);
          _traceTabSettings(source, trace, schema);
          final tab = ModuleTabDefinition.fromJson(source);
          if (tab == null || !ids.add(tab.id)) {
            trace.fail('Invalid or duplicate HMI module tab');
          }
          tabs.add(tab);
        }
        layouts[module.key as String] = tabs;
      }
    }

    // Optional: a bundle from before §7.5 tiles simply has none.
    final tiles = <String, ModuleTileProfile>{};
    final rawTiles = decoded['tiles'];
    if (rawTiles != null && rawTiles is! Map) {
      throw const FormatException('Invalid HMI station tiles');
    }
    if (rawTiles is Map) {
      for (final entry in rawTiles.entries) {
        final trace = const LayoutParseTrace('/tiles').at(entry.key);
        final raw = entry.value;
        if (raw is Map) {
          for (final slots in ['metrics', 'badges']) {
            _traceControls(raw[slots], trace.at(slots), schema);
          }
        }
        final profile = ModuleTileProfile.fromJson(raw);
        if (entry.key is! String || profile == null) {
          throw const FormatException('Invalid HMI station tile');
        }
        tiles[entry.key as String] = profile;
      }
    }

    // Optional: a bundle from a panel without its own logo carries none and
    // leaves this panel's logo as it is.
    // Schema 6: the note levels, merged as one item (§5.3, Q6).
    final notePolicy = schema >= kNotePolicySchema
        ? _readNotePolicy(decoded['notePolicy'], strict: true)
        : null;
    if (schema < kNotePolicySchema && decoded['notePolicy'] != null) {
      const LayoutParseTrace('/notePolicy').fail('Requires customization schema 6');
    }
    if (schema >= kHmiContentSchema) _checkEnvelope(decoded);

    final rawLogo = decoded['logo'];
    final logo = rawLogo == null ? null : HmiLogo.fromJson(rawLogo);
    if (rawLogo != null && logo == null) {
      const LayoutParseTrace('/logo').fail('Invalid HMI logo image');
    }

    final rawRevisions = decoded['layoutRevisions'];
    if (schema.toInt() >= 4 && rawRevisions is! Map) {
      throw const FormatException('Invalid HMI module layout revisions');
    }
    if (rawRevisions is Map) {
      for (final module in rawRevisions.entries) {
        if (module.key is! String || module.value is! List) continue;
        final parsed = <ModuleLayoutRevision>[];
        final scope = const LayoutParseTrace('/layoutRevisions').at(module.key);
        final sources = module.value as List;
        if (sources.length > maxLayoutRevisions) {
          scope.fail('Too many HMI layout revisions');
        }
        for (final (index, source) in sources.indexed) {
          final trace = scope.at(index);
          final tabs = source is Map ? source['tabs'] : null;
          if (tabs is List) {
            for (final (i, tab) in tabs.indexed) {
              _traceTabSettings(tab, trace.at('tabs').at(i), schema);
            }
          }
          final revision = ModuleLayoutRevision.fromJson(source);
          if (revision != null) {
            parsed.add(revision);
          } else if (schema >= kPackedSchema) {
            trace.fail('Invalid HMI layout revision');
          }
        }
        if (parsed.isNotEmpty) {
          parsed.sort((a, b) => b.createdAt.compareTo(a.createdAt));
          revisions[module.key as String] =
              parsed.take(maxLayoutRevisions).toList();
        }
      }
    }

    final sourcePaths = <String>{
      ...documents.keys,
      ...policies.keys,
      ...layouts.keys,
      ...revisions.keys,
      ...tiles.keys,
    }..removeWhere(isTypeScope);
    final reconciliation = _reconcileModulePaths(
      sourcePaths,
      availableModulePaths?.toSet(),
    );
    // A type scope names a type, not a place in this forest: never remapped.
    String destination(String path) => isTypeScope(path)
        ? path
        : reconciliation.remapped[path] ?? path;
    final reconciledDocuments = <String, List<ModuleDocument>>{};
    for (final entry in documents.entries) {
      final target = destination(entry.key);
      reconciledDocuments[target] = [
        for (final document in entry.value)
          document.copyWith(modulePath: target),
      ];
    }
    final reconciledPolicies = <String, Map<ModuleSection, AccessLevel>>{
      for (final entry in policies.entries) destination(entry.key): entry.value,
    };
    final reconciledLayouts = <String, List<ModuleTabDefinition>>{
      for (final entry in layouts.entries) destination(entry.key): entry.value,
    };
    final reconciledRevisions = <String, List<ModuleLayoutRevision>>{
      for (final entry in revisions.entries)
        destination(entry.key): entry.value,
    };

    // Every merged layout is checked BEFORE anything changes: a bundle that
    // would leave a module over the tab limit, or with two default tabs, is
    // refused whole rather than half applied. The merge is computed again
    // inside the commit, against the layouts as they are THEN: the
    // catalogue import below awaits, and another edit may land meanwhile.
    Map<String, List<ModuleTabDefinition>> mergeLayouts() {
    final mergedLayouts = <String, List<ModuleTabDefinition>>{};
    for (final entry in reconciledLayouts.entries) {
      final existing = _layouts[entry.key] ?? const <ModuleTabDefinition>[];
      final importedIds = entry.value.map((tab) => tab.id).toSet();
      final importedDefault = entry.value.any((tab) => tab.isDefault);
      final merged = [
        ...entry.value,
        for (final tab in existing)
          if (!importedIds.contains(tab.id))
            importedDefault && tab.isDefault ? tab.copyWith(isDefault: false) : tab,
      ];
      try {
        _validateTabs(merged);
      } on FormatException catch (error) {
        const LayoutParseTrace('/layouts')
            .at(entry.key)
            .fail('Merged HMI layout is invalid: ${error.message}');
      }
      mergedLayouts[entry.key] = merged;
    }
    return mergedLayouts;
    }

    mergeLayouts();
    final localizationBefore =
        localizationProfile == null ? null : localization.exportPortableOverrides();
    if (localizationProfile != null) {
      await localization.importPortableOverrides(localizationProfile,
          merge: true);
    }
    try {
      await _commit(() {
      for (final entry in reconciledDocuments.entries) {
        final existing = _documents[entry.key] ?? const <ModuleDocument>[];
        final importedIds = entry.value.map((document) => document.id).toSet();
        _documents[entry.key] = [
          ...entry.value,
          for (final document in existing)
            if (!importedIds.contains(document.id)) document,
        ];
      }
      for (final entry in reconciledPolicies.entries) {
        _policies.putIfAbsent(entry.key, () => {}).addAll(entry.value);
      }
      for (final entry in tiles.entries) {
        _tiles[destination(entry.key)] = entry.value;
      }
      if (logo != null) _logo = logo;
      if (notePolicy != null) {
        _faultNotesLevel = notePolicy.$1;
        _guidanceNotesLevel = notePolicy.$2;
      } else if (schema >= kNotePolicySchema) {
        // The exporter omits a default policy, so from schema 6 on its
        // absence means both levels are the default, not "leave mine as is".
        _faultNotesLevel = defaultNoteLevel;
        _guidanceNotesLevel = defaultNoteLevel;
      }
      _layouts.addAll(mergeLayouts());
      for (final entry in reconciledRevisions.entries) {
        final existing = _revisions[entry.key] ?? const <ModuleLayoutRevision>[];
        final importedIds = entry.value.map((revision) => revision.id).toSet();
        final merged = [
          ...entry.value,
          for (final revision in existing)
            if (!importedIds.contains(revision.id)) revision,
        ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
        _revisions[entry.key] = merged.take(maxLayoutRevisions).toList();
      }
      });
    } on Object {
      // The content store refused the bundle: put the catalogue back too, so
      // the import is all or nothing on this panel.
      if (localizationBefore != null) {
        try {
          await localization.importPortableOverrides(localizationBefore);
        } on Object {
          // The catalogue store failed as well; the content error is the one
          // the operator needs.
        }
      }
      rethrow;
    }
    // Title defaults are registered only for content that was stored.
    for (final documents in _documents.values) {
      for (final document in documents) {
        localization.registerProjectDefault(
            document.titleKey, document.titleDefault);
      }
    }
    return CustomizationImportReport(
      exactPaths: reconciliation.exact.toList()..sort(),
      remappedPaths: Map.unmodifiable(reconciliation.remapped),
      deferredPaths: reconciliation.deferred.toList()..sort(),
    );
  });

  Future<ModuleDocument> addPdf({
    required String modulePath,
    required String fileName,
    required Uint8List bytes,
    required String title,
    required String uploadedBy,
  }) async {
    if (bytes.length > maxPdfBytes) {
      throw const FormatException('PDF too large');
    }
    if (!_isPdf(bytes)) {
      throw const FormatException('Not a PDF');
    }
    final id = newUuidV4();
    final key = 'project.document.${_keyPart(modulePath)}.$id.title';
    final titleDefault = title.trim().isEmpty ? fileName : title.trim();
    final document = ModuleDocument(
      id: id,
      modulePath: modulePath,
      fileName: fileName,
      titleKey: key,
      titleDefault: titleDefault,
      bytes: bytes,
      uploadedAt: DateTime.now().toUtc(),
      uploadedBy: uploadedBy,
    );
    await _commit(
        () => _documents.putIfAbsent(modulePath, () => []).add(document));
    // Registered once stored, so a refused PDF leaves no orphan title in
    // the catalogue export. This runs before the next frame renders it.
    localization.registerProjectDefault(key, titleDefault);
    return document;
  }

  Future<void> removeDocument(ModuleDocument document) => _commit(() =>
      _documents[document.modulePath]
          ?.removeWhere((item) => item.id == document.id));

  Map<String, Object?> _data() => {
        'schemaVersion': requiredSchema,
        'documents': [
          for (final documents in _documents.values)
            for (final document in documents) document.toJson(),
        ],
        'policies': {
          for (final module in _policies.entries)
            module.key: {
              for (final policy in module.value.entries)
                policy.key.name: policy.value.name,
            },
        },
        'layouts': {
          for (final module in _layouts.entries)
            module.key: [for (final tab in module.value) tab.toJson()],
        },
        'tiles': {
          for (final entry in _tiles.entries) entry.key: entry.value.toJson(),
        },
        if (_logo != null) 'logo': _logo!.toJson(),
        if (!_notePolicyIsDefault)
          'notePolicy': {
            'faultNotes': _faultNotesLevel.name,
            'guidanceNotes': _guidanceNotesLevel.name,
          },
        'layoutRevisions': {
          for (final module in _revisions.entries)
            module.key: [
              for (final revision in module.value) revision.toJson(),
            ],
        },
      };

  /// The reserved push envelope (§5.2) is validated for shape only.
  static void _checkEnvelope(Map<dynamic, dynamic> bundle) {
    bool strings(Object? v) => v is List && v.every((e) => e is String);
    final checks = <String, bool Function(Object?)>{
      'contentHash': (v) => v is String,
      'parentHashes': strings,
      'panelId': (v) => v is String,
      'publishSeq': (v) => v is int && v >= 0,
      'ancestors': (v) => v is List,
      'tombstones': (v) => v is List || v is Map,
    };
    for (final entry in checks.entries) {
      final value = bundle[entry.key];
      if (value != null && !entry.value(value)) {
        LayoutParseTrace('/${entry.key}').fail('Invalid push envelope field');
      }
    }
  }

  /// Packs the state as it is NOW and stores it. Called only inside a
  /// queued [_commit], so writes land in call order.
  Future<void> _persist() {
    final packed = hmiTimedSync(
        'content: pack',
        () => _packImages({
              ..._data(),
              if (_demoSeeded.isNotEmpty)
                'demoSeeded': _demoSeeded.toList()..sort(),
            }));
    return store.save(packed);
  }

  /// Applies [mutate], stores the result, then notifies, as one queued step.
  /// Steps never overlap, so the snapshot taken here is the state on disk:
  /// when the store refuses the write the panel is put back to exactly what
  /// it last stored, and a later success can never be rolled back by an
  /// earlier failure. [also] is stored in the same step.
  Future<void> _commit(void Function() mutate,
          {bool notify = true, Future<void> Function()? also}) =>
      _writes.run(() async {
        final before = _ContentSnapshot.of(this);
        try {
          mutate();
          await also?.call();
          await _persist();
        } on Object {
          before.restore(this);
          rethrow;
        }
        if (notify) notifyListeners();
      });

  /// Whether demo content [item] has not been offered on this panel yet.
  /// Each item is offered once: one an ADMIN removed does not come back.
  bool demoPending(String item) => !_demoSeeded.contains(item);

  /// Records [items] as offered (published, or left alone because the panel
  /// already had content of its own there).
  Future<void> markDemoSeeded(Iterable<String> items) async {
    final fresh = items.where(demoPending).toList();
    if (fresh.isEmpty) return;
    await _commit(() => _demoSeeded.addAll(fresh), notify: false);
  }

  /// Whether [scope] carries a tile profile of its own.
  bool hasTile(String scope) => _tiles.containsKey(scope);

  static void _traceTabSettings(Object? tab, LayoutParseTrace trace, int schema) {
    if (tab is! Map) return;
    _traceControls(tab['controls'], trace.at('controls'), schema);
    final cards = tab['cards'];
    if (cards is List) {
      final authoredGroups = <String>{};
      for (final (index, card) in cards.indexed) {
        if (card is! Map || card['kind'] != 'authored') continue;
        final location = trace.at('cards').at(index);
        if (schema < kPackedSchema) {
          location.at('kind').fail('Requires customization schema 5');
        }
        final kind = ModuleTabKind.values
            .where((kind) => kind.name == tab['kind']).firstOrNull;
        final placement = ModuleCardPlacement.fromJson(card);
        if (placement == null || kind?.hostsCards != true ||
            !authoredGroups.add(placement.groupId!)) {
          location.at('groupId').fail('Invalid authored card');
        }
        if (authoredGroups.length > ModuleTabDefinition.maxAuthoredCards) {
          trace.at('cards').fail('Too many authored cards');
        }
      }
    }
    if (schema >= kPackedSchema) {
      final parsed = ModuleTabDefinition.fromJson(tab);
      final invalid = parsed?.invalidComposition;
      if (invalid != null) {
        LayoutParseTrace('${trace.path}$invalid').fail('Invalid control group or authored card');
      }
      if (parsed?.viewClass == ModuleViewClass.operating && parsed!.hasImagery) {
        trace.fail('Operating views refuse imagery');
      }
      if (parsed != null && parsed.boundReads > parsed.effectiveReadBudget) {
        trace.at('readBudget').fail('View exceeds its read budget');
      }
    }
  }

  static void _traceControls(Object? controls, LayoutParseTrace trace, int schema) {
    if (controls is! List) return;
    for (final (index, control) in controls.indexed) {
      final location = trace.at(index);
      if (control is! Map) location.fail('Invalid HMI control');
      final kind = ModuleControlKind.values
          .where((kind) => kind.name == control['kind']).firstOrNull;
      if (kind == null) location.at('kind').fail('Unknown HMI control kind');
      final invalid = ModuleControlSettings.invalidSetting(kind, control);
      if (invalid != null) {
        LayoutParseTrace('${location.path}$invalid').fail('Invalid control setting');
      }
      if (schema < kPackedSchema) {
        for (final key in ModuleControlSettings.keys) {
          if (control.containsKey(key)) {
            location.at(key).fail('Requires customization schema 5');
          }
        }
        if (kind == ModuleControlKind.button &&
            ((control['bindings'] is List && (control['bindings'] as List).isNotEmpty) ||
                (control['binding'] is String && (control['binding'] as String).isNotEmpty))) {
          location.at('bindings').fail('Requires customization schema 5');
        }
      }
      final parsed = ModuleControlDefinition.fromJson(control);
      if (parsed == null) location.fail('Invalid HMI control');
      if (schema < kPackedSchema && parsed.requiresSchema5) {
        location.fail('Requires customization schema 5');
      }
      if (parsed.invalidSetting case final setting?) {
        LayoutParseTrace('${location.path}$setting').fail('Invalid control setting');
      }
    }
  }

  static const _imageKey = 'imageBase64';
  static const _imageRefKey = 'imageRef';
  static const _assetsKey = 'assets';
  static const _legacyImagesKey = 'images';

  static Map<String, Object?> _packImages(Map<String, Object?> data,
      {bool portable = false}) {
    final references = <String, String>{};
    final assets = <String, String>{};
    var bytes = 0;
    Object? walk(Object? node) {
      if (node is Map) {
        return <String, Object?>{
          for (final entry in node.entries)
            if (entry.key == _imageKey &&
                entry.value is String && (entry.value as String).isNotEmpty)
              _imageRefKey: references.putIfAbsent(entry.value as String, () {
                final decoded = base64Decode(entry.value as String);
                final id = 'sha256-${sha256Hex(decoded)}';
                assets.putIfAbsent(id, () {
                  bytes += decoded.length;
                  return base64Encode(decoded);
                });
                if (portable && (assets.length > maxAssets || bytes > maxAssetBytes)) {
                  throw const FormatException('/assets: image budget exceeded');
                }
                return id;
              })
            else
              entry.key.toString(): walk(entry.value),
        };
      }
      if (node is List) return [for (final item in node) walk(item)];
      return node;
    }

    final packed = walk(data) as Map<String, Object?>;
    packed[_assetsKey] = assets;
    return packed;
  }

  static Map<String, Object?> _unpackImages(Map<String, Object?> data,
      {bool portable = false}) {
    final images = data[_assetsKey] ?? (portable ? null : data[_legacyImagesKey]);
    const trace = LayoutParseTrace('/assets');
    if (images is! Map) {
      if (portable) trace.fail('Expected an asset table');
      return data;
    }
    if (portable) {
      if (images.length > maxAssets) trace.fail('Image count exceeded');
      var bytes = 0;
      for (final entry in images.entries) {
        final location = trace.at(entry.key);
        if (entry.value is! String) location.fail('Expected a base64 image');
        final List<int> decoded;
        try {
          decoded = decodeModuleImage(entry.value as String);
        } on FormatException {
          location.fail('Invalid base64 image');
        }
        bytes += decoded.length;
        if (bytes > maxAssetBytes || decoded.length > ModuleTabBackground.maxImageBytes) {
          location.fail('Image budget exceeded');
        }
        if (decoded.isEmpty || entry.key != 'sha256-${sha256Hex(decoded)}') {
          location.fail('Asset hash does not match image bytes');
        }
      }
    }
    Object? walk(Object? node, LayoutParseTrace location) {
      if (node is Map) {
        final out = <String, Object?>{};
        for (final entry in node.entries) {
          final key = entry.key.toString();
          final field = location.at(key);
          if (key == _imageRefKey) {
            final image = images[entry.value];
            if (portable && (image is! String || node.containsKey(_imageKey))) {
              field.fail('Missing asset or ambiguous image source');
            }
            out[_imageKey] = image is String ? image : '';
          } else {
            if (portable && key == _imageKey && entry.value != '') {
              field.fail('Schema 5 images require an asset reference');
            }
            out[key] = walk(entry.value, field);
          }
        }
        return out;
      }
      if (node is List) {
        return [for (final (i, item) in node.indexed) walk(item, location.at(i))];
      }
      return node;
    }

    return {
      for (final entry in data.entries)
        if (entry.key != _assetsKey && entry.key != _legacyImagesKey)
          entry.key: walk(entry.value, const LayoutParseTrace().at(entry.key)),
    };
  }

  static AccessLevel _defaultLevel(ModuleSection section) => switch (section) {
        ModuleSection.information => AccessLevel.none,
        ModuleSection.operations => AccessLevel.operator,
        ModuleSection.diagnostics => AccessLevel.operator,
        ModuleSection.configuration => AccessLevel.engineer,
        ModuleSection.documentation => AccessLevel.operator,
        ModuleSection.history => AccessLevel.technician,
      };

  static String _keyPart(String value) => value
      .replaceAll(RegExp('[^A-Za-z0-9]+'), '_')
      .replaceAll(RegExp('_+'), '_');

  static _PathReconciliation _reconcileModulePaths(
    Set<String> sourcePaths,
    Set<String>? availablePaths,
  ) {
    if (availablePaths == null) {
      return const _PathReconciliation();
    }
    final exact = sourcePaths.intersection(availablePaths);
    final remapped = <String, String>{};
    final claimed = <String>{...exact};
    final unresolved = sourcePaths.difference(exact).toList()
      ..sort((a, b) => _depth(a).compareTo(_depth(b)));
    final sourceRoots =
        sourcePaths.where((path) => !path.contains('.')).toList();
    final targetRoots =
        availablePaths.where((path) => !path.contains('.')).toList();
    if (sourceRoots.length == 1 && targetRoots.length == 1) {
      final sourceRoot = sourceRoots.single;
      final targetRoot = targetRoots.single;
      if (!exact.contains(sourceRoot) && claimed.add(targetRoot)) {
        remapped[sourceRoot] = targetRoot;
      }
    }

    for (final source in unresolved) {
      if (remapped.containsKey(source)) continue;
      final separator = source.lastIndexOf('.');
      if (separator < 0) continue;
      final parent = source.substring(0, separator);
      final local = source.substring(separator + 1);
      final mappedParent =
          remapped[parent] ?? (availablePaths.contains(parent) ? parent : null);
      if (mappedParent == null) continue;
      final candidate = '$mappedParent.$local';
      if (availablePaths.contains(candidate) && claimed.add(candidate)) {
        remapped[source] = candidate;
      }
    }

    for (final source in unresolved) {
      if (remapped.containsKey(source)) continue;
      var bestScore = 0;
      final best = <String>[];
      for (final target in availablePaths) {
        if (claimed.contains(target)) continue;
        final score = _commonSuffixSegments(source, target);
        if (score > bestScore) {
          bestScore = score;
          best
            ..clear()
            ..add(target);
        } else if (score == bestScore && score > 0) {
          best.add(target);
        }
      }
      if (bestScore > 0 && best.length == 1 && claimed.add(best.single)) {
        remapped[source] = best.single;
      }
    }

    // A uniquely remapped descendant also supplies a safe root-rename hint.
    for (final sourceRoot in sourceRoots) {
      if (exact.contains(sourceRoot) || remapped.containsKey(sourceRoot)) {
        continue;
      }
      final inferredTargets = <String>{};
      for (final entry in remapped.entries) {
        if (!entry.key.startsWith('$sourceRoot.')) continue;
        inferredTargets.add(entry.value.split('.').first);
      }
      if (inferredTargets.length == 1) {
        final target = inferredTargets.single;
        if (availablePaths.contains(target) && claimed.add(target)) {
          remapped[sourceRoot] = target;
        }
      }
    }

    return _PathReconciliation(
      exact: exact,
      remapped: remapped,
      deferred: sourcePaths.difference(exact).difference(remapped.keys.toSet()),
    );
  }

  static int _commonSuffixSegments(String left, String right) {
    final a = left.split('.');
    final b = right.split('.');
    var count = 0;
    while (count < a.length &&
        count < b.length &&
        a[a.length - 1 - count] == b[b.length - 1 - count]) {
      count++;
    }
    return count;
  }

  static int _depth(String path) => '.'.allMatches(path).length;
}

class _PathReconciliation {
  final Set<String> exact;
  final Map<String, String> remapped;
  final Set<String> deferred;

  const _PathReconciliation({
    this.exact = const {},
    this.remapped = const {},
    this.deferred = const {},
  });
}

/// The controller's stored state, copied deeply enough that a mutation of
/// the live maps and lists cannot reach it.
class _ContentSnapshot {
  _ContentSnapshot.of(ModuleContentController c)
      : documents = {
          for (final e in c._documents.entries) e.key: [...e.value]
        },
        policies = {
          for (final e in c._policies.entries) e.key: {...e.value}
        },
        layouts = {...c._layouts},
        tiles = {...c._tiles},
        revisions = {
          for (final e in c._revisions.entries) e.key: [...e.value]
        },
        logo = c._logo,
        demoSeeded = {...c._demoSeeded},
        faultNotesLevel = c._faultNotesLevel,
        guidanceNotesLevel = c._guidanceNotesLevel;

  final Map<String, List<ModuleDocument>> documents;
  final Map<String, Map<ModuleSection, AccessLevel>> policies;
  final Map<String, List<ModuleTabDefinition>> layouts;
  final Map<String, ModuleTileProfile> tiles;
  final Map<String, List<ModuleLayoutRevision>> revisions;
  final HmiLogo? logo;
  final Set<String> demoSeeded;
  final AccessLevel faultNotesLevel;
  final AccessLevel guidanceNotesLevel;

  void restore(ModuleContentController c) {
    c._documents
      ..clear()
      ..addAll(documents);
    c._policies
      ..clear()
      ..addAll(policies);
    c._layouts
      ..clear()
      ..addAll(layouts);
    c._tiles
      ..clear()
      ..addAll(tiles);
    c._revisions
      ..clear()
      ..addAll(revisions);
    c._logo = logo;
    c._demoSeeded
      ..clear()
      ..addAll(demoSeeded);
    c._faultNotesLevel = faultNotesLevel;
    c._guidanceNotesLevel = guidanceNotesLevel;
  }
}
