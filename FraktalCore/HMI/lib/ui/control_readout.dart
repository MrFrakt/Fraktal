import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:intl/date_symbol_data_local.dart';

import '../content/module_layout.dart';
import '../data/opcua_snapshot_mapper.dart' show parsePlcDateTime;
import '../domain/module_node.dart';
import '../domain/types.dart';
import '../localization/localized_text.dart';

String enumControlLabel(BuildContext context, String prefix, String value,
    {bool markUnknown = false}) {
  if (prefix.isNotEmpty) {
    final key = '$prefix.$value';
    final translated = context.tr(key);
    if (translated != key) return translated;
  }
  return markUnknown ? '#$value' : value;
}

bool isInstantTag(PublishedTagValue? tag) {
  if (tag == null) return false;
  final name = tag.typeName.toLowerCase().replaceAll(RegExp('[^a-z]'), '');
  return tag.value is DateTime ||
      const {'datetime', 'dateandtime', 'ldateandtime', 'dt', 'ldt'}
          .contains(name);
}

bool controlValueUsable(PublishedTagValue? tag) =>
    tag?.usable == true &&
    tag!.value != null &&
    (tag.value is! num || (tag.value as num).isFinite);

String controlUnit(BuildContext context, ModuleControlDefinition control,
    CfgField? field, PublishedTagValue? tag) {
  final format = control.settings.format.kind;
  if (format == ModuleValueFormat.duration || format == ModuleValueFormat.instant) {
    return '';
  }
  final code = field?.unitCode ?? control.settings.unitCode;
  if (code != null) return context.tr(engUnitKey(code, ''));
  final published = tag?.engineeringUnit;
  if (published?.isNotEmpty == true) return published!;
  return field?.unit.isNotEmpty == true ? field!.unit : control.unit;
}

String formatBoundControlValue(
        BuildContext context,
        ModuleControlDefinition control,
        PublishedTagValue? tag,
        CfgField? field) =>
    formatControlValue(context, tag?.value,
        format: control.settings.format,
        enumLabelKey: field?.enumLabelKey ?? '',
        unitCode: field?.unitCode ?? control.settings.unitCode,
        tag: tag);

String formatControlValue(
  BuildContext context,
  Object? value, {
  ModuleControlFormat format = const ModuleControlFormat(),
  String enumLabelKey = '',
  EngUnit? unitCode,
  PublishedTagValue? tag,
}) {
  if (value == null || (value is num && !value.isFinite)) return '—';
  final locale = LocalizationScope.of(context).activeLanguage;
  final decimals = format.decimals;
  switch (format.kind) {
    case ModuleValueFormat.enumLabel:
      final prefix =
          format.labelKeyPrefix.isEmpty ? enumLabelKey : format.labelKeyPrefix;
      final code = value is double && value == value.truncateToDouble()
          ? value.toInt().toString()
          : '$value';
      return enumControlLabel(context, prefix, code, markUnknown: true);
    case ModuleValueFormat.instant:
      if (value is! DateTime && !isInstantTag(tag)) return '—';
      final instant = value is DateTime ? value : parsePlcDateTime(value);
      if (instant == null) return '—';
      final local = format.zone == ModuleInstantZone.utc
          ? instant.toUtc()
          : instant.toLocal();
      _dateSymbols;
      return switch (format.instantStyle) {
        ModuleInstantStyle.date => DateFormat.yMd(locale).format(local),
        ModuleInstantStyle.time => DateFormat.jm(locale).format(local),
        ModuleInstantStyle.dateTime =>
          DateFormat.yMd(locale).add_jm().format(local),
        ModuleInstantStyle.dateTimeSeconds =>
          DateFormat.yMd(locale).add_jms().format(local),
      };
    case ModuleValueFormat.duration:
      if (value is! num) return '—';
      final milliseconds = value * (unitCode == EngUnit.second ? 1000 : 1);
      if (!milliseconds.isFinite || milliseconds.abs() > 8640000000000000)
        return '—';
      return _duration(
          milliseconds.round(), milliseconds < 0, (decimals ?? 0) > 0);
    case ModuleValueFormat.number:
    case ModuleValueFormat.auto:
      if (value is bool) {
        return context
            .tr(value ? 'std.module.custom.on' : 'std.module.custom.off');
      }
      if (value is! num) return '$value';
      final fixed = decimals ??
          (value is int || value.abs() >= 1000
              ? 0
              : value.abs() >= 10
                  ? 1
                  : 2);
      final numberFormat = NumberFormat.decimalPatternDigits(
          locale: locale, decimalDigits: fixed);
      if (format.kind == ModuleValueFormat.auto) numberFormat.turnOffGrouping();
      return numberFormat.format(value);
  }
}

/// Receipt-time labels use the same panel locale and time zone as readouts.
String formatTrendTimeTick(BuildContext context, DateTime stamp,
    {required bool date, required bool milliseconds}) {
  _dateSymbols;
  final locale = Localizations.localeOf(context).toLanguageTag();
  final format = date
      ? DateFormat.yMd(locale).add_jms()
      : milliseconds
          ? DateFormat.Hms(locale).addPattern('SSS', '.')
          : DateFormat.jms(locale);
  return format.format(stamp.toLocal());
}

bool _initializeDateSymbols() {
  unawaited(initializeDateFormatting());
  return true;
}

final _dateSymbols = _initializeDateSymbols();

String _duration(int millis, bool negative, bool showMillis) {
  final duration = Duration(milliseconds: millis.abs());
  final hours = duration.inDays > 0 ? duration.inHours % 24 : duration.inHours;
  String two(int value) => value.toString().padLeft(2, '0');
  final days = duration.inDays > 0 ? '${duration.inDays}d ' : '';
  final fraction = showMillis
      ? '.${(duration.inMilliseconds % 1000).toString().padLeft(3, '0')}'
      : '';
  return '${negative ? '-' : ''}$days${days.isEmpty ? hours : two(hours)}:'
      '${two(duration.inMinutes % 60)}:${two(duration.inSeconds % 60)}$fraction';
}
