library;

enum CatalogScope { standard, project }

/// The key families a scope may carry. The standard catalog holds the HMI's
/// own `std.` text and the PLC framework's `fraktal.` reason/command keys
/// (C12); a project catalog holds only `project.` keys.
bool catalogKeyInScope(CatalogScope scope, String key) =>
    scope == CatalogScope.standard
        ? key.startsWith('std.') || key.startsWith('fraktal.')
        : key.startsWith('project.');

class CatalogCsv {
  static String encode({
    required CatalogScope scope,
    required String locale,
    required Map<String, String> values,
  }) {
    final out = StringBuffer('schemaVersion,scope,locale,key,value\r\n');
    final keys = values.keys.toList()..sort();
    for (final key in keys) {
      out
        ..write('1,')
        ..write(scope.name)
        ..write(',')
        ..write(_quote(locale))
        ..write(',')
        ..write(_quote(key))
        ..write(',')
        ..write(_quote(_guard(values[key] ?? '')))
        ..write('\r\n');
    }
    return out.toString();
  }

  static Map<String, String> decode(
    String csv, {
    required CatalogScope expectedScope,
    required String expectedLocale,
  }) {
    // A spreadsheet that saved the file as "CSV UTF-8" adds a byte-order mark.
    final rows = _rows(csv.startsWith('\ufeff') ? csv.substring(1) : csv);
    if (rows.isEmpty ||
        rows.first.join(',') != 'schemaVersion,scope,locale,key,value') {
      throw const FormatException('Invalid catalog header');
    }
    final values = <String, String>{};
    for (final row in rows.skip(1)) {
      if (row.every((cell) => cell.isEmpty)) continue;
      // A short or long row is a damaged file, never a row to skip: skipping
      // it would silently drop a translation on import (M21).
      if (row.length != 5) {
        throw const FormatException('Catalog row has the wrong column count');
      }
      if (row[0] != '1' ||
          row[1] != expectedScope.name ||
          row[2] != expectedLocale ||
          row[3].trim().isEmpty) {
        throw const FormatException('Catalog metadata/key mismatch');
      }
      final key = row[3].trim();
      if (!catalogKeyInScope(expectedScope, key) || values.containsKey(key)) {
        throw const FormatException('Catalog key scope/duplicate mismatch');
      }
      values[key] = _unguard(row[4]);
    }
    if (values.isEmpty) throw const FormatException('Empty catalog');
    return values;
  }

  static String _quote(String value) => '"${value.replaceAll('"', '""')}"';

  /// A value a spreadsheet would run as a formula (=, +, -, @, tab, CR) is
  /// exported behind an apostrophe, which a spreadsheet shows as text; a value
  /// that itself starts with an apostrophe gets one more. The import removes
  /// exactly that one apostrophe again (M21).
  static String _guard(String value) =>
      value.isNotEmpty && (_formula.contains(value[0]) || value[0] == "'")
          ? "'$value"
          : value;

  static String _unguard(String value) => value.length > 1 &&
          value[0] == "'" &&
          (_formula.contains(value[1]) || value[1] == "'")
      ? value.substring(1)
      : value;

  static const _formula = '=+-@\t\r';

  static List<List<String>> _rows(String input) {
    final rows = <List<String>>[];
    var row = <String>[];
    var cell = StringBuffer();
    var quoted = false;
    for (var i = 0; i < input.length; i++) {
      final char = input[i];
      if (quoted) {
        if (char == '"') {
          if (i + 1 < input.length && input[i + 1] == '"') {
            cell.write('"');
            i++;
          } else {
            quoted = false;
          }
        } else {
          cell.write(char);
        }
      } else if (char == '"') {
        quoted = true;
      } else if (char == ',') {
        row.add(cell.toString());
        cell = StringBuffer();
      } else if (char == '\n' || char == '\r') {
        // CRLF, LF and a bare CR all end a row outside quotes; inside quotes
        // every character, a CR included, is the value's own (M21).
        if (char == '\r' && i + 1 < input.length && input[i + 1] == '\n') i++;
        row.add(cell.toString());
        rows.add(row);
        row = <String>[];
        cell = StringBuffer();
      } else {
        cell.write(char);
      }
    }
    if (quoted) throw const FormatException('Unclosed CSV quote');
    if (cell.isNotEmpty || row.isNotEmpty) {
      row.add(cell.toString());
      rows.add(row);
    }
    return rows;
  }
}
