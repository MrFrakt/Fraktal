/// Layouts, texts, pictures and documents between cluster panels (cluster
/// spec §5).
///
/// Every published state is a version: a number, a hash of the content, and
/// the versions it came from. That is enough to know, without any clock, which
/// of two panels is behind. A panel that is behind takes the other's version;
/// two that both changed are merged item by item, and only what both changed
/// differently waits for an ADMIN.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:fraktal_cluster/fraktal_cluster.dart'
    show
        ContentHistory,
        ContentOffer,
        ContentVersion,
        kClusterContentFormat;

import '../content/bundle_merge.dart';
import '../content/canonical_json.dart';
import '../content/content_store.dart';
import '../content/module_content_controller.dart';
import '../content/write_queue.dart';
import '../domain/hmi_panel.dart';
import '../localization/localization_controller.dart';
import '../peer/peer_runtime.dart';
import 'cluster_controller.dart';

export 'package:fraktal_cluster/fraktal_cluster.dart'
    show ContentVersion, kClusterContentFormat;

/// How this panel's customization stands with one other panel.
enum ContentStanding {
  inStep,

  /// Both changed the same thing: an ADMIN decides, here or there.
  waiting,

  /// Its "Cluster update" is off.
  off,
  otherVersion,
  failed,
}

/// The questions between this panel and one other, for the ADMIN's form.
class ContentReview {
  @visibleForTesting
  ContentReview(this.peer, this.mine, this.theirs, this.mineContent,
      this.theirContent, this._merge, this._check, this._tab, this.blob);
  final HmiPanel peer;
  final ContentVersion mine;
  final ContentVersion theirs;
  final Map<String, Object?> mineContent;
  final Map<String, Object?> theirContent;
  final MergeResult Function(Map<String, MergeSide> choices, Set<String> whole)
      _merge;
  final String? Function(Map<String, Object?> content) _check;
  final ModuleTabDefinition? Function(Object? tab) _tab;

  /// One tab as [side] has it, or null when it has none.
  ModuleTabDefinition? tab(MergeSide side, String scope, String id) {
    final content = side == MergeSide.mine ? mineContent : theirContent;
    final tabs = (content['layouts'] as Map?)?[scope];
    for (final tab in tabs is List ? tabs : const []) {
      if ((tab as Map)['id'] == id) return _tab(tab);
    }
    return null;
  }

  /// An image or document either side names.
  final Uint8List? Function(String sha) blob;

  /// The merge with [choices] made; [whole] names parts to take from one side
  /// as they are.
  ContentResolution resolve(
      Map<String, MergeSide> choices, Set<String> whole) {
    final result = _merge(choices, whole);
    return ContentResolution(result, _check(result.content), choices);
  }
}

class ContentResolution {
  final MergeResult result;

  /// The part that does not work the way it is put together now, or null.
  final String? invalid;
  final Map<String, MergeSide> _choices;
  const ContentResolution(this.result, this.invalid, this._choices);

  /// The answer that holds for [path]: its own, else the nearest above it.
  static MergeSide? choiceFor(
      Map<String, MergeSide> choices, List<String> path) {
    for (var length = path.length; length > 0; length--) {
      final choice = choices[pathId(path.take(length))];
      if (choice != null) return choice;
    }
    return null;
  }

  int get open => result.conflicts
      .where((c) => choiceFor(_choices, c.path) == null)
      .length;
  bool get complete => open == 0 && invalid == null;
}

/// Shows [review] and returns the finished resolution, or null to leave
/// everything as it is.
typedef ReviewAsk = Future<ContentResolution?> Function(ContentReview review);

/// Where taking other panels' versions has brought this one, before any of it
/// is shown or stored.
class _Draft {
  _Draft(this.state);
  ContentHistory state;

  /// Images and documents of the others that this panel does not hold yet.
  final Map<String, Uint8List> blobs = {};

  /// Whose content came in last; null = only the history grew.
  (HmiPanel, ContentVersion)? from;
}

class _Declined implements Exception {
  const _Declined();
}

class ContentSync extends ChangeNotifier {
  final ClusterController cluster;
  final ModuleContentController content;
  final LocalizationController localization;
  final ContentStore store;

  /// Several stores change in one import; they are one publish.
  final Duration settle;
  final DateTime Function() _clock;

  ContentSync(this.cluster, this.content, this.localization,
      {ContentStore? store,
      this.settle = const Duration(milliseconds: 300),
      DateTime Function()? clock})
      : store = store ?? MemoryContentStore(),
        _clock = clock ?? DateTime.now {
    cluster
      ..addRoute('/content', _serve)
      ..addMedia((sha) async => content.clusterBlob(sha))
      ..addSync(syncWith)
      ..contentHash = () => _state?.version.hash ?? '';
    content.addListener(_changed);
    localization.addListener(_changed);
  }

  /// Who is publishing on this panel; set by the owner of the session.
  String Function() author = () => '';

  final WriteQueue _queue = WriteQueue();
  ContentHistory? _state;

  /// Hash of this panel's content as it stood at the last version. It is
  /// compared with the panel itself, never with another one.
  String _seen = '';

  /// The present version has not been sent to the other panels.
  bool _unsent = false;
  Timer? _settling;
  bool _disposed = false;

  /// An ADMIN is answering questions, or joining: nothing else may move.
  bool _asking = false;

  bool _draftOpen = false;

  /// While an ADMIN edits a layout, changes from other panels wait: a draft is
  /// never rewritten under its editor (§5.3).
  set draftOpen(bool value) {
    if (_draftOpen == value) return;
    _draftOpen = value;
    if (!value && cluster.enabled) unawaited(cluster.syncPeers());
  }

  final Map<String, ContentStanding> _standing = {};
  Map<String, ContentStanding> get standing => Map.unmodifiable(_standing);

  final Set<String> _review = {};

  /// Changes of another panel wait for an ADMIN's answer on this one.
  bool get needsReview => cluster.enabled && _review.isNotEmpty;

  void _note(HmiPanel peer, ContentStanding standing, {bool review = false}) {
    if (_disposed) return;
    final changed = _standing[peer.panelId] != standing ||
        _review.contains(peer.panelId) != review;
    _standing[peer.panelId] = standing;
    review ? _review.add(peer.panelId) : _review.remove(peer.panelId);
    if (changed) notifyListeners();
  }

  // --- this panel's versions -------------------------------------------------

  void _changed() {
    if (!cluster.enabled || _disposed) return;
    _settling?.cancel();
    _settling = Timer(settle, () => unawaited(_publish()));
  }

  /// Sends what changed here to every other panel. A panel that does not get
  /// it now catches up at a later heartbeat.
  Future<void> _publish() async {
    if (!cluster.enabled || _asking) return;
    await _queue.run(_record);
    // Another panel's change can come in first and make this one a version.
    if (!_unsent) return;
    unawaited(cluster.beat());
    await _push();
  }

  /// Makes the panel's present content a version if it is a new one. TRUE when
  /// it was.
  Future<bool> _record() async {
    var state = _state;
    final now = content.clusterContent();
    final hash = canonicalHash(now);
    if (state == null) {
      final json = await store.load();
      final stored = ContentHistory.fromJson(json);
      state = stored != null && _lostSince(stored.content, now) ? null : stored;
      if (json['seen'] case final String seen when state != null) _seen = seen;
    }
    if (state != null && hash == _seen) {
      _state = state;
      return false;
    }
    final at = _clock();
    await _keep(ContentHistory.of(
        ContentVersion((state?.version.seq ?? 0) + 1, hash, cluster.panelId,
            author(), at),
        now,
        state?.known ?? const [],
        state?.contents ?? const {},
        {
          ...?state?.deleted,
          if (state != null)
            for (final path in removedPaths(state.content, now))
              path: at.millisecondsSinceEpoch,
        },
        at), hash);
    return _unsent = true;
  }

  /// A store that came up empty lost its content; nobody deleted it. Such a
  /// panel starts over and gets everything back instead of telling the others
  /// to delete it too.
  static bool _lostSince(
      Map<String, Object?> before, Map<String, Object?> now) {
    bool empty(Map<String, Object?> content, String part) =>
        ((content[part] as Map?) ?? const {}).isEmpty;
    return ['layouts', 'localization']
        .any((part) => empty(now, part) && !empty(before, part));
  }

  /// [seen] is the hash of this panel's content as [state] accounts for it. It
  /// is never taken here: an edit made by now is not in [state] yet.
  Future<void> _keep(ContentHistory state, String seen) async {
    _state = state;
    _seen = seen;
    try {
      await store.save({...state.toJson(), 'seen': _seen});
    } on Object catch (error) {
      // Without its history the panel only merges more carefully next time.
      debugPrint('[Fraktal/Cluster] stage=content-history-failed '
          'error=${error.runtimeType}');
    }
  }

  // --- serving ---------------------------------------------------------------

  Future<ClusterReply> _serve(ClusterRequest request) async {
    if (request.method == 'GET') {
      final state = _state;
      if (state == null) return const ClusterReply(503, null);
      return ClusterReply(
          200,
          request.uri.queryParameters['have'] == state.version.id
              ? {
                  'format': kClusterContentFormat,
                  'version': state.version.toJson(),
                }
              : ContentOffer.json(state));
    }
    if (request.method != 'POST') return const ClusterReply(405, null);
    final peer = cluster.otherPanels
        .where((row) => row.panelId == request.sender)
        .firstOrNull;
    if (peer == null) return const ClusterReply(403, null);
    final Object? body;
    try {
      body = jsonDecode(utf8.decode(request.body));
    } on FormatException {
      return const ClusterReply(400, {'error': 'peer.malformed'});
    }
    if (body is! Map) return const ClusterReply(400, {'error': 'peer.malformed'});
    if (_asking) return ClusterReply(200, {'result': _Step.waiting.name});
    // Queued: it may ask the sender for images. The sender does not hold its
    // own queue while it sends, so the two cannot wait for each other.
    final offer = body;
    final step = await _queue.run(() => _take(peer, offer));
    return ClusterReply(200, {'result': step.name});
  }

  // --- asking ----------------------------------------------------------------

  Future<void> _push() {
    _unsent = false;
    return cluster.forEachPeer(_pushTo);
  }

  Future<void> _pushTo(HmiPanel peer) async {
    final state = _state;
    if (state == null) return;
    final answer = await cluster
        .request(peer, 'POST', '/content', json: ContentOffer.json(state));
    final json = answer.json;
    final result = _Step.values
        .where((step) => json is Map && step.name == json['result'])
        .firstOrNull;
    if (answer.status == 409) {
      _note(peer, ContentStanding.off);
    } else if (answer.status == 403) {
      _note(peer, ContentStanding.waiting);
    } else if (result == _Step.ahead) {
      await syncWith(peer);
    } else {
      // Not a review of ours: the question is on that panel.
      _note(peer, result?.standing ?? ContentStanding.failed,
          review: result == _Step.waiting && _review.contains(peer.panelId));
    }
  }

  /// Takes what [peer] has and this panel has not.
  Future<void> syncWith(HmiPanel peer) async {
    if (_asking) return;
    final send = await _queue.run(() async {
      final isNew = await _record();
      final offer = await _ask(peer);
      final step = offer == null ? null : await _take(peer, offer);
      // Both had changed and were brought together here.
      final merged = step == _Step.applied &&
          _state!.version.id != ContentVersion.fromJson(offer!['version']).id;
      // A gateway cannot ask for what it lacks, a panel does so by itself.
      if (cluster.viaGateway) {
        return merged || step == _Step.ahead || step == null && _empty;
      }
      // Changed while this panel was away, or before it joined.
      return isNew || merged;
    });
    if (send) await _push();
  }

  /// The gateway answered that it holds nothing yet.
  bool _empty = false;

  Future<Map<Object?, Object?>?> _ask(HmiPanel peer) async {
    final answer = await cluster.request(
        peer, 'GET', '/content?have=${_state!.version.id}');
    if (answer.status == 409) {
      _note(peer, ContentStanding.off);
      return null;
    }
    _empty = answer.status == 503;
    final json = answer.json;
    // Not ready yet: ask again at the next heartbeat.
    return answer.status == 200 && json is Map ? json : null;
  }

  /// One offer taken into this panel. Runs inside the queue.
  Future<_Step> _take(HmiPanel peer, Map<Object?, Object?> offer) =>
      _untilUnchanged(() => _takeOnce(peer, offer));

  /// Runs [step] again when this panel's content was changed while it ran, so
  /// that the change is brought in instead of being overwritten.
  static Future<T> _untilUnchanged<T>(Future<T> Function() step) async {
    while (true) {
      try {
        return await step();
      } on ClusterContentChanged {
        continue;
      }
    }
  }

  Future<_Step> _takeOnce(HmiPanel peer, Map<Object?, Object?> offer) async {
    await _record();
    final draft = _Draft(_state!);
    var step = await _tryStep(draft, peer, offer);
    if (!await _finish(draft)) step = _Step.failed;
    _note(peer, step.standing, review: step == _Step.review);
    return step == _Step.review ? _Step.waiting : step;
  }

  /// Shows and stores [draft]. FALSE when that was refused. Throws
  /// [ClusterContentChanged] when this panel was changed since [_record].
  Future<bool> _finish(_Draft draft) async {
    if (identical(draft.state, _state)) return true;
    var seen = _seen;
    if (draft.from case (final peer, final version)?) {
      try {
        seen = await content.applyClusterContent(
            draft.state.content, draft.blobs,
            replaces: seen,
            author: version.author,
            comment: localization
                .resolve('std.panels.revisionFrom', {'name': peer.name}));
      } on ClusterContentChanged {
        rethrow;
      } on Object catch (error) {
        debugPrint('[Fraktal/Cluster] stage=content-not-stored error=$error');
        return false;
      }
    }
    await _keep(draft.state, seen);
    return true;
  }

  Future<_Step> _tryStep(
      _Draft draft, HmiPanel peer, Map<Object?, Object?> offer,
      [ReviewAsk? ask]) async {
    try {
      return await _step(draft, peer, offer, ask);
    } on _Declined {
      rethrow;
    } on Object catch (error) {
      debugPrint('[Fraktal/Cluster] stage=content-refused '
          'peer=${peer.panelId} error=$error');
      return _Step.failed;
    }
  }

  Future<_Step> _step(_Draft draft, HmiPanel peer, Map<Object?, Object?> json,
      ReviewAsk? ask) async {
    if (json['format'] != kClusterContentFormat) return _Step.otherVersion;
    final mine = draft.state;
    final theirVersion = ContentVersion.fromJson(json['version']);
    if (theirVersion.id == mine.version.id) return _Step.same;
    if (mine.known.contains(theirVersion.id)) return _Step.ahead;
    // Another panel's version was taken since this was asked.
    if (json['content'] == null) return _Step.waiting;
    final offer = ContentOffer.fromJson(json);

    final now = _clock();
    ContentHistory next(ContentVersion version, Map<String, Object?> content,
            [Map<String, int> removed = const {}]) =>
        mine.joined(offer, version, content, now, removed);

    final theirHash = canonicalHash(offer.content);
    if (theirHash == canonicalHash(mine.content)) {
      // The same content by two ways: from here on both ways are its past.
      draft.state = next(
          theirVersion.seq > mine.version.seq ? theirVersion : mine.version,
          mine.content);
      return _Step.same;
    }
    if (_draftOpen) return _Step.waiting;

    for (final MapEntry(:key, :value)
        in content.missingClusterBlobs(offer.content).entries) {
      if (draft.blobs.containsKey(key)) continue;
      final bytes =
          await cluster.findMedia(key, maxBytes: value, from: [peer]);
      if (bytes == null) return _Step.failed;
      draft.blobs[key] = bytes;
    }

    final related = mine.known.any(offer.known.contains);
    if (offer.known.contains(mine.version.id) ||
        // What a browser keeps by itself is a copy of what its gateway holds
        // (§4.4). Only the ADMIN who switches on brings the two together.
        cluster.viaGateway && !related && ask == null && !_joining) {
      draft
        ..state = next(theirVersion, offer.content)
        ..from = (peer, theirVersion);
      return _Step.applied;
    }

    final base = mine.known
        .where((id) =>
            offer.known.contains(id) && mine.contents.containsKey(id))
        .firstOrNull;
    String? check(Map<String, Object?> merged) {
      try {
        content.checkClusterContent(merged, draft.blobs);
        return null;
      } on ClusterContentInvalid catch (invalid) {
        return invalid.path;
      }
    }

    final review = ContentReview(
        peer,
        mine.version,
        theirVersion,
        mine.content,
        offer.content,
        (choices, whole) => mergeContent(
            base: base == null ? null : mine.contents[base],
            mine: mine.content,
            theirs: offer.content,
            deleted: {...mine.deleted.keys, ...offer.deleted.keys},
            choices: choices,
            whole: whole,
            mineFirst: cluster.panelId.compareTo(peer.panelId) < 0),
        check,
        (tab) => content.clusterTab(tab, draft.blobs),
        (sha) => draft.blobs[sha] ?? content.clusterBlob(sha));
    var resolution = review.resolve(const {}, const {});
    if (!resolution.complete) {
      if (ask == null) return _Step.review;
      final answered = await ask(review);
      if (answered == null || !answered.complete) throw const _Declined();
      resolution = answered;
    }
    final merged = resolution.result.content;
    final hash = canonicalHash(merged);
    draft
      ..state = next(
          // Nothing of this panel's was left to add: that is the other's
          // version.
          hash == theirHash
              ? theirVersion
              : ContentVersion(
                  math.max(mine.version.seq, theirVersion.seq) + 1,
                  hash,
                  cluster.panelId,
                  author(),
                  now),
          merged,
          {
            for (final before in [mine.content, offer.content])
              for (final path in removedPaths(before, merged))
                path: now.millisecondsSinceEpoch,
          })
      ..from = (peer, theirVersion);
    return _Step.applied;
  }

  // --- joining and reviewing -------------------------------------------------

  /// Brings this panel together with every panel that answers, one after the
  /// other in panel-id order, and asks what cannot be decided by itself. The
  /// result then goes to all of them. FALSE when the ADMIN declined: what this
  /// panel shows is then as it was before.
  Future<bool> reconcile(ReviewAsk ask) async {
    if (_asking) return false;
    _asking = true;
    try {
      final done = await _queue.run(() => _untilUnchanged(() async {
        await _record();
        final draft = _Draft(_state!);
        final steps = <(HmiPanel, _Step)>[];
        try {
          for (final peer in cluster.otherPanels) {
            try {
              final offer = await _ask(peer);
              if (offer == null) continue;
              steps.add((peer, await _tryStep(draft, peer, offer, ask)));
            } on ClusterException {
              continue; // away: listed as such, never waited for
            }
          }
        } on _Declined {
          return false;
        }
        final stored = await _finish(draft);
        for (final (peer, step) in steps) {
          _note(peer, stored ? step.standing : ContentStanding.failed);
        }
        return stored;
      }));
      if (!done) return false;
    } finally {
      _asking = _joining = false;
      // An edit made meanwhile was not published.
      _changed();
    }
    unawaited(cluster.beat());
    await _push();
    return true;
  }

  /// Switched on, and [reconcile] has not run yet.
  bool _joining = false;

  /// Holds the automatic exchange while the panel is switching on, so that
  /// [reconcile] is the first to look at the others. [join] gives the refusal,
  /// or '' when it is on.
  Future<String> whileJoining(Future<String> Function() join) async {
    _asking = true;
    try {
      final refusal = await join();
      _joining = refusal.isEmpty;
      return refusal;
    } finally {
      _asking = false;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _settling?.cancel();
    content.removeListener(_changed);
    localization.removeListener(_changed);
    super.dispose();
  }
}

/// What came of one offer.
enum _Step {
  same(ContentStanding.inStep),
  applied(ContentStanding.inStep),

  /// The panel asked already has it, and more.
  ahead(ContentStanding.inStep),
  waiting(ContentStanding.waiting),

  /// [waiting], for an answer on this panel.
  review(ContentStanding.waiting),
  otherVersion(ContentStanding.otherVersion),
  failed(ContentStanding.failed);

  const _Step(this.standing);
  final ContentStanding standing;
}
