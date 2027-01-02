part of 'module_content_controller.dart';

/// A cluster content that this panel cannot show. [path] is the part that is
/// not valid, as [pathId] writes it.
class ClusterContentInvalid implements Exception {
  final String path;
  const ClusterContentInvalid(this.path);
  @override
  String toString() => 'ClusterContentInvalid($path)';
}

/// This panel's own content changed after the one to apply was worked out, so
/// applying it would undo that change. Nothing was changed.
class ClusterContentChanged implements Exception {
  const ClusterContentChanged();
}

class _ClusterParts {
  final documents = <String, List<ModuleDocument>>{};
  final policies = <String, Map<ModuleSection, AccessLevel>>{};
  final layouts = <String, List<ModuleTabDefinition>>{};
  final tiles = <String, ModuleTileProfile>{};
  HmiLogo? logo;
  AccessLevel faultNotes = ModuleContentController.defaultNoteLevel;
  AccessLevel guidanceNotes = ModuleContentController.defaultNoteLevel;
}

/// The customization as cluster panels exchange it (cluster spec §5.4, §5.5):
/// everything in the bundle but the undo history, with images and documents
/// named by hash.
extension ModuleContentCluster on ModuleContentController {
  static const _refPrefix = kContentRefPrefix;

  Map<String, Object?> clusterContent() {
    final used = <String, String>{};
    String shaOf(String image) =>
        used[image] ??= _shaOfImage[image] ?? sha256Hex(base64Decode(image));
    Object? refs(Object? node) => switch (node) {
          Map() => <String, Object?>{
              for (final MapEntry(:key, :value) in node.entries)
                if (key == ModuleContentController._imageKey &&
                    value is String &&
                    value.isNotEmpty)
                  ModuleContentController._imageRefKey:
                      '$_refPrefix${shaOf(value)}'
                else
                  key as String: refs(value),
            },
          List() => [for (final item in node) refs(item)],
          _ => node,
        };
    final data = _data();
    final texts = localization.exportPortableOverrides();
    final result = refs({
      if (data['logo'] != null) 'logo': data['logo'],
      'notePolicy': {
        'faultNotes': _faultNotesLevel.name,
        'guidanceNotes': _guidanceNotesLevel.name,
      },
      'localization': {
        'standard': texts['standard'],
        'project': texts['project'],
      },
      'documents': {
        for (final document in _documents.values.expand((d) => d))
          document.id: {
            for (final MapEntry(:key, :value) in document.toJson().entries)
              if (key != 'bytes') key: value,
            'sha256': _shaOfDocument[document.id] ??= sha256Hex(document.bytes),
            'byteSize': document.bytes.length,
          },
      },
      'policies': data['policies'],
      'tiles': data['tiles'],
      'layouts': data['layouts'],
    })! as Map<String, Object?>;
    // Only the images in use stay remembered.
    _shaOfImage
      ..clear()
      ..addAll(used);
    return treeContent(contentTree(result));
  }

  /// An image or document this panel holds, by hash.
  Uint8List? clusterBlob(String sha) {
    for (final MapEntry(:key, :value) in _shaOfImage.entries) {
      if (value == sha) return base64Decode(key);
    }
    for (final document in _documents.values.expand((d) => d)) {
      if (_shaOfDocument[document.id] == sha) return document.bytes;
    }
    return null;
  }

  /// What [content] names and this panel does not hold, with the most bytes
  /// each may have.
  Map<String, int> missingClusterBlobs(Map<String, Object?> content) {
    final held = {..._shaOfImage.values, ..._shaOfDocument.values};
    return contentMediaOf(content)..removeWhere((sha, _) => held.contains(sha));
  }

  /// Throws [ClusterContentInvalid] unless this panel could show [content].
  /// [blobs] are the images and documents it does not hold yet.
  void checkClusterContent(
          Map<String, Object?> content, Map<String, Uint8List> blobs) =>
      _parseCluster(content, blobs);

  /// One tab of a cluster content, with its images, or null when it is not
  /// valid.
  ModuleTabDefinition? clusterTab(Object? tab, Map<String, Uint8List> blobs) {
    try {
      return ModuleTabDefinition.fromJson(_filler(blobs)(tab));
    } on Object {
      return null;
    }
  }

  /// Puts the images back where a cluster content names them.
  Object? Function(Object? node) _filler(Map<String, Uint8List> blobs) {
    final images = {
      for (final MapEntry(:key, :value) in _shaOfImage.entries) value: key,
    };
    Object? full(Object? node) => switch (node) {
          Map() => <String, Object?>{
              for (final MapEntry(:key, :value) in node.entries)
                if (key == ModuleContentController._imageRefKey)
                  ModuleContentController._imageKey: _image(
                      '$value'.replaceFirst(_refPrefix, ''), images, blobs)
                else
                  key as String: full(value),
            },
          List() => [for (final item in node) full(item)],
          _ => node,
        };
    return full;
  }

  _ClusterParts _parseCluster(
      Map<String, Object?> content, Map<String, Uint8List> blobs) {
    final full = _filler(blobs);
    final parts = _ClusterParts();
    void part(List<String> path, void Function() read) {
      try {
        read();
      } on Object {
        throw ClusterContentInvalid(pathId(path));
      }
    }

    Map<String, Object?> section(String name) =>
        (content[name] as Map? ?? const {}).cast<String, Object?>();

    for (final MapEntry(:key, :value) in section('layouts').entries) {
      part(['layouts', key], () {
        final tabs = [
          for (final tab in full(value) as List)
            ModuleTabDefinition.fromJson(tab)!,
        ];
        ModuleContentController._validateTabs(tabs);
        parts.layouts[key] = List.unmodifiable(tabs);
      });
    }
    for (final MapEntry(:key, :value) in section('tiles').entries) {
      part(['tiles', key], () {
        final tile = ModuleTileProfile.fromJson(full(value))!;
        if (!tile.isValid) throw const FormatException('tile');
        parts.tiles[key] = tile;
      });
    }
    for (final MapEntry(:key, :value) in section('policies').entries) {
      part(['policies', key], () {
        parts.policies[key] = {
          for (final MapEntry(key: name, value: level) in (value as Map).entries)
            ModuleSection.values.byName(name as String):
                AccessLevel.values.byName(level as String),
        };
      });
    }
    part(['documents'], () {
      final documents = <ModuleDocument>[];
      for (final value in section('documents').values) {
        final sha = (value as Map)['sha256'] as String;
        final held = _documents.values
            .expand((d) => d)
            .where((d) => _shaOfDocument[d.id] == sha)
            .firstOrNull;
        documents.add(ModuleDocument.fromJson({
          ...value,
          'bytes': base64Encode(held?.bytes ?? blobs[sha]!),
        })!);
      }
      documents.sort((a, b) {
        final byTime = a.uploadedAt.compareTo(b.uploadedAt);
        return byTime != 0 ? byTime : a.id.compareTo(b.id);
      });
      for (final document in documents) {
        (parts.documents[document.modulePath] ??= []).add(document);
      }
    });
    if (content['logo'] case final logo?) {
      part(['logo'], () => parts.logo = HmiLogo.fromJson(full(logo))!);
    }
    part(['notePolicy'], () {
      final policy = ModuleContentController._readNotePolicy(
          content['notePolicy'],
          strict: true);
      if (policy == null) return;
      parts
        ..faultNotes = policy.$1
        ..guidanceNotes = policy.$2;
    });
    return parts;
  }

  static String _image(
      String sha, Map<String, String> held, Map<String, Uint8List> blobs) {
    if (held[sha] case final image?) return image;
    final bytes = blobs[sha];
    if (bytes == null || bytes.length > ModuleTabBackground.maxImageBytes) {
      throw const FormatException('image');
    }
    return base64Encode(bytes);
  }

  /// Makes [content] this panel's customization, whole: all of it is stored or
  /// nothing changes. Every layout it replaces can be brought back from the
  /// module's own history, where [author] and [comment] name the change.
  ///
  /// [replaces] is the hash of this panel's content that [content] was worked
  /// out from; throws [ClusterContentChanged] when it is another one by now.
  /// Returns the hash of what the panel holds with [content] applied and
  /// nothing else. An edit made meanwhile comes after it, and differs from it.
  Future<String> applyClusterContent(
    Map<String, Object?> content,
    Map<String, Uint8List> blobs, {
    required String replaces,
    required String author,
    required String comment,
  }) async {
    final parts = _parseCluster(content, blobs);
    final texts = (content['localization'] as Map? ?? const {});
    late final String applied;
    // Texts first, then the rest: both stay closed to other changes until all
    // of it is stored. Nothing holds the content and then waits for the texts.
    await localization.importPortableOverrides({
      'schemaVersion': 1,
      'standard': texts['standard'] ?? const {},
      'project': texts['project'] ?? const {},
    }, within: (importTexts) => _commit(() {
        if (canonicalHash(clusterContent()) != replaces) {
          throw const ClusterContentChanged();
        }
        for (final MapEntry(:key, :value) in _layouts.entries.toList()) {
          String text(List<ModuleTabDefinition>? tabs) =>
              jsonEncode([for (final tab in tabs ?? const []) tab.toJson()]);
          if (text(value) != text(parts.layouts[key])) {
            _recordRevision(key, value, author: author, comment: comment);
          }
        }
        _layouts
          ..clear()
          ..addAll(parts.layouts);
        _documents
          ..clear()
          ..addAll(parts.documents);
        _policies
          ..clear()
          ..addAll(parts.policies);
        _tiles
          ..clear()
          ..addAll(parts.tiles);
        _logo = parts.logo;
        _faultNotesLevel = parts.faultNotes;
        _guidanceNotesLevel = parts.guidanceNotes;
        for (final document in parts.documents.values.expand((d) => d)) {
          localization.registerProjectDefault(
              document.titleKey, document.titleDefault);
        }
      }, also: () async {
        await importTexts();
        applied = canonicalHash(clusterContent());
      }));
    return applied;
  }
}
