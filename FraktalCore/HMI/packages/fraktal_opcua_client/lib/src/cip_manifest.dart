library;

import 'dart:convert';
import 'dart:typed_data';

import 'cip_read_coherence.dart';
import 'cip_template.dart';

const _limit = 100000;
const _typeColumns = {
  'TypeName',
  'MemberName',
  'LogicalType',
  'LowerBound',
  'ElementCount',
  'CountMember',
  'EffectiveAccess'
};
const _bindingColumns = {'SourceSymbol', 'TargetRoot'};
const _serviceColumns = {
  'Kind',
  'Version',
  'BuildRevision',
  'RequestSymbol',
  'RequestMember',
  'ResponseSymbol'
};
const _productColumns = {'SourceSymbol', 'CoreType', 'CanonicalRoot'};
const _commandText = {
  'RootSymbol',
  'PayloadSymbol',
  'ArgumentsMember',
  'CommitSymbol',
  'ResponseSymbol',
  'StatusSymbol',
  'ReadRole',
  'CapabilitiesSymbol',
  'KeysSymbol'
};
const _commandColumns = {
  ..._commandText,
  'Version',
  'ConnectionBytes',
  'MaximumPayloadBytes',
  'CapabilitiesCount',
  'KeysCount'
};
const _operationColumns = {
  'Kind',
  'Supported',
  'RequiresSetStage',
  'RefusalKey'
};
const _coherenceColumns = {
  'CanonicalPrefix',
  'RevisionSymbol',
  'Protocol',
  'MutationPeriodUs'
};
const _readServiceColumns = {'Kind', 'Version', 'RootSymbol', 'CanonicalRoot'};
const _ownerColumns = {
  'CanonicalPrefix',
  'MembersJson',
  'RevisionSymbol',
  'ProgressSymbol',
  'Protocol',
  'MinimumUpdateIntervalUs',
  'MaximumProofWindowUs'
};
const _hostText = {
  'RootSymbol',
  'RequestSymbol',
  'ChunkMember',
  'CommitSymbol',
  'ReplySymbol',
  'CanonicalRoot'
};
const _hostColumns = {
  ..._hostText,
  'Service',
  'Version',
  'MaximumChunkBytes',
  'ConnectionBytes',
  'AccessGate'
};
const _logical = {
  '',
  'BOOL',
  'ENUM',
  'DURATION',
  'TIMESTAMP',
  'BITSTRING32',
  'UINT16'
};
const _access = {'', 'Read Only', 'Read/Write'};
final _identifier = RegExp(r'^[A-Za-z_][A-Za-z0-9_]{0,39}$');
final _path = RegExp(
    r'^[A-Za-z_][A-Za-z0-9_]*(?:\[\*\])?(?:/[A-Za-z_][A-Za-z0-9_]*(?:\[\*\])?)+$');

bool _sameKeys(Map value, Set<String> keys) =>
    value.length == keys.length && value.keys.every(keys.contains);
void _require(bool condition, String message) {
  if (!condition) throw FormatException(message);
}

bool _int(Object? value, int low, int high) =>
    value is int && value >= low && value <= high;
bool _name(Object? value) => value is String && _identifier.hasMatch(value);

final _crcTable = List<int>.generate(256, (entry) {
  var value = entry;
  for (var bit = 0; bit < 8; bit++) {
    value = (value >> 1) ^ ((value & 1) == 0 ? 0 : 0xedb88320);
  }
  return value;
}, growable: false);

/// IEEE CRC-32, with the same unsigned result as Python zlib.crc32.
String cipCrc32(List<int> raw) {
  var crc = 0xffffffff;
  for (final byte in raw) {
    _require(byte >= 0 && byte <= 255, 'Invalid CRC image byte.');
    // Unsigned: on the web, bitwise operands are signed 32-bit, and `>>`
    // would sign-extend once the top bit is set.
    crc = (crc >>> 8) ^ _crcTable[(crc ^ byte) & 255];
  }
  return ((crc ^ 0xffffffff) & 0xffffffff)
      .toRadixString(16).padLeft(8, '0').toUpperCase();
}

/// V6.13 derived DINTs outside the digest: the revision derived from it (D7)
/// and the fragment revision the controller bumps at runtime (D8).
const cipNativeDerived = ['ConfigRevision', 'FragmentRevision'];

/// V6.13 D7/D8: exclude ContentHash storage and the derived revision DINTs.
/// Every offset and the string's complete padded storage come from Templates.
String cipNativeDigest(List<int> raw, int handle, Map<int, CipTemplate> templates) {
  final header = templates[handle];
  _require(header != null && raw.length == header.byteSize,
      'Native image differs from its Template size.');
  final hashes = header!.members.where((m) => m.name == 'ContentHash').toList();
  final derived = [
    for (final name in cipNativeDerived) header.members.where((m) => m.name == name).toList()
  ];
  _require(hashes.length == 1 && hashes.single.isStructure && !hashes.single.isArray &&
      hashes.single.info == 0 &&
      derived.every((d) => d.length == 1 && d.single.code == 0xc4 && d.single.info == 0),
      'Invalid native digest exclusions.');
  final hash = hashes.single;
  final text = templates[hash.handle];
  final width = text?.stringByteCapacity;
  _require(text != null && width != null && width > 0 &&
      text.byteSize == ((width + 7) ~/ 4) * 4 &&
      text.members[0].code == 0xc4 && text.members[0].info == 0 && text.members[0].offset == 0 &&
      text.members[1].code == 0x20c2 && text.members[1].offset == 4,
      'Native digest requires one exact StringFamily.');
  final spans = [
    (hash.offset, hash.offset + text!.byteSize),
    for (final d in derived) (d.single.offset, d.single.offset + 4),
  ];
  for (var i = 0; i < spans.length; i++) {
    _require(spans[i].$1 >= 0 && spans[i].$2 <= raw.length,
        'Native digest exclusions overlap or exceed the image.');
    for (var j = i + 1; j < spans.length; j++) {
      _require(spans[i].$2 <= spans[j].$1 || spans[j].$2 <= spans[i].$1,
          'Native digest exclusions overlap or exceed the image.');
    }
  }
  final image = Uint8List.fromList(raw);
  for (final (start, end) in spans) {
    image.fillRange(start, end, 0);
  }
  return cipCrc32(image);
}

Object? _freeze(Object? value) {
  if (value is Map)
    return Map<String, Object?>.unmodifiable(
        {for (final e in value.entries) e.key as String: _freeze(e.value)});
  if (value is List) return List<Object?>.unmodifiable(value.map(_freeze));
  return value;
}

/// Exact validated V6.4–V6.8/V6.10/V6.11 wire metadata. A live session additionally
/// requires V6.7; older recorded captures are supported only for logical replay
/// tests. V6.11 host-service rows are validated and hashed but never used here:
/// the HMI writes through the command binding only.
final class CipManifest {
  final Map<String, Object?> document;
  CipManifest._(this.document);
  int get minor => document['schemaMinor'] as int;
  String get contentHash => document['contentHash'] as String;
  int get revision => document['configRevision'] as int;
  int get fragmentRevision => document['fragmentRevision'] as int;
  List<Map<String, Object?>> rows(String name) => [
        for (final row in document[name] as List? ?? const [])
          Map<String, Object?>.from(row as Map)
      ];
  late final List<CipReadCoherenceBinding> coherence = List.unmodifiable([
    for (final row in rows('readCoherenceBindings'))
      CipReadCoherenceBinding(row['CanonicalPrefix'] as String,
          row['RevisionSymbol'] as String, row['MutationPeriodUs'] as int)
  ]);
  late final List<CipReadCoherenceBinding> ownerCoherence = List.unmodifiable([
    for (final row in rows('ownerReadBindings'))
      CipReadCoherenceBinding(
          row['CanonicalPrefix'] as String,
          row['RevisionSymbol'] as String,
          row['MinimumUpdateIntervalUs'] as int,
          protocol: 2,
          progressSymbol: row['ProgressSymbol'] as String,
          proofWindowUs: row['MaximumProofWindowUs'] as int,
          members: List<String>.from(
              jsonDecode(row['MembersJson'] as String) as List))
  ]);

  CipReadCoherenceBinding bindingFor(String path) {
    final owners = ownerCoherence.where((b) => b.covers(path)).toList();
    if (owners.length > 1)
      throw const FormatException('Conflicting owner-read selection.');
    if (owners.isNotEmpty) return owners.single;
    return coherence.singleWhere((b) => b.covers(path));
  }

  static bool looksLike(Set<String> names) => names.containsAll({
        'Magic',
        'SchemaMajor',
        'SchemaMinor',
        'PublicationStage',
        'Valid',
        'Truncated',
        'ContentHash',
        'ConfigRevision',
        'LegacyContentHash',
        'TypeAnnotationsCount',
        'TypeAnnotationsCapacity'
      });

  factory CipManifest.fromImage(Uint8List raw, int handle, CipTemplateDecoder decoder) {
    final record = Map<String, Object?>.from(decoder.decode(handle, raw) as Map);
    return CipManifest.fromPhysical(record, imageDigest: record['SchemaMinor'] == 13
        ? cipNativeDigest(raw, handle, decoder.templates) : null);
  }

  factory CipManifest.fromPhysical(Map<String, Object?> input, {String? imageDigest}) {
    final record = Map<String, Object?>.from(input);
    final minor = record['SchemaMinor'];
    _require(
        (const {4, 5, 6, 7, 8, 10, 11, 12, 13}.contains(minor) && minor is int) &&
            record['Magic'] == 0x46524b36,
        'Unsupported canonical manifest.');
    final version = minor as int;
    if (version == 13) {
      bool empty(Object? value) => value == '' || value == false || value == 0 ||
          value is List && value.every(empty) || value is Map && value.values.every(empty);
      for (final key in record.keys.toList()) {
        if (!key.endsWith('Count')) continue;
        final name = key.substring(0, key.length - 5);
        if (!record.containsKey('${name}Capacity')) continue;
        final count = record[key], capacity = record['${name}Capacity'];
        final rows = record[name] ?? const [];
        _require(count is int && capacity is int && count >= 0 && count <= capacity &&
            capacity <= _limit && rows is List && rows.length == capacity,
            'Invalid V6.13 table count/capacity.');
        _require((rows as List).skip(count as int).every(empty),
            'V6.13 rows past Count must be empty.');
        record['${name}Capacity'] = count;
        if (count == 0) { record.remove(name); }
        else { record[name] = rows.take(count).toList(); }
      }
    }
    final expected = <String>{
      'Magic',
      'SchemaMajor',
      'SchemaMinor',
      'PublicationStage',
      'Valid',
      'Truncated',
      'ContentHash',
      'ConfigRevision',
      'LegacyContentHash',
      'FragmentRevision'
    };
    List<Object?> table(
        String name, Set<String> columns, int minimum, int maximum,
        {bool always = false}) {
      expected.addAll({name + 'Count', name + 'Capacity'});
      final count = record[name + 'Count'],
          capacity = record[name + 'Capacity'];
      _require(
          _int(count, minimum, maximum) && capacity == count && capacity is int,
          'Invalid $name allocation.');
      if ((count as int) > 0 || always && version != 13) expected.add(name);
      final rows = record[name] ?? const [];
      _require(rows is List && rows.length == count,
          'Invalid $name physical count.');
      for (final row in rows as List)
        _require(row is Map && _sameKeys(row, columns), 'Invalid $name row.');
      return List<Object?>.from(rows);
    }

    final normalized = <String, Object?>{
      'schemaMajor': record['SchemaMajor'],
      'schemaMinor': version,
      'publicationStage': record['PublicationStage'],
      'valid': record['Valid'],
      'truncated': record['Truncated'],
      'contentHash': record['ContentHash'],
      'configRevision': record['ConfigRevision'],
      'legacyContentHash': record['LegacyContentHash'],
      'fragmentRevision': record['FragmentRevision'],
      'bindings': table('Bindings', _bindingColumns, 0, 1024),
      'services': table('Services', _serviceColumns, 0, 16),
      'typeAnnotations':
          table('TypeAnnotations', _typeColumns, 1, _limit, always: true),
      'pathExceptions':
          table('PathExceptions', {'CanonicalPath', 'Indices'}, 0, _limit),
      if (version >= 5)
        'dataProducts': table('DataProducts', _productColumns, 0, 1024),
      if (version >= 6)
        'commandBindings':
            table('CommandBindings', _commandColumns, 1, 1024, always: true),
      if (version >= 6)
        'commandOperations':
            table('CommandOperations', _operationColumns, 39, 39, always: true),
      if (version >= 7)
        'readCoherenceBindings': table(
            'ReadCoherenceBindings', _coherenceColumns, 1, 1024,
            always: true),
      if (version >= 8)
        'readServices':
            table('ReadServices', _readServiceColumns, version == 13 ? 0 : 1, 1024, always: true),
      if (version >= 10)
        'ownerReadBindings':
            table('OwnerReadBindings', _ownerColumns, 1, 1024, always: true),
      if (version >= 11)
        'hostServiceBindings': table(
            'HostServiceBindings', _hostColumns, version == 13 ? 0 : 1, 1024,
            always: true),
    };
    _require(
        _sameKeys(record, expected), 'Unexpected canonical manifest member.');
    return CipManifest.fromNormalized(normalized, imageDigest: imageDigest);
  }

  factory CipManifest.fromNormalized(Map<String, Object?> input, {String? imageDigest}) {
    // Own a deep copy: caller mutation must not change negotiated publication.
    final d = Map<String, Object?>.from(jsonDecode(jsonEncode(input)) as Map);
    final minor = d['schemaMinor'];
    _require(
        d['schemaMajor'] == 6 &&
            minor is int &&
            const {4, 5, 6, 7, 8, 10, 11, 12, 13}.contains(minor) &&
            d['valid'] == true &&
            d['truncated'] == false &&
            _int(d['publicationStage'], 2, 0x7fffffff) &&
            _int(d['fragmentRevision'], 0, 0x7fffffff),
        'Invalid manifest version/state.');
    final version = minor as int;
    if (version >= 12)
      _require((d['services'] as List).isEmpty, 'V6.12 requires empty services.');
    final keys = <String>{
      'schemaMajor',
      'schemaMinor',
      'publicationStage',
      'valid',
      'truncated',
      'contentHash',
      'configRevision',
      'legacyContentHash',
      'fragmentRevision',
      'bindings',
      'services',
      'typeAnnotations',
      'pathExceptions',
      if (version >= 5) 'dataProducts',
      if (version >= 6) ...['commandBindings', 'commandOperations'],
      if (version >= 7) 'readCoherenceBindings',
      if (version >= 8) 'readServices',
      if (version >= 10) 'ownerReadBindings',
      if (version >= 11) 'hostServiceBindings'
    };
    _require(_sameKeys(d, keys), 'Unexpected normalized manifest field.');
    List<Map> table(String key, Set<String> columns, int minimum, int maximum) {
      final value = d[key];
      _require(
          value is List && value.length >= minimum && value.length <= maximum,
          'Invalid $key count.');
      return [
        for (final row in value as List)
          if (row is Map && _sameKeys(row, columns))
            row
          else
            throw FormatException('Invalid $key columns.')
      ];
    }

    final pairs = <String>{};
    for (final row in table('typeAnnotations', _typeColumns, 1, _limit)) {
      final lower = row['LowerBound'], count = row['ElementCount'];
      _require(
          _name(row['TypeName']) &&
              _name(row['MemberName']) &&
              pairs.add('${row['TypeName']}/${row['MemberName']}') &&
              _logical.contains(row['LogicalType']) &&
              _access.contains(row['EffectiveAccess']) &&
              _int(lower, -0x80000000, 0x7fffffff) &&
              _int(count, 0, _limit) &&
              (count != 0 || lower == 0) &&
              row['CountMember'] is String &&
              (row['CountMember'] == '' ||
                  _name(row['CountMember']) && count != 0) &&
              (row['LogicalType'] != '' ||
                  row['EffectiveAccess'] != '' ||
                  count != 0),
          'Invalid type annotation.');
    }
    final paths = <String>{};
    for (final row
        in table('pathExceptions', {'CanonicalPath', 'Indices'}, 0, _limit)) {
      final path = row['CanonicalPath'];
      _require(
          path is String &&
              _path.hasMatch(path) &&
              utf8.encode(path).length <= 255 &&
              paths.add(path) &&
              row['Indices'] is String,
          'Invalid path exception.');
      final indices = jsonDecode(row['Indices'] as String);
      _require(
          indices is List &&
              indices.every((i) => _int(i, 0, _limit - 1)) &&
              [
                for (var i = 1; i < indices.length; i++)
                  indices[i] > indices[i - 1]
              ].every((v) => v),
          'Invalid path index selection.');
    }
    final sources = <String>{};
    for (final row in table('bindings', _bindingColumns, 0, 1024)) {
      _require(
          row.values.every((v) =>
                  v is String &&
                  RegExp(r'^[A-Za-z_][A-Za-z0-9_]{0,79}$').hasMatch(v)) &&
              sources.add(row['SourceSymbol'] as String) &&
              row['SourceSymbol'] != row['TargetRoot'],
          'Invalid fragment binding.');
    }
    final kinds = <int>{};
    for (final row in table('services', _serviceColumns, 0, 16)) {
      _require(
          _int(row['Kind'], 1, version >= 6 ? 3 : 2) &&
              kinds.add(row['Kind'] as int) &&
              row['Version'] == 1 &&
              _int(row['BuildRevision'], 1, 0x7fffffff) &&
              ['RequestSymbol', 'RequestMember', 'ResponseSymbol'].every((k) =>
                  row[k] is String &&
                  RegExp(r'^[A-Za-z_][A-Za-z0-9_]{0,79}$')
                      .hasMatch(row[k] as String)),
          'Invalid service descriptor.');
    }
    if (version >= 5) {
      sources.clear();
      final roots = <String>{};
      for (final row in table('dataProducts', _productColumns, 0, 1024)) {
        final root = row['CanonicalRoot'];
        _require(
            _name(row['SourceSymbol']) &&
                _name(row['CoreType']) &&
                sources.add(row['SourceSymbol'] as String) &&
                root is String &&
                _path.hasMatch(root) &&
                !root.contains('[') &&
                utf8.encode(root).length <= 255 &&
                !roots.any((old) =>
                    root == old ||
                    root.startsWith('$old/') ||
                    old.startsWith('$root/')),
            'Invalid data product.');
        roots.add(root as String);
      }
    }
    if (version >= 6) {
      final roots = <String>{}, endpoints = <String>{};
      for (final row in table('commandBindings', _commandColumns, 1, 1024)) {
        _require(
            (_commandColumns.difference(_commandText))
                    .every((k) => row[k] is int) &&
                row['Version'] == 1 &&
                row['ReadRole'] == 'CommandOnly' &&
                _int(row['ConnectionBytes'], 500, 4000) &&
                _int(row['MaximumPayloadBytes'], 1,
                    (row['ConnectionBytes'] as int) - 256) &&
                _int(row['CapabilitiesCount'], 0, _limit) &&
                _int(row['KeysCount'], 1, _limit) &&
                _commandText
                    .difference({'ReadRole', 'CapabilitiesSymbol'}).every(
                        (k) => _name(row[k])) &&
                (row['CapabilitiesCount'] == 0
                    ? row['CapabilitiesSymbol'] == ''
                    : _name(row['CapabilitiesSymbol'])) &&
                roots.add(row['RootSymbol'] as String),
            'Invalid command binding.');
        final selected = [
          for (final k in ['PayloadSymbol', 'CommitSymbol', 'ResponseSymbol'])
            row[k] as String
        ];
        _require(
            selected.toSet().length == 3 &&
                !selected.contains(row['RootSymbol']) &&
                selected.every(endpoints.add),
            'Duplicate command endpoint.');
      }
      var kind = 0;
      for (final row in table('commandOperations', _operationColumns, 39, 39)) {
        _require(
            row['Kind'] == kind++ &&
                row['Kind'] is int &&
                row['Supported'] is bool &&
                row['RequiresSetStage'] is bool &&
                row['RefusalKey'] is String &&
                utf8.encode(row['RefusalKey'] as String).length <= 255 &&
                ((row['RefusalKey'] as String).isEmpty ==
                    (row['Supported'] == true)) &&
                (row['RequiresSetStage'] != true || row['Supported'] == true),
            'Invalid command operation inventory.');
      }
    }
    if (version >= 7) {
      final roots = <String>{};
      for (final row
          in table('readCoherenceBindings', _coherenceColumns, 1, 1024)) {
        _require(
            row['Protocol'] == 1 &&
                row['Protocol'] is int &&
                row['CanonicalPrefix'] is String &&
                utf8.encode(row['CanonicalPrefix'] as String).length <= 255 &&
                row['RevisionSymbol'] is String &&
                row['MutationPeriodUs'] is int,
            'Invalid coherence descriptor.');
        final b = CipReadCoherenceBinding(row['CanonicalPrefix'] as String,
            row['RevisionSymbol'] as String, row['MutationPeriodUs'] as int);
        _require(
            !roots.any((old) =>
                b.covers(old) ||
                old == b.canonicalPrefix ||
                b.canonicalPrefix.startsWith('$old/')),
            'Overlapping coherence scope.');
        roots.add(b.canonicalPrefix);
      }
    }
    if (version >= 8) {
      final roots = <String>{}, products = <String>{};
      for (final row in table('readServices', _readServiceColumns, version == 13 ? 0 : 1, 1024)) {
        _require(
            row['Kind'] == 1 &&
                row['Version'] == 1 &&
                row['Kind'] is int &&
                row['Version'] is int &&
                _name(row['RootSymbol']) &&
                roots.add(row['RootSymbol'] as String) &&
                row['CanonicalRoot'] is String &&
                products.add(row['CanonicalRoot'] as String) &&
                (d['dataProducts'] as List).any(
                    (p) => (p as Map)['CanonicalRoot'] == row['CanonicalRoot']),
            'Invalid read service descriptor.');
      }
    }
    // Python fraktal_ab_host_service_binding.bindings, rule for rule.
    final rings = <String>{};
    if (version >= 11) {
      final seen = <String>{}, owners = <String, String>{};
      final shared = <String, String>{};
      final commandRoots = {
        for (final r in d['commandBindings'] as List)
          (r as Map)['RootSymbol'] as String
      };
      const endpoints = [
        'RequestSymbol',
        'ChunkMember',
        'CommitSymbol',
        'ReplySymbol'
      ];
      for (final row in table('hostServiceBindings', _hostColumns, version == 13 ? 0 : 1, 1024)) {
        // H-29 (owner, 2026-12-02): V6.13 keeps LegacyContentHash empty, and
        // the host services key their revision and cursor on it, so a native
        // record publishes no host-service binding until a later minor does.
        _require(version != 13,
            'A V6.13 manifest publishes no host-service bindings.');
        _require(
            _hostColumns.difference(_hostText).every((k) => row[k] is int) &&
                _hostText.every((k) => row[k] is String) &&
                row['Version'] == 1 &&
                _int(row['Service'], 1, 4) &&
                _name(row['RootSymbol']) &&
                commandRoots.contains(row['RootSymbol']) &&
                seen.add('${row['RootSymbol']}/${row['Service']}'),
            'Invalid host-service binding.');
        final root = row['RootSymbol'] as String;
        if (row['Service'] == 4) {
          // HostEvents: a read-only canonical ring, no writable state.
          _require(
              endpoints.every((k) => row[k] == '') &&
                  row['MaximumChunkBytes'] == 0 &&
                  row['ConnectionBytes'] == 0 &&
                  row['AccessGate'] == -1 &&
                  row['CanonicalRoot'] == '$root/HostEvents',
              'Host events advertise only their read-only ring.');
          rings.add(row['CanonicalRoot'] as String);
          continue;
        }
        final names = [for (final k in endpoints) row[k] as String];
        _require(
            names.every(_name) &&
                {...names, root}.length == 5 &&
                _int(row['ConnectionBytes'], 500, 4000) &&
                _int(row['MaximumChunkBytes'], 1,
                    (row['ConnectionBytes'] as int) - 256) &&
                row['CanonicalRoot'] == '' &&
                _int(row['AccessGate'], -1, 11) &&
                (row['Service'] == 3 || row['AccessGate'] == -1),
            'Invalid host-service endpoint, bound or gate.');
        final ingress = [
          ...names,
          row['MaximumChunkBytes'],
          row['ConnectionBytes']
        ].join('|');
        _require(shared.putIfAbsent(root, () => ingress) == ingress,
            'Host services of one root must share one ingress.');
        for (final name in [names[0], names[2], names[3]])
          _require(owners.putIfAbsent(name, () => root) == root,
              'Host-service endpoint shared between roots.');
      }
      _require(!owners.keys.any(shared.containsKey),
          'Host-service endpoint collides with a root.');
    }
    if (version >= 10) {
      final selected = <String>[], revisions = <String>{};
      final views = {
        for (final r in d['readServices'] as List)
          (r as Map)['CanonicalRoot'] as String,
        ...rings
      };
      for (final row in table('ownerReadBindings', _ownerColumns, 1, 1024)) {
        _require(
            row['CanonicalPrefix'] is String &&
                utf8.encode(row['CanonicalPrefix'] as String).length <= 255 &&
                row['MembersJson'] is String &&
                utf8.encode(row['MembersJson'] as String).length <= 255 &&
                _name(row['RevisionSymbol']) &&
                _name(row['ProgressSymbol']) &&
                row['Protocol'] is int &&
                row['Protocol'] == 2 &&
                row['MinimumUpdateIntervalUs'] is int &&
                row['MaximumProofWindowUs'] is int &&
                revisions.add(row['RevisionSymbol'] as String),
            'Invalid owner-read descriptor.');
        final members = jsonDecode(row['MembersJson'] as String);
        _require(
            members is List &&
                members.every((m) => m is String) &&
                members.length == members.toSet().length,
            'Invalid owner member selection.');
        final names = Set<String>.from(members as List);
        final prefix = row['CanonicalPrefix'] as String;
        _require(
            names.isEmpty
                ? views.contains(prefix)
                : prefix.endsWith('/Status') &&
                    names.containsAll({'Name', 'ModuleType', 'State'}) &&
                    names.every(cipHeaderCoherenceMembers.contains),
            'Owner selection exceeds its declared scope.');
        final binding = CipReadCoherenceBinding(
            prefix,
            row['RevisionSymbol'] as String,
            row['MinimumUpdateIntervalUs'] as int,
            protocol: 2,
            progressSymbol: row['ProgressSymbol'] as String,
            proofWindowUs: row['MaximumProofWindowUs'] as int,
            members: names);
        final parents = (d['readCoherenceBindings'] as List)
            .cast<Map>()
            .where((p) =>
                prefix == p['CanonicalPrefix'] ||
                prefix.startsWith('${p['CanonicalPrefix']}/'))
            .toList();
        _require(
            parents.length == 1 &&
                !(d['readCoherenceBindings'] as List).cast<Map>().any(
                    (p) => p['RevisionSymbol'] == binding.revisionSymbol) &&
                binding.progressSymbol == parents.single['RevisionSymbol'] &&
                binding.mutationPeriodUs == parents.single['MutationPeriodUs'],
            'Owner progress/period differs from its scan-bound parent.');
        for (final path
            in names.isEmpty ? [prefix] : names.map((m) => '$prefix/$m')) {
          _require(
              !selected.any((old) =>
                  path == old ||
                  path.startsWith('$old/') ||
                  old.startsWith('$path/')),
              'Overlapping owner-read selection.');
          selected.add(path);
        }
      }
      // The ring states its own coherence: an owner revision, never a borrowed one.
      _require(
          rings.every((ring) => (d['ownerReadBindings'] as List).any((o) =>
              (o as Map)['CanonicalPrefix'] == ring &&
              o['MembersJson'] == '[]')),
          'Host-event ring lacks its owner-read binding.');
    }
    final body = <String, Object?>{
      'schemaMajor': 6,
      'schemaMinor': version,
      'publicationStage': d['publicationStage'],
      'legacyContentHash': d['legacyContentHash'],
      'bindings': d['bindings'],
      'services': d['services'],
      'typeAnnotations': d['typeAnnotations'],
      'pathExceptions': d['pathExceptions'],
      if (version >= 5) 'dataProducts': d['dataProducts'],
      if (version >= 6) 'commandBindings': d['commandBindings'],
      if (version >= 6) 'commandOperations': d['commandOperations'],
      if (version >= 7) 'readCoherenceBindings': d['readCoherenceBindings'],
      if (version >= 8) 'readServices': d['readServices'],
      if (version >= 10) 'ownerReadBindings': d['ownerReadBindings'],
      if (version >= 11) 'hostServiceBindings': d['hostServiceBindings']
    };
    final legacy = d['legacyContentHash'], digest = d['contentHash'];
    _require(
        legacy is String &&
            (version == 13 ? legacy.isEmpty : RegExp(r'^[A-F0-9]{16}$').hasMatch(legacy)) &&
            digest is String &&
            RegExp(version == 13 ? r'^[A-F0-9]{8}$' : r'^[A-F0-9]{64}$').hasMatch(digest),
        'Invalid manifest digest format.');
    _require(
        (version == 13 ? imageDigest : cipSha256(utf8.encode(cipCanonicalJson(body))).toUpperCase()) ==
                digest &&
            d['configRevision'] ==
                (int.parse((digest as String).substring(0, 7), radix: 16) == 0
                    ? 1
                    : int.parse(digest.substring(0, 7), radix: 16)) &&
            d['configRevision'] is int,
        'Manifest content hash/revision mismatch.');
    return CipManifest._(_freeze(d) as Map<String, Object?>);
  }
}

/// Python's wire canonical form: sorted ASCII keys, compact JSON, ensure_ascii.
String cipCanonicalJson(Object? value) {
  if (value is Map) {
    final keys = value.keys.cast<String>().toList()..sort();
    return '{${keys.map((k) => '${cipCanonicalJson(k)}:${cipCanonicalJson(value[k])}').join(',')}}';
  }
  if (value is List) return '[${value.map(cipCanonicalJson).join(',')}]';
  if (value is String) {
    final encoded = jsonEncode(value);
    final out = StringBuffer();
    for (final unit in encoded.codeUnits) {
      out.write(unit >= 128
          ? '\\u${unit.toRadixString(16).padLeft(4, '0')}'
          : String.fromCharCode(unit));
    }
    return out.toString();
  }
  if (value == null || value is bool || value is int) return jsonEncode(value);
  throw const FormatException('Noninteger manifest number.');
}

/// SHA-256 for the wire content digest; no additional package or native bridge.
String cipSha256(List<int> input) {
  if (input.length > 16 * 1024 * 1024)
    throw const FormatException('Manifest hash budget exceeded.');
  const k = [
    0x428a2f98,
    0x71374491,
    0xb5c0fbcf,
    0xe9b5dba5,
    0x3956c25b,
    0x59f111f1,
    0x923f82a4,
    0xab1c5ed5,
    0xd807aa98,
    0x12835b01,
    0x243185be,
    0x550c7dc3,
    0x72be5d74,
    0x80deb1fe,
    0x9bdc06a7,
    0xc19bf174,
    0xe49b69c1,
    0xefbe4786,
    0x0fc19dc6,
    0x240ca1cc,
    0x2de92c6f,
    0x4a7484aa,
    0x5cb0a9dc,
    0x76f988da,
    0x983e5152,
    0xa831c66d,
    0xb00327c8,
    0xbf597fc7,
    0xc6e00bf3,
    0xd5a79147,
    0x06ca6351,
    0x14292967,
    0x27b70a85,
    0x2e1b2138,
    0x4d2c6dfc,
    0x53380d13,
    0x650a7354,
    0x766a0abb,
    0x81c2c92e,
    0x92722c85,
    0xa2bfe8a1,
    0xa81a664b,
    0xc24b8b70,
    0xc76c51a3,
    0xd192e819,
    0xd6990624,
    0xf40e3585,
    0x106aa070,
    0x19a4c116,
    0x1e376c08,
    0x2748774c,
    0x34b0bcb5,
    0x391c0cb3,
    0x4ed8aa4a,
    0x5b9cca4f,
    0x682e6ff3,
    0x748f82ee,
    0x78a5636f,
    0x84c87814,
    0x8cc70208,
    0x90befffa,
    0xa4506ceb,
    0xbef9a3f7,
    0xc67178f2
  ];
  final h = [
    0x6a09e667,
    0xbb67ae85,
    0x3c6ef372,
    0xa54ff53a,
    0x510e527f,
    0x9b05688c,
    0x1f83d9ab,
    0x5be0cd19
  ];
  final size = ((input.length + 9 + 63) ~/ 64) * 64,
      raw = Uint8List(((input.length + 9 + 63) ~/ 64) * 64)..setAll(0, input);
  raw[input.length] = 128;
  final data = ByteData.sublistView(raw);
  data.setUint32(size - 4, input.length * 8, Endian.big);
  int rotate(int n, int b) => ((n >>> b) | (n << (32 - b))) & 0xffffffff;
  for (var at = 0; at < size; at += 64) {
    final w = List<int>.filled(64, 0);
    for (var i = 0; i < 16; i++) w[i] = data.getUint32(at + 4 * i, Endian.big);
    for (var i = 16; i < 64; i++)
      w[i] = (w[i - 16] +
              (rotate(w[i - 15], 7) ^
                  rotate(w[i - 15], 18) ^
                  (w[i - 15] >>> 3)) +
              w[i - 7] +
              (rotate(w[i - 2], 17) ^
                  rotate(w[i - 2], 19) ^
                  (w[i - 2] >>> 10))) &
          0xffffffff;
    var a = h[0],
        b = h[1],
        c = h[2],
        d = h[3],
        e = h[4],
        f = h[5],
        g = h[6],
        v = h[7];
    for (var i = 0; i < 64; i++) {
      final t1 = (v +
              (rotate(e, 6) ^ rotate(e, 11) ^ rotate(e, 25)) +
              ((e & f) ^ ((~e) & g)) +
              k[i] +
              w[i]) &
          0xffffffff;
      final t2 = ((rotate(a, 2) ^ rotate(a, 13) ^ rotate(a, 22)) +
              ((a & b) ^ (a & c) ^ (b & c))) &
          0xffffffff;
      v = g;
      g = f;
      f = e;
      e = (d + t1) & 0xffffffff;
      d = c;
      c = b;
      b = a;
      a = (t1 + t2) & 0xffffffff;
    }
    final state = [a, b, c, d, e, f, g, v];
    for (var i = 0; i < 8; i++) h[i] = (h[i] + state[i]) & 0xffffffff;
  }
  return h.map((n) => n.toRadixString(16).padLeft(8, '0')).join();
}
