import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// A sentence written straight into a screen has no key, so no catalog can
/// translate it and a Spanish panel shows it in English. Screens name a key
/// from default_catalogs.dart instead.
void main() {
  // Written in a screen, but never shown to an operator.
  const notShown = {
    'Segoe UI Symbol',
    'Noto Sans Math',
    'DejaVu Sans',
    'Segoe UI',
    'RobotoMono',
    'FraktalSymbols',
    'PDF too large',
    'MediaRecorder',
    'Object',
    'Proxy',
    'SequenceSteps',
    'SequenceAnnotations',
    'Curve',
  };
  // Names, abbreviations and IEC literals that read the same in every language.
  const sameEverywhere = {
    'OK',
    'NOK',
    'TRUE',
    'FALSE',
    'SSS',
    'PackML',
    'Fraktal',
  };
  // Network states of the fieldbus standard, shown as published.
  const nodeStates = {'OP', 'SAFEOP', 'PREOP', 'INIT', 'OFFLINE', 'FAULT'};

  final comment = RegExp(r'^\s*//.*$|\s//\s.*$', multiLine: true);
  final literal = RegExp(r"'((?:\\.|[^'\\\n$])*)'");
  // Calls whose text goes to a log, a developer or the browser.
  final internal = RegExp(
      r'(?:debugPrint|debugPrintStack|hmiLog|hmiTimedSync|hmiLogNextFrame|'
      r'Error|Exception|assert|Key|RegExp)\([^;)]*$');

  List<String> sentencesIn(String source) {
    final code = source.replaceAll(comment, '');
    return [
      for (final m in literal.allMatches(code))
        if (m[1] case final text?
            when (RegExp(r'^[A-Z][A-Za-z]').hasMatch(text) ||
                    RegExp(r'[a-z] [a-z]').hasMatch(text)) &&
                !text.contains('/') &&
                !notShown.contains(text) &&
                !sameEverywhere.contains(text) &&
                !nodeStates.contains(text) &&
                !internal.hasMatch(code.substring(
                    m.start < 200 ? 0 : m.start - 200, m.start)))
          text,
    ];
  }

  test('the check finds a sentence without a key', () {
    expect(sentencesIn("const LText('Select a node')"), ['Select a node']);
    expect(sentencesIn("LText(on ? 'Stop' : 'std.mode.run')"), ['Stop']);
    expect(sentencesIn("context.tr('std.common.save')"), isEmpty);
  });

  test('no screen carries a sentence of its own', () {
    final found = [
      for (final file in Directory('lib/ui').listSync(recursive: true))
        if (file is File && file.path.endsWith('.dart'))
          for (final text in sentencesIn(file.readAsStringSync()))
            '${file.path}: $text',
    ];
    expect(found, isEmpty);
  });
}
