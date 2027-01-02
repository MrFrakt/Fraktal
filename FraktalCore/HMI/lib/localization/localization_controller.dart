library;

import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'catalog_csv.dart';
import 'catalog_store.dart';
import 'default_catalogs.dart';
import '../content/write_queue.dart';

class LocalizationController extends ChangeNotifier {
  final CatalogStore store;
  final Map<String, Map<String, String>> _standardOverrides = {};
  final Map<String, Map<String, String>> _projectOverrides = {};
  final Map<String, String> _runtimeProjectDefaults = Map.of(projectEnglish);

  Set<String> _chosenLanguages;
  String activeLanguage;
  final WriteQueue _writes = WriteQueue();

  LocalizationController({
    CatalogStore? store,
    Set<String>? enabledLanguages,
    String? activeLanguage,
  })  : store = store ?? MemoryCatalogStore(),
        _chosenLanguages = enabledLanguages ?? {_detectedLanguage()},
        activeLanguage = activeLanguage ?? _detectedLanguage();

  Locale get locale => Locale(activeLanguage);

  static String _detectedLanguage() {
    final detected = PlatformDispatcher.instance.locale.languageCode;
    return shippedLanguages.contains(detected) ? detected : 'en';
  }

  /// TRUE when [language] has texts of its own: shipped with the HMI or
  /// imported by the site. Without them a screen would read in English under
  /// another language's name.
  bool hasTexts(String language) =>
      shippedLanguages.contains(language) || _hasCatalog(language);

  bool _hasCatalog(String language) =>
      (_standardOverrides[language]?.isNotEmpty ?? false) ||
      (_projectOverrides[language]?.isNotEmpty ?? false);

  /// What an operator may switch to: the languages chosen for this panel that
  /// have texts, and every language the site imported a catalog for that the
  /// HMI ships none for.
  Set<String> get enabledLanguages {
    final offered = {
      for (final language in availableLanguages.keys)
        if (shippedLanguages.contains(language)
            ? _chosenLanguages.contains(language)
            : _hasCatalog(language))
          language,
    };
    return offered.isEmpty ? {'en'} : offered;
  }

  Future<void> load() => _writes.run(() async {
        final data = await store.load();
        // A reload replaces what is held, it does not merge into it, and every
        // listener sees the result (L9).
        _standardOverrides.clear();
        _projectOverrides.clear();
        _readOverrides(
            data['standard'], _standardOverrides, CatalogScope.standard);
        _readOverrides(data['project'], _projectOverrides, CatalogScope.project);
        _leaveRemovedLanguage();
        notifyListeners();
      });

  void configure({
    required Iterable<String> enabled,
    required String active,
  }) {
    _chosenLanguages = enabled.toSet();
    final valid = enabledLanguages;
    activeLanguage = valid.contains(active) ? active : valid.first;
    notifyListeners();
  }

  void setActiveLanguage(String language) {
    if (!enabledLanguages.contains(language) || activeLanguage == language) {
      return;
    }
    activeLanguage = language;
    notifyListeners();
  }

  /// An audit record is its key followed by who and what (`std.audit.login:
  /// maria`). The key is translated; the details are machine data and stay.
  static final _auditRecord = RegExp(r'^(std\.audit\.[A-Za-z0-9.]+)([^A-Za-z0-9.].*)$');

  String resolve(String keyOrDefault, [Map<String, Object?> args = const {}]) {
    final record = _auditRecord.firstMatch(keyOrDefault);
    if (record != null) {
      // Older TwinCAT libraries named the accepted-action record differently.
      final key = record[1] == 'std.audit.hmiAccepted'
          ? 'std.audit.operatorAction'
          : record[1]!;
      final text = resolve(key, args);
      return '${text.endsWith('.') ? text.substring(0, text.length - 1) : text}'
          '${record[2]}';
    }
    final isExplicitKey = keyOrDefault.startsWith('std.') ||
        keyOrDefault.startsWith('fraktal.') ||
        keyOrDefault.startsWith('project.') ||
        _knownKey(keyOrDefault);
    // A literal still resolves through its hashed key, so a site override
    // for it applies, but it is no longer remembered: a literal can be a
    // duration, an endpoint or a description, and remembering every one grew
    // without bound and filled the standard export with them (M24).
    final key = isExplicitKey ? keyOrDefault : _autoKey(keyOrDefault);

    final fallback = _englishValue(key) ?? (isExplicitKey ? key : keyOrDefault);
    final value = key.startsWith('project.')
        ? (_projectOverrides[activeLanguage]?[key] ??
            _projectDefault(activeLanguage, key) ??
            fallback)
        : (_standardOverride(key) ??
            _standardDefault(activeLanguage, key) ??
            fallback);
    return _interpolate(value, args);
  }

  /// TRUE when the site's catalog gives [key] a text other than the shipped
  /// one for the active language. A catalog import stores every row it
  /// carries, so an override that repeats the shipped text is not a change.
  bool isCustomized(String key) {
    final project = key.startsWith('project.');
    final override = (project
        ? _projectOverrides
        : _standardOverrides)[activeLanguage]?[key];
    if (override == null) return false;
    final shipped = project
        ? _projectDefault(activeLanguage, key)
        : _standardDefault(activeLanguage, key);
    return override != (shipped ?? _englishValue(key));
  }

  void registerProjectDefault(String key, String english) {
    if (!key.startsWith('project.')) {
      throw ArgumentError.value(key, 'key', 'Project keys start with project.');
    }
    _runtimeProjectDefaults[key] = english;
  }

  Map<String, String> exportValues(CatalogScope scope, String language) {
    final defaults = scope == CatalogScope.standard
        ? standardEnglish
        : _runtimeProjectDefaults;
    final overrides = scope == CatalogScope.project
        ? _projectOverrides[language]
        : _standardOverrides[language];
    final result = <String, String>{};
    // Every override is exported, not only those for a shipped key: an
    // import replaces the language's whole table, so a key missing here
    // would be deleted by the round-trip (H12).
    for (final entry
        in overrides?.entries ?? const <MapEntry<String, String>>[]) {
      if (catalogKeyInScope(scope, entry.key)) result[entry.key] = entry.value;
    }
    for (final entry in defaults.entries) {
      result[entry.key] = overrides?[entry.key] ??
          (language == 'es'
              ? (scope == CatalogScope.standard
                  ? standardSpanish[entry.key]
                  : projectSpanish[entry.key])
              : null) ??
          entry.value;
    }
    return result;
  }

  String exportCsv(CatalogScope scope, String language) => CatalogCsv.encode(
        scope: scope,
        locale: language,
        values: exportValues(scope, language),
      );

  /// Administrator-owned catalog changes that can move between HMI
  /// installations. Language selection is intentionally absent because it is
  /// part of the local connection/bootstrap settings.
  Map<String, Object?> exportPortableOverrides() => {
        'schemaVersion': 1,
        'standard': _copyOverrides(_standardOverrides),
        'project': _copyOverrides(_projectOverrides),
      };

  /// With [within] the import is one step of a larger one: [within] is given
  /// the import to run, no other change gets in before it returns, and when it
  /// fails the texts are what they were.
  Future<void> importPortableOverrides(Object? source,
      {bool merge = false,
      Future<void> Function(Future<void> Function() import)? within}) async {
    if (source is! Map || source['schemaVersion'] != 1) {
      throw const FormatException('Invalid localization profile');
    }
    final standard = _parseOverrides(source['standard'], CatalogScope.standard);
    final project = _parseOverrides(source['project'], CatalogScope.project);
    await _commit(() {
      if (!merge) {
        _standardOverrides.clear();
        _projectOverrides.clear();
      }
      _mergeOverrides(_standardOverrides, standard);
      _mergeOverrides(_projectOverrides, project);
    }, within: within);
  }

  Future<void> importCsv(
      CatalogScope scope, String language, String csv) async {
    final values =
        CatalogCsv.decode(csv, expectedScope: scope, expectedLocale: language);
    final target =
        scope == CatalogScope.standard ? _standardOverrides : _projectOverrides;
    await _commit(() => target[language] = values);
  }

  /// The site's own text for [key]. A text that got its key later was exported
  /// under the key of its English sentence, so a catalog translated before
  /// then still applies.
  String? _standardOverride(String key) {
    final overrides = _standardOverrides[activeLanguage];
    if (overrides == null || overrides.isEmpty) return null;
    final english = standardEnglish[key];
    return overrides[key] ??
        (english == null ? null : overrides[_autoKey(english)]);
  }

  bool _knownKey(String key) =>
      standardEnglish.containsKey(key) ||
      _runtimeProjectDefaults.containsKey(key);

  String? _englishValue(String key) =>
      _runtimeProjectDefaults[key] ?? standardEnglish[key];

  String? _standardDefault(String language, String key) {
    if (language == 'es') return standardSpanish[key] ?? standardEnglish[key];
    return standardEnglish[key];
  }

  String? _projectDefault(String language, String key) {
    if (language == 'es')
      return projectSpanish[key] ?? _runtimeProjectDefaults[key];
    return _runtimeProjectDefaults[key];
  }

  /// Snapshot, change, persist and notify as one queued step. Steps never
  /// overlap, so the snapshot is always the durable state: a failed save
  /// restores exactly what is on disk, and a later success is never
  /// overwritten by an earlier failure's rollback.
  Future<void> _commit(void Function() change,
          {Future<void> Function(Future<void> Function() import)? within}) =>
      _writes.run(() async {
        final beforeStandard = _copyOverrides(_standardOverrides);
        final beforeProject = _copyOverrides(_projectOverrides);
        var stored = false;
        Future<void> save() => store.save(<String, Object?>{
              'schemaVersion': 1,
              'standard': _copyOverrides(_standardOverrides),
              'project': _copyOverrides(_projectOverrides),
            });
        Future<void> import() async {
          change();
          await save();
          stored = true;
        }

        try {
          await (within == null ? import() : within(import));
        } on Object {
          _standardOverrides
            ..clear()
            ..addAll(beforeStandard);
          _projectOverrides
            ..clear()
            ..addAll(beforeProject);
          // The texts were stored, the rest of the larger step was not.
          if (stored) await save();
          rethrow;
        }
        _leaveRemovedLanguage();
        notifyListeners();
      });

  /// The active language can lose its texts when its catalog is replaced.
  void _leaveRemovedLanguage() {
    if (!hasTexts(activeLanguage)) activeLanguage = enabledLanguages.first;
  }

  /// Stored overrides, read leniently: an entry that is not text, or whose
  /// key belongs to the other scope, is skipped rather than turned into the
  /// string "null" (L9).
  static void _readOverrides(Object? source,
      Map<String, Map<String, String>> target, CatalogScope scope) {
    if (source is! Map) return;
    for (final entry in source.entries) {
      if (entry.key is! String || entry.value is! Map) continue;
      target[entry.key as String] = {
        for (final value in (entry.value as Map).entries)
          if (value.key is String &&
              value.value is String &&
              catalogKeyInScope(scope, value.key as String))
            value.key as String: value.value as String,
      };
    }
  }

  static Map<String, Map<String, String>> _parseOverrides(
      Object? source, CatalogScope scope) {
    if (source is! Map) {
      throw const FormatException('Invalid localization catalog map');
    }
    final result = <String, Map<String, String>>{};
    for (final entry in source.entries) {
      if (entry.key is! String || entry.value is! Map) {
        throw const FormatException('Invalid localization catalog');
      }
      final language = entry.key as String;
      if (language.isEmpty || language.length > 20) {
        throw const FormatException('Invalid localization language');
      }
      final values = <String, String>{};
      for (final value in (entry.value as Map).entries) {
        if (value.key is! String || value.value is! String) {
          throw const FormatException('Invalid localized text');
        }
        final key = value.key as String;
        final text = value.value as String;
        if (key.isEmpty || key.length > 512 || text.length > 16000) {
          throw const FormatException('Invalid localized text size');
        }
        if (!catalogKeyInScope(scope, key)) {
          throw const FormatException('Localized key outside its catalog');
        }
        values[key] = text;
      }
      result[language] = values;
    }
    return result;
  }

  static Map<String, Map<String, String>> _copyOverrides(
          Map<String, Map<String, String>> source) =>
      {
        for (final language in source.entries)
          language.key: Map<String, String>.of(language.value),
      };

  static void _mergeOverrides(
    Map<String, Map<String, String>> target,
    Map<String, Map<String, String>> source,
  ) {
    for (final language in source.entries) {
      target.putIfAbsent(language.key, () => {}).addAll(language.value);
    }
  }

  static String _interpolate(String value, Map<String, Object?> args) {
    if (args.isEmpty) return value;
    // One pass: an argument's own text is never scanned for placeholders
    // again, so "{b}" inside the value of {a} stays as written (L9).
    return value.replaceAllMapped(RegExp(r'\{([^{}]+)\}'), (match) {
      final name = match[1]!;
      return args.containsKey(name) ? '${args[name] ?? ''}' : match[0]!;
    });
  }

  static String _autoKey(String source) {
    var hash = 0x811c9dc5;
    for (final code in source.codeUnits) {
      hash ^= code;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    return 'std.auto.${hash.toRadixString(16).padLeft(8, '0')}';
  }
}
