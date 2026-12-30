// Regeln ohne Bezug zur Seite, damit sie sich einzeln testen lassen (tests/regeln.test.js).
// Im Browser als KinoRegeln verfügbar, wird vor app.js geladen.
(function (ziel) {
  const tagDavor = (s) => { const d = new Date(`${s}T12:00:00Z`); d.setUTCDate(d.getUTCDate() - 1); return d.toISOString().slice(0, 10); };

  // Preview: Vorstellung vor dem deutschen Kinostart (TMDB).
  // Der Vorabend zählt nicht: Viele Kinos zeigen Mittwochabend schon den Donnerstagsstart.
  // Ersatzregel ohne Kinostart: neuer Film (Produktionsjahr dieses oder letztes Jahr oder unbekannt),
  // der bei uns noch nie gelaufen ist (erster Termin überhaupt heute oder später). Dann zählen alle Termine der Woche.
  function istPreviewTag({ kinostart, jahr, erster, heute }, tag) {
    if (kinostart) return tag < tagDavor(String(kinostart));
    const j = parseInt(jahr, 10);
    return (!j || j >= Number(heute.slice(0, 4)) - 1) && erster >= heute;
  }

  const regeln = { istPreviewTag };
  if (typeof module !== 'undefined' && module.exports) module.exports = regeln;
  else ziel.KinoRegeln = regeln;
})(typeof window !== 'undefined' ? window : globalThis);
