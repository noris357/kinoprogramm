// Regeln ohne Bezug zur Seite, damit sie sich einzeln testen lassen (tests/regeln.test.js).
// Im Browser als KinoRegeln verfügbar, wird vor app.js geladen.
(function (ziel) {
  const tagDavor = (s) => { const d = new Date(`${s}T12:00:00Z`); d.setUTCDate(d.getUTCDate() - 1); return d.toISOString().slice(0, 10); };

  // Preview: nur bei bekanntem deutschem Kinostart (TMDB) und einer Vorstellung davor.
  // Der Vorabend zählt nicht: Viele Kinos zeigen Mittwochabend schon den Donnerstagsstart.
  // Ohne Kinostart ist es ein normaler Film, auch bei nur einer Vorstellung.
  function istPreviewTag(kinostart, tag) {
    return Boolean(kinostart) && tag < tagDavor(String(kinostart));
  }

  const regeln = { istPreviewTag };
  if (typeof module !== 'undefined' && module.exports) module.exports = regeln;
  else ziel.KinoRegeln = regeln;
})(typeof window !== 'undefined' ? window : globalThis);
