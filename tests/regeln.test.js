// Aufruf aus dem Ordner website:  node --test "tests/*.test.js"
const test = require('node:test');
const assert = require('node:assert/strict');
const { istPreviewTag } = require('../regeln.js');
const rest = { jahr: '2026', erster: '2026-12-21', heute: '2026-12-21' };

test('Vorstellung vor bekanntem Kinostart ist eine Preview', () => {
  assert.equal(istPreviewTag({ kinostart: '2027-01-07', ...rest }, '2026-12-27'), true);
  assert.equal(istPreviewTag({ kinostart: '2027-01-07', ...rest }, '2027-01-05'), true);
});

test('Vorabend, Starttag und spätere Tage sind keine Preview', () => {
  assert.equal(istPreviewTag({ kinostart: '2027-01-07', ...rest }, '2027-01-06'), false);
  assert.equal(istPreviewTag({ kinostart: '2027-01-07', ...rest }, '2027-01-07'), false);
  assert.equal(istPreviewTag({ kinostart: '2027-01-07', ...rest }, '2027-01-20'), false);
});

test('Vorabend über den Jahreswechsel', () => {
  assert.equal(istPreviewTag({ kinostart: '2027-01-01', ...rest }, '2026-12-31'), false);
  assert.equal(istPreviewTag({ kinostart: '2027-01-01', ...rest }, '2026-12-30'), true);
});

test('Ohne Kinostart: neuer Film, der noch nie lief, ist eine Preview', () => {
  for (const kinostart of [undefined, null, '']) {
    for (const jahr of ['2026', '2025', null]) assert.equal(istPreviewTag({ ...rest, kinostart, jahr }, '2026-12-24'), true);
  }
});

test('Ohne Kinostart: ältere oder schon gelaufene Filme sind keine Preview', () => {
  assert.equal(istPreviewTag({ ...rest, jahr: '2024' }, '2026-12-24'), false);
  assert.equal(istPreviewTag({ ...rest, erster: '2026-12-20' }, '2026-12-24'), false);
});
