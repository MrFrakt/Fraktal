import 'dart:convert';
import 'dart:io';

final _reasonPattern = RegExp(
  r'^\s*([A-Z][A-Z0-9_]*)\s*(?::\s*DINT\s*)?:=\s*(\d+)\s*(?:[,;]|(?=\)))',
  multiLine: true,
);

const _priorityOrdinal = <String, int>{'LOW': 0, 'MED': 1, 'HIGH': 2};
const _categoryOrdinal = <String, int>{'PROCESS': 0, 'SAFETY': 1, 'SYSTEM': 2};

Future<void> main(List<String> arguments) async {
  final checkOnly = arguments.contains('--check');
  if (arguments.any((argument) => argument != '--check')) {
    stderr.writeln(
      'Usage: dart run tool/generate_reason_catalog.dart [--check]',
    );
    exitCode = 64;
    return;
  }

  final hmiRoot = File.fromUri(Platform.script).parent.parent;
  final repositoryRoot = hmiRoot.parent.parent;
  final sources = <File>[
    File(
      '${hmiRoot.path}/../PLC/TwinCAT/Framework/Fraktal_Core/'
      'DUTs/E_Reason.TcDUT',
    ),
    File(
      '${hmiRoot.path}/../PLC/TwinCAT/Framework/Fraktal_Core/'
      'Params/PL_TcpDevReasons.TcGVL',
    ),
    File(
      '${hmiRoot.path}/../PLC/TwinCAT/Framework/Fraktal_Modules/'
      'Params/PL_ModuleReasons.TcGVL',
    ),
  ];
  final metadataFile = File(
    '${repositoryRoot.path}/Specification/reason_rationalization.json',
  );
  final metadata = await _readMetadata(metadataFile);
  final philosophy =
      (jsonDecode(await metadataFile.readAsString())
              as Map<String, dynamic>)['philosophy']
          as Map<String, dynamic>;
  final reasons = <_Reason>[];
  final codes = <int>{};
  final symbols = <String>{};
  for (final source in sources) {
    if (!source.existsSync()) {
      throw StateError('Reason source is missing: ${source.path}');
    }
    final text = await source.readAsString();
    final declaredIn = source.uri.pathSegments.last.split('.').first;
    final bands = _bandsOf(text);
    for (final match in _reasonPattern.allMatches(text)) {
      final symbol = match.group(1)!;
      final code = int.parse(match.group(2)!);
      if (code == 0) continue;
      if (!codes.add(code)) throw StateError('Duplicate reason code: $code');
      if (!symbols.add(symbol)) {
        throw StateError('Duplicate reason symbol: $symbol');
      }
      final rationalization = metadata[symbol];
      if (rationalization == null) {
        throw StateError('Missing rationalization for PLC reason $symbol.');
      }
      reasons.add(
        _Reason(
          code,
          symbol,
          _defaultText(symbol),
          rationalization,
          declaredIn,
          _bandFor(bands, match.start, code),
        ),
      );
    }
  }
  final unusedMetadata = metadata.keys.toSet()..removeAll(symbols);
  if (unusedMetadata.isNotEmpty) {
    throw StateError(
      'Rationalization exists for unknown PLC reason(s): '
      '${unusedMetadata.toList()..sort()}',
    );
  }
  // A binding may raise a reason the Core declarations do not carry. The same
  // registry holds its number and rationalization (Core §8.9), so every edition
  // of the repository generates the same catalog; a collision stops the generator.
  final plcReasonCount = reasons.length;
  final bindingReasons = (jsonDecode(await metadataFile.readAsString())
          as Map<String, dynamic>)['bindingReasons'] as Map<String, dynamic>? ??
      const <String, dynamic>{};
  final bindingMetadata = _rationalizations(bindingReasons);
  for (final MapEntry(key: symbol, value: record) in bindingReasons.entries) {
    final code = (record as Map<String, dynamic>)['code'] as int;
    final source = 'binding_${record['binding']}';
    if (!_library.containsKey(source)) {
      throw StateError('Unknown binding for $symbol: ${record['binding']}');
    }
    if (!codes.add(code)) throw StateError('Duplicate reason code: $code');
    if (!symbols.add(symbol)) {
      throw StateError('Duplicate reason symbol: $symbol');
    }
    reasons.add(
      _Reason(
        code,
        symbol,
        _defaultText(symbol),
        bindingMetadata[symbol]!,
        source,
        record['heading'] as String,
      ),
    );
  }
  reasons.sort((left, right) => left.code.compareTo(right.code));
  if (plcReasonCount == 0) throw StateError('No PLC reasons were discovered.');
  // The TwinCAT tables list what TwinCAT code can raise.
  final plcReasons = reasons
      .where((reason) => !reason.declaredIn.startsWith('binding_'))
      .toList();

  final coreRoot = Directory(
    '${hmiRoot.path}/../PLC/TwinCAT/Framework/Fraktal_Core',
  );
  final outputs = <File, String>{
    File('${hmiRoot.path}/lib/localization/reason_catalog.g.dart'): _renderDart(
      reasons,
    ),
    File('${coreRoot.path}/Params/PL_ReasonCatalog.TcGVL'): _renderPlcCount(
      plcReasons.length,
    ),
    File('${coreRoot.path}/Platform/F_ReasonMetaByIndex.TcPOU'):
        _renderPlcByIndex(plcReasons),
    File('${coreRoot.path}/Platform/F_ReasonMeta.TcPOU'): _renderPlcLookup(),
    // The published reference page (wiki: Specification and reference).
    File('${repositoryRoot.path}/Specification/REASON_CATALOG.md'):
        _renderMarkdown(reasons, philosophy),
  };
  if (checkOnly) {
    final stale = <String>[];
    for (final entry in outputs.entries) {
      final current = entry.key.existsSync()
          ? await entry.key.readAsString()
          : '';
      if (current != entry.value) stale.add(entry.key.path);
    }
    if (stale.isNotEmpty) {
      stderr.writeln('Generated reason catalog artifact(s) are stale:');
      for (final path in stale) {
        stderr.writeln('  $path');
      }
      stderr.writeln('Run: dart run tool/generate_reason_catalog.dart');
      exitCode = 1;
    }
    return;
  }
  for (final entry in outputs.entries) {
    await entry.key.parent.create(recursive: true);
    await entry.key.writeAsString(entry.value);
  }
  stdout.writeln(
    'Generated ${reasons.length} rationalized reasons into '
    '${outputs.length} derived artifacts.',
  );
}

Future<Map<String, _Rationalization>> _readMetadata(File file) async {
  if (!file.existsSync()) {
    throw StateError(
      'Reason rationalization registry is missing: ${file.path}',
    );
  }
  final decoded = jsonDecode(await file.readAsString());
  if (decoded is! Map<String, dynamic> || decoded['schemaVersion'] != 1) {
    throw StateError('Unsupported reason rationalization schema.');
  }
  final rawReasons = decoded['reasons'];
  if (rawReasons is! Map<String, dynamic>) {
    throw StateError('Reason rationalization registry has no reasons object.');
  }
  return _rationalizations(rawReasons);
}

Map<String, _Rationalization> _rationalizations(
  Map<String, dynamic> rawReasons,
) {
  return rawReasons.map((symbol, raw) {
    if (raw is! Map<String, dynamic>) {
      throw StateError('Invalid rationalization for $symbol.');
    }
    final priority = raw['priority'];
    final category = raw['category'];
    final shelvable = raw['shelvable'];
    final action = raw['action'];
    final consequence = raw['consequence'];
    if (!_priorityOrdinal.containsKey(priority) ||
        !_categoryOrdinal.containsKey(category) ||
        shelvable is! bool ||
        action is! String ||
        consequence is! String ||
        consequence.trim().isEmpty) {
      throw StateError('Incomplete rationalization for $symbol.');
    }
    if (category == 'SAFETY' && shelvable) {
      throw StateError('Safety reason $symbol cannot be shelvable.');
    }
    if (shelvable && action.trim().isEmpty) {
      throw StateError('Event-only reason $symbol cannot be shelvable.');
    }
    if (action.trim().isEmpty &&
        !symbol.startsWith('EVENT_') &&
        symbol != 'TEST_FAULT') {
      throw StateError('Alarm reason $symbol requires an operator action.');
    }
    return MapEntry(
      symbol,
      _Rationalization(priority, category, shelvable, action, consequence),
    );
  });
}

String _renderDart(List<_Reason> reasons) {
  final buffer = StringBuffer()
    ..writeln('// GENERATED FILE — DO NOT EDIT.')
    ..writeln(
      '// Source: PLC reason definitions + Specification/reason_rationalization.json.',
    )
    ..writeln()
    ..writeln('library;')
    ..writeln()
    ..writeln('const generatedReasonEnglish = <String, String>{');
  for (final reason in reasons) {
    buffer.writeln(
      '  ${jsonEncode('std.reason.${reason.code}')}: '
      '${jsonEncode(reason.text)},',
    );
    if (reason.meta.action.isNotEmpty) {
      buffer.writeln(
        '  ${jsonEncode('std.reason.${reason.code}.action')}: '
        '${jsonEncode(reason.meta.action)},',
      );
    }
    buffer.writeln(
      '  ${jsonEncode('std.reason.${reason.code}.consequence')}: '
      '${jsonEncode(reason.meta.consequence)},',
    );
  }
  buffer
    ..writeln('};')
    ..writeln()
    ..writeln('const generatedReasonSymbolByCode = <int, String>{');
  for (final reason in reasons) {
    buffer.writeln('  ${reason.code}: ${jsonEncode(reason.symbol)},');
  }
  buffer
    ..writeln('};')
    ..writeln()
    ..writeln('const generatedReasonPriorityByCode = <int, int>{');
  for (final reason in reasons) {
    buffer.writeln(
      '  ${reason.code}: ${_priorityOrdinal[reason.meta.priority]},',
    );
  }
  buffer
    ..writeln('};')
    ..writeln()
    ..writeln('const generatedReasonCategoryByCode = <int, int>{');
  for (final reason in reasons) {
    buffer.writeln(
      '  ${reason.code}: ${_categoryOrdinal[reason.meta.category]},',
    );
  }
  buffer
    ..writeln('};')
    ..writeln()
    ..writeln('const generatedReasonShelvableByCode = <int, bool>{');
  for (final reason in reasons) {
    buffer.writeln('  ${reason.code}: ${reason.meta.shelvable},');
  }
  buffer
    ..writeln('};')
    ..writeln()
    ..writeln('const generatedReasonHasOperatorAction = <int>{');
  for (final reason in reasons.where(
    (reason) => reason.meta.action.isNotEmpty,
  )) {
    buffer.writeln('  ${reason.code},');
  }
  buffer
    ..writeln('};')
    ..writeln()
    ..writeln(
      "/// Core §7.5.2: a commissioning-gate event's description names WHICH gate.",
    )
    ..writeln('bool isCommissioningGateReason(int reasonCode) =>')
    ..writeln(
      "    generatedReasonSymbolByCode[reasonCode] == 'COMMISSIONING_GATE_ACTIVE';",
    )
    ..writeln()
    ..writeln(
      "/// A registered reason's standard text replaces the PLC's description,",
    )
    ..writeln(
      '/// except for a commissioning gate: there the reason text would make every',
    )
    ..writeln(
      '/// gate read the same, and the banner would merge them into one line.',
    )
    ..writeln('String reasonDescriptionKey(int reasonCode, String fallback) =>')
    ..writeln(
      '    reasonCode != 0 && generatedReasonSymbolByCode.containsKey(reasonCode) &&',
    )
    ..writeln(
      '            !(isCommissioningGateReason(reasonCode) && fallback.isNotEmpty)',
    )
    ..writeln("        ? 'std.reason.\$reasonCode'")
    ..writeln('        : fallback;')
    ..writeln()
    ..writeln('String reasonActionKey(int reasonCode) =>')
    ..writeln('    generatedReasonHasOperatorAction.contains(reasonCode)')
    ..writeln("        ? 'std.reason.\$reasonCode.action'")
    ..writeln("        : '';")
    ..writeln()
    ..writeln('String reasonConsequenceKey(int reasonCode) =>')
    ..writeln('    generatedReasonSymbolByCode.containsKey(reasonCode)')
    ..writeln("        ? 'std.reason.\$reasonCode.consequence'")
    ..writeln("        : '';");
  return buffer.toString();
}

String _renderPlcCount(int count) =>
    '''<?xml version="1.0" encoding="utf-8"?>
<TcPlcObject Version="1.1.0.1" ProductVersion="3.1.4024.12">
  <GVL Name="PL_ReasonCatalog" Id="{51b77bda-8d2b-4dad-9187-16d040699e35}">
    <Declaration><![CDATA[{attribute 'qualified_only'}
// GENERATED FILE — DO NOT EDIT. §8.8/§8.9 catalog size.
VAR_GLOBAL CONSTANT
    COUNT : INT := $count;
END_VAR]]></Declaration>
  </GVL>
</TcPlcObject>
''';

String _renderPlcByIndex(List<_Reason> reasons) {
  final body = StringBuffer()
    ..writeln('F_ReasonMetaByIndex := FALSE;')
    ..writeln('Meta.ReasonCode := E_Reason.NONE;')
    ..writeln("Meta.OperatorAction := '';")
    ..writeln("Meta.Consequence := '';")
    ..writeln('Meta.Priority := E_Severity.LOW;')
    ..writeln('Meta.Category := E_Category.PROCESS;')
    ..writeln('Meta.Shelvable := FALSE;')
    ..writeln('CASE Index OF');
  for (var index = 0; index < reasons.length; index++) {
    final reason = reasons[index];
    body
      ..writeln('    ${index + 1}:')
      ..writeln('        Meta.ReasonCode := ${reason.code};')
      ..writeln(
        "        Meta.OperatorAction := '${reason.meta.action.isEmpty ? '' : 'std.reason.${reason.code}.action'}';",
      )
      ..writeln(
        "        Meta.Consequence := 'std.reason.${reason.code}.consequence';",
      )
      ..writeln('        Meta.Priority := E_Severity.${reason.meta.priority};')
      ..writeln('        Meta.Category := E_Category.${reason.meta.category};')
      ..writeln(
        '        Meta.Shelvable := ${reason.meta.shelvable.toString().toUpperCase()};',
      );
  }
  body
    ..writeln('ELSE')
    ..writeln('    RETURN;')
    ..writeln('END_CASE')
    ..writeln('F_ReasonMetaByIndex := TRUE;');
  return '''<?xml version="1.0" encoding="utf-8"?>
<TcPlcObject Version="1.1.0.1" ProductVersion="3.1.4024.12">
  <POU Name="F_ReasonMetaByIndex" Id="{c23abbdb-75fc-481a-bd8e-e572f49cde5f}" SpecialFunc="None">
    <Declaration><![CDATA[// GENERATED FILE — DO NOT EDIT. Core §8.8/§8.9 complete catalog projection.
FUNCTION F_ReasonMetaByIndex : BOOL
VAR_INPUT
    Index : INT;
END_VAR
VAR_IN_OUT
    Meta : ST_AlarmMeta;
END_VAR]]></Declaration>
    <Implementation>
      <ST><![CDATA[$body]]></ST>
    </Implementation>
  </POU>
</TcPlcObject>
''';
}

String _renderPlcLookup() => '''<?xml version="1.0" encoding="utf-8"?>
<TcPlcObject Version="1.1.0.1" ProductVersion="3.1.4024.12">
  <POU Name="F_ReasonMeta" Id="{f5bb2674-c3b7-4528-b71d-d895984b9af1}" SpecialFunc="None">
    <Declaration><![CDATA[// Core §8.9 — resolve one generated rationalization by ReasonCode.
FUNCTION F_ReasonMeta : BOOL
VAR_INPUT
    Reason : E_Reason;
END_VAR
VAR_IN_OUT
    Meta : ST_AlarmMeta;
END_VAR
VAR
    i : INT;
    candidate : ST_AlarmMeta;
END_VAR]]></Declaration>
    <Implementation>
      <ST><![CDATA[F_ReasonMeta := FALSE;
FOR i := 1 TO PL_ReasonCatalog.COUNT DO
    IF F_ReasonMetaByIndex(Index := i, Meta := candidate)
    AND (candidate.ReasonCode = Reason) THEN
        Meta := candidate;
        F_ReasonMeta := TRUE;
        RETURN;
    END_IF
END_FOR]]></ST>
    </Implementation>
  </POU>
</TcPlcObject>
''';

String _defaultText(String symbol) {
  var words = symbol.split('_');
  if (words.first == 'EVENT') words = words.skip(1).toList();
  const replacements = <String, String>{
    'AI': 'analog input',
    'AO': 'analog output',
    'AIR': 'air',
    'CFG': 'configuration',
    'CPU': 'CPU',
    'CYL': 'cylinder',
    'DC': 'DC',
    'DEV': 'device',
    'IPC': 'IPC',
    'NOK': 'NOK',
    'POS': 'position',
    'RESP': 'response',
    'RX': 'receive',
    'SPEC': 'specification',
  };
  final normalized = [
    for (final word in words) replacements[word] ?? word.toLowerCase(),
  ];
  final first = normalized.first;
  normalized[0] = '${first[0].toUpperCase()}${first.substring(1)}';
  return '${normalized.join(' ')}.';
}

final class _Rationalization {
  final String priority;
  final String category;
  final bool shelvable;
  final String action;
  final String consequence;

  const _Rationalization(
    this.priority,
    this.category,
    this.shelvable,
    this.action,
    this.consequence,
  );
}

final class _Reason {
  final int code;
  final String symbol;
  final String text;
  final _Rationalization meta;
  final String declaredIn;
  final String band;

  const _Reason(
    this.code,
    this.symbol,
    this.text,
    this.meta,
    this.declaredIn,
    this.band,
  );
}

/// A code range named in a declaration comment, e.g. `// axis CM 10201-10206`
/// or `// ── System 10–22: controller & clock health (Core §8.12) ──`.
final class _Band {
  final int position;
  final int first;
  final int last;
  final String label;

  const _Band(this.position, this.first, this.last, this.label);
}

// Up to five words before the range, the range, and an optional ": what".
final _bandPattern = RegExp(
  r'((?:[A-Za-z][\w/&.\-]*[ \t]+){0,5})(\d{2,5})[ \t]*[-–][ \t]*(\d{2,5})'
  r'(?::[ \t]*([^(,─—\n]+))?',
);

List<_Band> _bandsOf(String text) {
  final bands = <_Band>[];
  var offset = 0;
  for (final line in text.split('\n')) {
    final comment = line.indexOf('//');
    if (comment >= 0) {
      for (final m in _bandPattern.allMatches(line.substring(comment + 2))) {
        // The comment names the band; the page states the codes it really
        // holds, because a comment's range can lag a band that grew.
        var what = m.group(4)?.trim() ?? '';
        final name = m.group(1)!.trim();
        if (RegExp(r'\b(FB|E|ST|I)_\w').hasMatch(what))
          what = ''; // a note, not a name
        final label = what.toLowerCase().startsWith(name.toLowerCase())
            ? what
            : [if (name.isNotEmpty) name, if (what.isNotEmpty) what].join(': ');
        bands.add(
          _Band(
            offset + comment,
            int.parse(m.group(2)!),
            int.parse(m.group(3)!),
            label,
          ),
        );
      }
    }
    offset += line.length + 1;
  }
  return bands;
}

/// The band a declaration belongs to: of the bands named above it, the
/// narrowest whose range contains its code (the nearest on a tie); else the
/// nearest one opened in the same hundred-block, whose comment has not caught
/// up with codes added later.
String _bandFor(List<_Band> bands, int position, int code) {
  final above = bands.where((b) => b.position < position).toList().reversed;
  _Band? best;
  for (final band in above) {
    if (band.first <= code &&
        code <= band.last &&
        (best == null || band.last - band.first < best.last - best.first)) {
      best = band;
    }
  }
  best ??= above.where((b) => b.first ~/ 100 == code ~/ 100).firstOrNull;
  return best?.label ?? 'Other';
}

String _cell(String text) =>
    text.isEmpty ? '—' : text.replaceAll('|', r'\|').replaceAll('\n', ' ');

const _priorityName = <String, String>{
  'LOW': 'Low',
  'MED': 'Medium',
  'HIGH': 'High',
};
const _library = <String, String>{
  'E_Reason': 'Framework reasons (Fraktal_Core, `E_Reason`)',
  'PL_TcpDevReasons':
      'TCP/ASCII device connectors (Fraktal_Core, `PL_TcpDevReasons`)',
  'PL_ModuleReasons':
      'Reusable module types (Fraktal_Modules, `PL_ModuleReasons`)',
  'binding_siemens': 'Siemens TIA binding',
};

String _renderMarkdown(List<_Reason> reasons, Map<String, dynamic> philosophy) {
  final b = StringBuffer()
    ..writeln('# Reason and alarm codes')
    ..writeln()
    ..writeln(
      '<!-- Generated from the PLC reason declarations and '
      'Specification/reason_rationalization.json by '
      'FraktalCore/HMI/tool/generate_reason_catalog.dart. Edit those '
      'sources, never this file. -->',
    )
    ..writeln()
    ..writeln(
      'Every diagnostic a Fraktal module raises carries one of these '
      'codes (Core §8.8). Its rationalization (Core §8.9) is the same on '
      'the PLC, in the HMI and in this table: the priority that orders the '
      "operator's response, the category, whether the alarm may be "
      'shelved, what to do, and what happens if nobody acts. The reset '
      'class (automatic or manual) is chosen where an event is raised '
      '(Core §8.3), so it is not a property of the code. A type declares '
      'its own band of codes (10000 and up) in its library.',
    )
    ..writeln()
    ..writeln('| Priority | Response |')
    ..writeln('|---|---|')
    ..writeln('| Low | ${_cell('${philosophy['lowResponse']}')} |')
    ..writeln('| Medium | ${_cell('${philosophy['mediumResponse']}')} |')
    ..writeln('| High | ${_cell('${philosophy['highResponse']}')} |')
    ..writeln()
    ..writeln('Shelving: ${philosophy['shelving']}')
    ..writeln()
    ..writeln('${reasons.length} codes.');
  for (final source in _library.keys) {
    final own = reasons.where((r) => r.declaredIn == source).toList();
    if (own.isEmpty) continue;
    b
      ..writeln()
      ..writeln('## ${_library[source]}');
    String? band;
    for (var i = 0; i < own.length; i++) {
      final r = own[i];
      if (r.band != band) {
        band = r.band;
        var end = i;
        while (end + 1 < own.length && own[end + 1].band == band) {
          end++;
        }
        final codes = r.code == own[end].code
            ? '${r.code}'
            : '${r.code}–${own[end].code}';
        b
          ..writeln()
          ..writeln(
            '### ${band[0].toUpperCase()}${band.substring(1)} '
            '($codes)',
          )
          ..writeln()
          ..writeln(
            '| Code | Reason | Priority | Category | Shelvable | '
            'Operator action | If nobody acts |',
          )
          ..writeln('|---:|---|---|---|---|---|---|');
      }
      b.writeln(
        '| ${r.code} | `${r.symbol}`<br>${_cell(r.text)} | '
        '${_priorityName[r.meta.priority]} | '
        '${r.meta.category[0]}${r.meta.category.substring(1).toLowerCase()} | '
        '${r.meta.shelvable ? 'Yes' : 'No'} | ${_cell(r.meta.action)} | '
        '${_cell(r.meta.consequence)} |',
      );
    }
  }
  return b.toString();
}
