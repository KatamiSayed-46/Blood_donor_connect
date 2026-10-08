import 'dart:math' as math;
import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';
import 'i18n.dart';

final _zone = RegExp(r'(Z|[+-]\d\d:?\d\d)$');

/// Server timestamps are UTC strings like "2026-10-01 11:53:52" without a zone.
DateTime? parseServerTime(Object? value) {
  if (value == null) return null;
  if (value is DateTime) return value;
  final s = '$value'.trim().replaceFirst(' ', 'T');
  if (s.length < 11) return null;
  return DateTime.tryParse(_zone.hasMatch(s) ? s : '${s}Z')?.toLocal();
}

/// Date-only values ("2026-08-24") have no time zone.
DateTime? parseDay(Object? value) {
  if (value == null) return null;
  if (value is DateTime) return value;
  final s = '$value';
  return DateTime.tryParse(s.substring(0, math.min(10, s.length)));
}

/// UTC string the API expects: "YYYY-MM-DD HH:MM:SS".
String toServerTime(DateTime d) => d.toUtc().toIso8601String().substring(0, 19).replaceFirst('T', ' ');

String toServerDay(DateTime d) => d.toIso8601String().substring(0, 10);

String fmtDateTime(BuildContext c, Object? value) {
  final d = parseServerTime(value);
  return d == null ? '—' : DateFormat('d MMM y, h:mm a', c.lang).format(d);
}

String fmtDate(BuildContext c, Object? value) {
  final d = parseDay(value);
  return d == null ? '—' : DateFormat('d MMM y', c.lang).format(d);
}

String fmtTime(BuildContext c, Object? value) {
  final d = parseServerTime(value);
  return d == null ? '' : DateFormat('h:mm a', c.lang).format(d);
}

String timeAgo(BuildContext c, Object? value) {
  final d = parseServerTime(value);
  if (d == null) return '';
  final diff = DateTime.now().difference(d);
  if (diff.inMinutes < 1) return c.tr('time.justNow');
  if (diff.inHours < 1) return c.tr('time.minutesAgo', {'n': diff.inMinutes});
  if (diff.inDays < 1) return c.tr('time.hoursAgo', {'n': diff.inHours});
  if (diff.inDays < 7) return c.tr('time.daysAgo', {'n': diff.inDays});
  return DateFormat('d MMM', c.lang).format(d);
}

String timeLeft(BuildContext c, DateTime? d) {
  if (d == null) return '';
  final diff = d.difference(DateTime.now());
  if (diff.isNegative) return c.tr('time.overdue');
  final h = diff.inHours;
  final m = diff.inMinutes % 60;
  if (h == 0) return c.tr('time.minLeft', {'m': m});
  if (h < 24) return c.tr('time.hMinLeft', {'h': h, 'm': m});
  return c.tr('time.daysLeft', {'n': diff.inDays});
}

String hourLabel(BuildContext c, int hour) => DateFormat('h a', c.lang).format(DateTime(2000, 1, 1, hour));
