import 'package:flutter/widgets.dart';
import 'strings.dart';

const _bnDigits = '০১২৩৪৫৬৭৮৯';

String toBnDigits(String s) => s.replaceAllMapped(RegExp(r'\d'), (m) => _bnDigits[int.parse(m[0]!)]);

extension I18n on BuildContext {
  bool get isBn => Localizations.localeOf(this).languageCode == 'bn';

  String get lang => isBn ? 'bn' : 'en';

  /// Translates [key]. `{name}` placeholders are filled from [args]; numbers use Bangla digits in Bangla.
  String tr(String key, [Map<String, Object?> args = const {}]) {
    var s = (isBn ? bnStrings[key] : null) ?? enStrings[key] ?? key;
    args.forEach((k, v) => s = s.replaceAll('{$k}', v is num ? digits(v) : '${v ?? ''}'));
    return s;
  }

  /// Any value with localized digits.
  String digits(Object? v) => isBn ? toBnDigits('${v ?? ''}') : '${v ?? ''}';

  String statusLabel(Object? status) => tr('status.$status');

  String urgencyLabel(Object? urgency) => tr('urgency.$urgency');

  String districtLabel(Object? district) => isBn ? (bnDistricts['$district'] ?? '$district') : '$district';

  /// Server error messages are English; show the Bangla version when we have one.
  String serverMessage(String message) => isBn ? (bnServerErrors[message] ?? message) : message;
}
