// Datumslinks auf der Website fuehren zum Kino, nicht zu einem Portal
const test = require('node:test');
const assert = require('node:assert');
const fs = require('node:fs');
const path = require('node:path');

const wurzel = path.join(__dirname, '..');
const FREMD = /^mailto:|^https?:\/\/(www\.)?(cineamo\.com|indiekino\.de|kino-zeit\.de|artechock\.de|[a-z0-9-]+\.critic\.de)\//;
const { regionen } = JSON.parse(fs.readFileSync(path.join(wurzel, 'daten/regionen.json'), 'utf8').replace(/^\uFEFF/, ''));

for (const region of regionen) {
  test(`${region.name}: Links führen zum Kino`, () => {
    const text = fs.readFileSync(path.join(wurzel, region.datei), 'utf8').replace(/^\uFEFF/, '');
    const daten = JSON.parse(text.slice(text.indexOf('{'), text.lastIndexOf('}') + 1));
    const fremd = [...daten.kinoLinks, ...(daten.filmLinks || [])].filter((l) => l && FREMD.test(l));
    assert.deepStrictEqual(fremd, []);
  });
}
