const test = require('node:test');
const assert = require('node:assert/strict');
const {
  extractBloodGroup,
  extractDistrict,
  fallbackSuggestions,
  normalizeSuggestions,
} = require('../src/modules/aiAssistant');
const { REPORTS, reportQuery } = require('../src/modules/reports');
const { searchParts } = require('../src/modules/search');

test('natural-language blood groups and Bangla location aliases are extracted', () => {
  assert.equal(extractBloodGroup('Need AB positive donors'), 'AB+');
  assert.equal(extractBloodGroup('O- রক্ত দরকার'), 'O-');
  assert.equal(extractDistrict('ঢাকায় O+ ডোনার চাই', ['Chattogram']), 'Dhaka');
  assert.equal(extractDistrict('Find a donor in Chattogram', ['Dhaka', 'Chattogram']), 'Chattogram');
  assert.equal(extractDistrict('Need O+ donors in Chittagong', ['Chattogram']), 'Chattogram');
});

test('AI follow-up suggestions are contextual, language-aware, and deduplicated', () => {
  const english = fallbackSuggestions({
    last: 'How can I register as a donor?',
    reply: 'You can register from your donor profile.',
    messages: [{ role: 'user', content: 'How can I register as a donor?' }],
  });
  assert.ok(english.length >= 3 && english.length <= 4);
  assert.match(english[0], /registration/i);
  assert.ok(english.every((question) => !question.includes('Crystal')));

  const bangla = fallbackSuggestions({ last: 'ডোনার হিসেবে কীভাবে নিবন্ধন করব?', reply: 'প্রোফাইল থেকে নিবন্ধন করুন।' });
  assert.ok(bangla.length >= 3 && bangla.length <= 4);
  assert.match(bangla[0], /ডোনার/);

  const banglish = fallbackSuggestions({ last: 'Ami donor hote chai, kivabe register korbo?', reply: 'Profile theke register korun.' });
  assert.ok(banglish.length >= 3 && banglish.length <= 4);
  assert.match(banglish[0], /Donor|donor/);

  const cleaned = normalizeSuggestions(
    ['How can I update my donor profile?', 'how can i update my donor profile?', 'How do I find a donor?'],
    [{ role: 'user', content: 'How do I find a donor?' }]
  );
  assert.deepEqual(cleaned, ['How can I update my donor profile?']);
});

test('admin report filters are parameterized and reject invalid ranges', () => {
  const result = reportQuery(REPORTS.requests, {
    from: '2026-01-01',
    to: '2026-10-31',
    bloodGroup: 'O+',
    status: 'OPEN',
  });
  assert.deepEqual(result.params, ['2026-01-01', '2026-10-31', 'O+', 'OPEN']);
  assert.match(result.sql, /DATE\(r\.created_at\)>=\?/);
  assert.match(result.sql, /r\.blood_group=\?/);
  assert.match(result.sql, /r\.status=\?/);
  assert.equal(reportQuery(REPORTS.requests, { from: '2026-02-31' }).error, 'Dates must use YYYY-MM-DD');
  assert.equal(
    reportQuery(REPORTS.requests, { from: '2026-10-31', to: '2026-01-01' }).error,
    'Start date must not be after end date'
  );
});

test('search validates coordinates and measures distance from the public coarse pin', () => {
  const valid = searchParts({ lat: '23.8', lng: '90.4', maxKm: '10' });
  assert.equal(valid.hasGeo, true);
  assert.deepEqual(valid.geoParams, [23.8, 90.4, 23.8]);
  assert.match(valid.dist, /ROUND\(d\.latitude,2\)/);
  assert.match(valid.dist, /ROUND\(d\.longitude,2\)/);
  assert.equal(searchParts({ lat: '91', lng: '0' }).error, 'Invalid coordinates');
});
