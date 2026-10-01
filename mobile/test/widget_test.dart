import 'package:flutter_test/flutter_test.dart';
import 'package:blood_donor_connect/core/ui.dart';

void main() {
  test('date formatting handles null', () {
    expect(fmtDay(null), '-');
  });
}
