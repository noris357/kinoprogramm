// Open Screen ist ein Kurzfilmprogramm und nie eine Preview, geprüft an den erzeugten Daten und an app.js.
// Aufruf aus dem Ordner website:  node --test "tests/*.test.js"
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const lies = (datei) => fs.readFileSync(path.join(__dirname, '..', datei), 'utf8');

for (const { datei } of JSON.parse(lies('daten/regionen.json').replace(/^\uFEFF/, '')).regionen) {
  test(`${datei}: kein eigener Film „Open Screen“`, () => {
    const window = {};
    new Function('window', lies(datei))(window);
    const titel = window.KINO_DATA.filme.map((f) => f[0]);
    assert.ok(titel.length > 0);
    assert.deepEqual(titel.filter((t) => /\bopen[\s-]screen\b/i.test(t)), []);
  });
}

test('Kurzfilmprogramme sind von Highlights und damit von Previews ausgenommen', () => {
  const m = lies('app.js').match(/const OHNE_HIGHLIGHT = \/(.+)\/;/);
  assert.ok(m, 'OHNE_HIGHLIGHT nicht in app.js gefunden');
  const ohne = new RegExp(m[1]);
  assert.equal(ohne.test('Kurzfilmprogramm'), true);
  assert.equal(ohne.test('We Are All Strangers'), false);
});
