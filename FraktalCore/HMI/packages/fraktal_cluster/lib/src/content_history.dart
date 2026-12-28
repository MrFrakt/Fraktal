/// Where a holder of the cluster's customization is in its shared history
/// (cluster spec §5.2): a panel, or the gateway that keeps it for browsers.
library;

import 'dart:math' as math;

import 'bundle_merge.dart';

/// Changes when panels of two builds would not write the same content the same
/// way; such panels leave each other's customization alone.
const kClusterContentFormat = 1;

class ContentVersion {
  final int seq;
  final String hash;
  final String panelId;
  final String author;
  final DateTime at;
  const ContentVersion(
      this.seq, this.hash, this.panelId, this.author, this.at);

  String get id => '$seq:$hash';

  Map<String, Object?> toJson() => {
        'seq': seq,
        'hash': hash,
        'panelId': panelId,
        'author': author,
        'at': at.toUtc().toIso8601String(),
      };

  /// Throws on anything malformed.
  static ContentVersion fromJson(Object? source) {
    final json = source as Map;
    return ContentVersion(
        json['seq'] as int,
        json['hash'] as String,
        json['panelId'] as String,
        json['author'] as String,
        DateTime.parse(json['at'] as String));
  }
}

/// Where a panel is in the history of the customization.
class ContentHistory {
  final ContentVersion version;
  final Map<String, Object?> content;

  /// Ids of the versions this one came from, itself included, newest first.
  final List<String> known;

  /// The content of the newest of them.
  final Map<String, Map<String, Object?>> contents;

  /// What was deleted, by path, and when (ms since epoch).
  final Map<String, int> deleted;

  const ContentHistory(
      this.version, this.content, this.known, this.contents, this.deleted);

  static const maxKnown = 200;
  static const maxContents = 20;
  static const deletedFor = Duration(days: 90);
  static const maxDeleted = 5000;

  static int _seqOf(String id) => int.tryParse(id.split(':').first) ?? 0;

  factory ContentHistory.of(
      ContentVersion version,
      Map<String, Object?> content,
      Iterable<String> known,
      Map<String, Map<String, Object?>> contents,
      Map<String, int> deleted,
      DateTime now) {
    final ids = {version.id, ...known}.toList()
      ..sort((a, b) {
        final bySeq = _seqOf(b).compareTo(_seqOf(a));
        return bySeq != 0 ? bySeq : a.compareTo(b);
      });
    final kept = ids.take(maxKnown).toList();
    final held = {...contents, version.id: content};
    final tree = contentTree(content);
    final oldest = now.subtract(deletedFor).millisecondsSinceEpoch;
    final deletions = [
      for (final entry in deleted.entries)
        if (entry.value > oldest && !hasPath(tree, entry.key)) entry,
    ]..sort((a, b) => b.value.compareTo(a.value));
    return ContentHistory(version, content, kept, {
      for (final id in kept.where(held.containsKey).take(maxContents))
        id: held[id]!,
    }, Map.fromEntries(deletions.take(maxDeleted)));
  }

  /// This history joined with [offer]'s: [version] with [content] now comes
  /// from both. [removed] adds deletions made on the way.
  ContentHistory joined(ContentOffer offer, ContentVersion version,
          Map<String, Object?> content, DateTime now,
          [Map<String, int> removed = const {}]) =>
      ContentHistory.of(
          version,
          content,
          {...known, ...offer.known, offer.version.id},
          {...contents, offer.version.id: offer.content},
          {
            ...deleted,
            for (final MapEntry(:key, :value) in offer.deleted.entries)
              key: math.max(value, deleted[key] ?? 0),
            ...removed,
          },
          now);

  /// The first sight of a history somebody else started.
  static ContentHistory adopted(ContentOffer offer, DateTime now) =>
      ContentHistory.of(offer.version, offer.content, offer.known,
          {offer.version.id: offer.content}, offer.deleted, now);

  Map<String, Object?> toJson() => {
        'format': kClusterContentFormat,
        'version': version.toJson(),
        'known': known,
        'contents': contents,
        'deleted': deleted,
      };

  /// Null for anything but a history this build wrote.
  static ContentHistory? fromJson(Map<String, Object?> json) {
    if (json['format'] != kClusterContentFormat) return null;
    try {
      final version = ContentVersion.fromJson(json['version']);
      final contents = {
        for (final MapEntry(:key, :value) in (json['contents'] as Map).entries)
          key as String: (value as Map).cast<String, Object?>(),
      };
      return ContentHistory(
          version,
          contents[version.id]!,
          (json['known'] as List).cast<String>().toList(),
          contents,
          (json['deleted'] as Map).cast<String, int>());
    } on Object {
      return null;
    }
  }
}

/// What another panel holds, as it says itself.
class ContentOffer {
  final ContentVersion version;
  final List<String> known;
  final Map<String, int> deleted;
  final Map<String, Object?> content;
  const ContentOffer(this.version, this.known, this.deleted, this.content);

  static Map<String, Object?> json(ContentHistory state) => {
        'format': kClusterContentFormat,
        'version': state.version.toJson(),
        'known': state.known,
        'deleted': state.deleted,
        'content': state.content,
      };

  static ContentOffer fromJson(Map<Object?, Object?> json) => ContentOffer(
      ContentVersion.fromJson(json['version']),
      (json['known'] as List).cast<String>().toList(),
      (json['deleted'] as Map).cast<String, int>(),
      (json['content'] as Map).cast<String, Object?>());
}

/// The images and documents [content] names, with the size each may have.
Map<String, int> contentMediaOf(Object? content) {
  final found = <String, int>{};
  void walk(Object? node) {
    if (node is List) node.forEach(walk);
    if (node is! Map) return;
    for (final MapEntry(:key, :value) in node.entries) {
      if (key == 'imageRef' &&
          value is String &&
          value.startsWith(kContentRefPrefix)) {
        found[value.substring(kContentRefPrefix.length)] = 10 * 1024 * 1024;
      } else if (key == 'sha256' && value is String) {
        found[value] = 20 * 1024 * 1024;
      } else {
        walk(value);
      }
    }
  }

  walk(content);
  return found;
}

const kContentRefPrefix = 'sha256-';
