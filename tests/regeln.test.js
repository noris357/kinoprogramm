// Aufruf aus dem Ordner website:  node --test "tests/*.test.js"
const test = require('node:test');
const assert = require('node:assert/strict');
const { istPreviewTag } = require('../regeln.js');

test('Vorstellung vor bekanntem Kinostart ist eine Preview', () => {
  assert.equal(istPreviewTag('2027-01-07', '2026-12-27'), true);
  assert.equal(istPreviewTag('2027-01-07', '2027-01-05'), true);
});

test('Vorabend, Starttag und spätere Tage sind keine Preview', () => {
  assert.equal(istPreviewTag('2027-01-07', '2027-01-06'), false);
  assert.equal(istPreviewTag('2027-01-07', '2027-01-07'), false);
  assert.equal(istPreviewTag('2027-01-07', '2027-01-20'), false);
});

test('Vorabend über den Jahreswechsel', () => {
  assert.equal(istPreviewTag('2027-01-01', '2026-12-31'), false);
  assert.equal(istPreviewTag('2027-01-01', '2026-12-30'), true);
});

test('Ohne bekannten Kinostart nie eine Preview', () => {
  for (const ks of [undefined, null, '']) assert.equal(istPreviewTag(ks, '2026-12-21'), false);
});
