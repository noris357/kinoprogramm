# Neue Stadt oder Region aufnehmen

Standardprozess, abgeleitet aus Hamburg (Pilot am 23.11.2026 mit 6 Kinos, am 19.12. mit 24 Kinos) und Berlin (65 Kinos am 21.12.2026).
Der Besitzer entscheidet an drei Stellen: Zuschnitt (Schritt 1), Kinoliste (Schritt 2) und Merge (Schritt 6).

Platzhalter: `<id>` ist die Kennung in Kleinbuchstaben ohne Umlaute, z. B. `muenchen`.

## 1. Zuschnitt festlegen (Besitzer)

- Name, Kurzname und `<id>`
- Eine Stadt mit Bezirken als Filter (wie Hamburg, Berlin) oder mehrere Städte als Filter (wie Nürnberg, Fürth, Erlangen)
- Sollen alle Kinos hinein oder zuerst ein Pilot?

## 2. Kinos und Quellen suchen (Claude, Freigabe durch den Besitzer)

Zuerst die vollständige Kinoliste, dann je Kino die beste Quelle. In dieser Reihenfolge prüfen, weil die ersten Punkte kaum neuen Code brauchen:

1. **Vorhandene Ausleser:** Cineamo (Cineplex, CinemaxX, UCI und viele kleinere), von Cineamo betriebene Kinowebsites, CineStar, premiumkino, Kinopolis, Yorck, critic.de
2. **Sammelseite der Stadt:** eine Seite für viele Programmkinos (Berlin: indiekino.de mit 47 Kinos)
3. **Eigene Website des Kinos:** neuer Ausleser, nur wenn 1 und 2 nichts liefern

Je Quelle festhalten: Erlaubt `robots.txt` den Abruf? Wie weit reicht das Programm? Fehlen Sondervorstellungen? Sind Jahr, Regie und Land dabei?
Reicht eine Quelle nur wenige Tage, eine zweite ergänzen (Berlin: yorck.de zusätzlich zu indiekino.de).
Lädt eine Kinoseite ihr Programm erst im Browser nach (oft über kinoheld), fehlt es im Quelltext. Dann critic.de oder Cineamo nehmen (München: NEO Kinos, Leopold, ABC).
Bot-Schutz nie umgehen. Kinos ohne brauchbare Quelle weglassen und mit Grund notieren.

**Ergebnis:** Tabelle mit Kino, Ort oder Bezirk, Quelle, Reichweite und Aufwand, dazu die Liste der fehlenden Kinos. Erst nach der Freigabe weiter.

## 3. Region anlegen

| Datei | Eintrag |
| --- | --- |
| `daten/regionen.json` | Neue Region, jedes Kino mit Ort in `kinoOrte`, `start` ist der Tag des ersten Laufs |
| `daten/quellen.json` | Offizielle Programmseite je Kino, Name genau wie im Ausleser |
| `tools/quellen/<id>/alle.ps1` | Funktion, die alle Ausleser der Region aufruft, dazu nicht angebundene Kinos mit Grund |
| `tools/quellen/cineamo.ps1` und andere gemeinsame Ausleser | Kinos der Region ergänzen |
| `daten/<id>/festivals.json` | Festivalkalender (Schritt 5), Aufbau wie in Berlin |
| `daten/festival-quellen.json` | Übersichtsseiten für die Festivalprüfung |
| `index.html` | Auswahl `region-wahl` und `DATEIEN` |
| `app.js` | `ORT_ENDE` und Text im Impressum |
| `.github/workflows/aktualisieren.yml` | Auslesen (mit `continue-on-error`), `build-data.ps1` und `git add` |
| `CLAUDE.md` | Quellen und Besonderheiten in einem Absatz |

`tests/regionen.test.js` prüft diese Stellen und nennt, was fehlt. Nur den Absatz in `CLAUDE.md` prüft er nicht.
Beobachtung, Prüfliste und Festivalprüfung lesen `regionen.json` und brauchen keine Anpassung.

## 4. Probelauf aus der Cloud

Workflow „Probelauf einer Region“ auf dem Branch starten. Er ändert weder das Repository noch die Website.
Die erzeugten Daten hängen als Paket `probelauf` am Lauf. Daraus `data-<id>.js` und `daten/<id>/` als Startdaten in den Branch übernehmen.
Ein Test auf dem eigenen Rechner reicht nicht, denn CinemaxX und UCI sperren nur Abrufe aus der Cloud.

- Jedes Kino steht auf `ok`. Bei `FEHLER` mit „Keine Vorstellungen gefunden“ auf der Kinoseite nachsehen, ob es gerade wirklich kein Programm gibt.
- Je Kinotyp ein Kino (Kette, Sammelseite, eigene Website) für zwei Tage mit der Website vergleichen.
- Sperrt eine Quelle die Cloud: andere Quelle suchen. Der lokale Lauf (`tools/lokal.ps1`) ist nur der letzte Ausweg und bisher nur für Hamburg gebaut.

## 5. Inhalte bereinigen

- **Nur Filme:** Liste der neuen Titel durchgehen, Regeln in `CLAUDE.md`. Muster in `daten/ausschluss.txt` gegen alle Regionen testen, damit kein echter Film verschwindet.
- **Titel:** abweichende Schreibweisen, Sneaks und Kurzfilmprogramme in `daten/titel-korrekturen.json`.
- **Festivals:** Termine von der Seite des Festivals selbst, nicht aus Übersichten oder dem eigenen Bestand. In Hamburg waren zwei Termine falsch, einer geschätzt und einer aus dem eigenen Bestand abgeleitet. Ohne bestätigten Termin kein Datum eintragen.

## 6. Prüfen und veröffentlichen

1. `node --test "tests/*.test.js"` und alle `tests/*.test.ps1`
2. Neue Region im Browser ansehen, am Handy und am Rechner: Programm, Kinos, Ortsfilter, Festivals. Danach kurz die bestehenden Regionen.
3. Pull Request mit Kinoliste, fehlenden Kinos und bekannten Lücken
4. Merge nur auf ausdrücklichen Wunsch des Besitzers
5. Gleich danach „Kinoprogramm aktualisieren“ von Hand starten. Vorher fehlen Plakate und Jahre, und alte Filme können als Preview erscheinen.

## 7. Nachkontrolle in der ersten Woche

- **Nächster Tag:** `daten/<id>/letzter-lauf.json` auf Fehler prüfen und Prüfliste abarbeiten. Bei einer neuen Region ist sie anfangs lang.
- **Nach dem ersten Wechsel der Kinowoche (Donnerstag):** Hat jedes Kino neue Termine?
- **Nach einer Woche:** Kinos, die durchgehend fehlschlagen, reparieren oder herausnehmen. Neue Erkenntnisse hier ergänzen.

**Fertig** ist eine Region, wenn alle freigegebenen Kinos sieben Tage lang gelesen wurden oder ihr Ausfall erklärt ist, die Prüfliste entschieden ist und der Festivalkalender steht.
