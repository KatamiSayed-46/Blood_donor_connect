import 'package:flutter_test/flutter_test.dart';
import 'package:blood_donor_connect/core/bd_locations.dart';

void main() {
  test('all 64 districts in the 8 divisions', () {
    expect(divisions.length, 8);
    expect(allDistricts.length, 64);
    const perDivision = {
      'Barishal': 6,
      'Chattogram': 11,
      'Dhaka': 13,
      'Khulna': 10,
      'Mymensingh': 4,
      'Rajshahi': 8,
      'Rangpur': 8,
      'Sylhet': 4,
    };
    perDivision.forEach((division, count) => expect(districtsOf(division).length, count, reason: division));
  });

  test('names are unique and every district has Bangla name and areas', () {
    expect(allDistricts.map((d) => d.en).toSet().length, 64);
    expect(allDistricts.map((d) => d.bn).toSet().length, 64);
    for (final d in allDistricts) {
      expect(d.bn, isNotEmpty, reason: d.en);
      expect(d.areas.length, greaterThanOrEqualTo(3), reason: d.en);
      for (final a in d.areas) {
        expect(a.en, isNotEmpty, reason: d.en);
        expect(RegExp(r'[ঀ-৿]').hasMatch(a.bn), isTrue, reason: '${d.en}: ${a.en}');
      }
    }
  });

  test('old spellings and Bangla search', () {
    expect(findDistrict('Chittagong')?.en, 'Chattogram');
    expect(findDistrict('Comilla')?.en, 'Cumilla');
    expect(findDistrict('Barisal')?.en, 'Barishal');
    expect(findDistrict('Jessore')?.en, 'Jashore');
    expect(findDistrict('Bogra')?.en, 'Bogura');
    expect(allDistricts.where((d) => districtMatches(d, 'ঢাকা')).map((d) => d.en), contains('Dhaka'));
    expect(allDistricts.where((d) => districtMatches(d, 'chitta')).map((d) => d.en), ['Chattogram']);
  });
}
