import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:blood_donor_connect/core/format.dart';
import 'package:blood_donor_connect/core/i18n.dart';
import 'package:blood_donor_connect/core/strings.dart';

void main() {
  test('English and Bangla tables have the same keys', () {
    expect(bnStrings.keys.toSet().difference(enStrings.keys.toSet()), isEmpty, reason: 'only in Bangla');
    expect(enStrings.keys.toSet().difference(bnStrings.keys.toSet()), isEmpty, reason: 'missing Bangla');
  });

  test('placeholders match between languages', () {
    final placeholder = RegExp(r'\{(\w+)\}');
    for (final key in enStrings.keys) {
      final en = placeholder.allMatches(enStrings[key]!).map((m) => m[1]).toSet();
      final bn = placeholder.allMatches(bnStrings[key] ?? '').map((m) => m[1]).toSet();
      expect(bn, en, reason: key);
    }
  });

  test('every key literal used in lib/ exists', () {
    final namespaces = enStrings.keys.map((k) => k.split('.').first).toSet();
    final literal = RegExp(r"'([a-zA-Z]+\.[a-zA-Z0-9_.\-]+)'");
    final missing = <String>{};
    for (final file in Directory('lib').listSync(recursive: true).whereType<File>()) {
      if (!file.path.endsWith('.dart') || file.path.endsWith('strings.dart')) continue;
      for (final m in literal.allMatches(file.readAsStringSync())) {
        final key = m[1]!;
        if (key.endsWith('.dart') || !namespaces.contains(key.split('.').first)) continue;
        if (!enStrings.containsKey(key)) missing.add('$key (${file.path})');
      }
    }
    expect(missing, isEmpty);
  });

  test('dynamic keys exist', () {
    final dynamicKeys = [
      for (final s in [
        'OPEN',
        'MATCHING',
        'DONOR_ACCEPTED',
        'DONOR_ON_WAY',
        'DONATION_COMPLETED',
        'REQUEST_COMPLETED',
        'CANCELLED',
      ])
        'status.$s',
      for (final u in ['normal', 'urgent', 'critical']) 'urgency.$u',
      for (final g in ['male', 'female', 'other']) 'gender.$g',
      for (final p in ['preparing', 'on_the_way', 'arrived']) 'progress.$p',
      for (final n in ['DONOR_ON_WAY', 'DONATION_COMPLETED', 'REQUEST_COMPLETED']) 'next.$n',
      for (final t in ['system', 'light', 'dark']) 'theme.$t',
      for (final r in ['donor', 'volunteer']) 'squad.role.$r',
      for (final r in [
        'requests-by-blood-group',
        'requests-by-district',
        'donations-by-month',
        'request-status',
        'donors',
        'users',
      ])
        'report.$r',
    ];
    expect(dynamicKeys.where((k) => !enStrings.containsKey(k)), isEmpty);
  });

  test('Bangla digits', () {
    expect(toBnDigits('12:05'), '১২:০৫');
  });

  test('server timestamps are parsed as UTC', () {
    final d = parseServerTime('2026-10-01 06:00:00')!;
    expect(d.toUtc(), DateTime.utc(2026, 10, 1, 6));
    expect(toServerTime(DateTime.utc(2026, 10, 1, 6, 30)), '2026-10-01 06:30:00');
    expect(parseServerTime(null), isNull);
  });
}
