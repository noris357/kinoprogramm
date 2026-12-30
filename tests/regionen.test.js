// Ist jede Region aus daten/regionen.json überall eingetragen? Anleitung: docs/neue-region.md
// Aufruf aus dem Ordner website:  node --test "tests/*.test.js"
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const wurzel = path.join(__dirname, '..');
const lies = (datei) => fs.readFileSync(path.join(wurzel, datei), 'utf8').replace(/^\uFEFF/, '');
const json = (datei) => JSON.parse(lies(datei));

const regionen = json('daten/regionen.json').regionen;
const quellen = new Set(json('daten/quellen.json').kinos.map((k) => k.bezeichnung_in_excel));
const uebersichten = json('daten/festival-quellen.json').uebersichten;
const ausleser = fs.readdirSync(path.join(wurzel, 'tools/quellen'), { recursive: true })
  .filter((d) => String(d).endsWith('.ps1')).map((d) => lies(path.join('tools/quellen', String(d)))).join('\n');
const index = lies('index.html'), app = lies('app.js'), ablauf = lies('.github/workflows/aktualisieren.yml');
const ortEnde = new RegExp(app.match(/const ORT_ENDE = \/(.+)\/;/)[1]);
const impressum = app.match(/in Kinos in ([^.]+) laufen\./)[1];

for (const r of regionen) {
  test(`Region ${r.id}: vollständig eingetragen`, () => {
    const fehlt = [];
    const pruefe = (ok, text) => { if (!ok) fehlt.push(text); };
    const staedte = r.ortName === 'Bezirk' ? [r.kurz] : r.orte;

    pruefe(index.includes(`<option value="${r.id}">`), 'index.html: Auswahl region-wahl');
    pruefe(index.includes(`${r.id}: '${r.datei}'`), 'index.html: DATEIEN');
    for (const s of staedte) {
      pruefe(ortEnde.test(`Kino ${s}`), `app.js: ORT_ENDE ohne ${s}`);
      pruefe(impressum.includes(s), `app.js: Impressum ohne ${s}`);
    }
    pruefe(ausleser.includes(`function ${r.ausleser} `), `tools/quellen: Funktion ${r.ausleser}`);
    pruefe((uebersichten[r.id] || []).length, 'daten/festival-quellen.json: Übersichtsseiten');
    // Nürnberg ist im Workflow der Standard ohne -Region
    if (r.id !== 'nuernberg') {
      pruefe(ablauf.includes(`aktualisieren.ps1 -Region ${r.id}\n`), 'aktualisieren.yml: Auslesen');
      pruefe(ablauf.includes(`build-data.ps1 -Region ${r.id}\n`), 'aktualisieren.yml: build-data.ps1');
      pruefe(ablauf.includes(`git add ${r.datei} ${r.ordner} `), 'aktualisieren.yml: git add');
    }

    for (const d of [r.datei, `${r.ordner}/programm.json`, `${r.ordner}/festivals.json`]) pruefe(fs.existsSync(path.join(wurzel, d)), `Datei ${d}`);
    if (!fehlt.length) {
      const kinos = new Set([...json(`${r.ordner}/programm.json`).zeilen.map((z) => z.Kino), ...Object.keys(r.kinoOrte)]);
      for (const k of kinos) {
        pruefe(quellen.has(k), `daten/quellen.json: ${k}`);
        if (r.id !== 'nuernberg') pruefe(r.orte.includes(r.kinoOrte[k]), `daten/regionen.json: Ort für ${k}`);
      }
      for (const f of json(`${r.ordner}/festivals.json`).festivals) {
        for (const k of f.kinos || []) pruefe(kinos.has(k), `${r.ordner}/festivals.json: unbekanntes Kino ${k} (${f.id})`);
      }
    }
    assert.deepEqual(fehlt, []);
  });
}
