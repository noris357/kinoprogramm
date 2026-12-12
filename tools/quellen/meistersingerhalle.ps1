# Ausleser fuer Filmvorfuehrungen in der Meistersingerhalle Nuernberg (Filme mit Live-Orchester, Film-Touren).
# Die Seite der Halle liest den Veranstaltungskalender der Stadt (vk.nuernberg.de) ueber zwei offene JSON-Schnittstellen:
#   /api/events/search?text=Film&page=N   Textsuche, zehn Eintraege je Seite (ein Eintrag je Termin, mit allen Terminen)
#   /api/event/get?id=N                   Einzelveranstaltung mit Beschreibung
# Die Textsuche nach "Film" findet die Rubrik "Filmmusik & Shows" und Film-Touren ohne Rubrik (EOFT, Banff).
# Sie mischt Filmvorfuehrungen mit Konzerten und Musicals. Als Film gilt eine
# Veranstaltung nur, wenn die Beschreibung sagt, dass der Film auf Gross- oder Kinoleinwand gezeigt wird
# ("Leinwand-Animationen" reiner Filmmusik-Konzerte zaehlen nicht), oder wenn der Titel eine Film-Tour nennt.
# Die Schnittstelle antwortet langsam (rund 5 s je Abruf). Die Einordnung je Veranstaltung steht deshalb in
# daten/meistersingerhalle.json, Beschreibungen werden nur fuer neue Veranstaltungen abgerufen.
# rausgegangen.de fuehrt dieselben Termine, sperrt aber Abrufe durch Programme (robots.txt, Bot-Schutz).

function Test-MeistersingerhalleFilm($v) {
  $text = "$($v.TITEL) $($v.UNTERTITEL) $($v.BESCHREIBUNG)"
  foreach ($satz in [regex]::Split($text, '(?<=[.!?])\s+')) {
    if (($satz -match '(?i)(gro(ß|ss)(bild)?|kino)leinwand\b(?!-)') -and ($satz -match '(?i)zu sehen|gezeigt|seinen Lauf|projiziert')) { return 'leinwand' }
  }
  if ("$($v.TITEL)" -match '(?i)\bFilm ?(Tour|Festival)\b|Filmfestival') { return 'tour' }
  return ''
}

function Get-MeistersingerhalleProgramm {
  $erg = New-KinoErgebnis 'Meistersingerhalle Nürnberg' 'https://meistersingerhalle.nuernberg.de/veranstaltungen/suche'
  try {
    $basis = 'https://meistersingerhalle.nuernberg.de'
    $heute = (Get-Heute).ToString('yyyy-MM-dd')
    $datei = Join-Path (Resolve-Path "$PSScriptRoot/../..").Path 'daten/meistersingerhalle.json'
    $einordnung = @{}
    if (Test-Path $datei) { (Get-Content $datei -Raw -Encoding UTF8 | ConvertFrom-Json).veranstaltungen.PSObject.Properties | ForEach-Object { $einordnung[$_.Name] = $_.Value } }

    # Alle Veranstaltungen der Textsuche mit ihren Terminen
    $veranstaltungen = [ordered]@{}
    $letzterTag = $heute
    for ($seite = 1; $seite -le 30; $seite++) {
      $liste = Get-Seite ("$basis/api/events/search?text=Film&page=$seite") | ConvertFrom-Json
      if (-not $liste.VERANSTALTUNGEN) { break }
      foreach ($v in $liste.VERANSTALTUNGEN) {
        if ($v.ORT -notmatch '^Meistersingerhalle') { continue }
        $veranstaltungen[[string]$v.VERANSTALTUNGID] = $v
        foreach ($termin in $v.ALLETERMINE.PSObject.Properties.Name) { $d = $termin.Substring(0, 10); if ($d -gt $letzterTag) { $letzterTag = $d } }
      }
      if ($seite * 10 -ge [int]$liste.ANZAHLGESAMT) { break }
    }
    if (-not $veranstaltungen.Count) { throw 'Keine Veranstaltungen gefunden. Hat sich die Schnittstelle geaendert?' }

    $neu = @{}
    foreach ($id in $veranstaltungen.Keys) {
      if (-not $einordnung.ContainsKey($id)) {
        $d = (Get-Seite "$basis/api/event/get?id=$id" | ConvertFrom-Json).VERANSTALTUNGEN | Select-Object -First 1
        if (-not $d) { continue }
        $einordnung[$id] = [pscustomobject][ordered]@{ titel = $d.TITEL; film = (Test-MeistersingerhalleFilm $d) }
      }
      $neu[$id] = $einordnung[$id]
      $art = $einordnung[$id].film
      if (-not $art) { continue }
      $v = $veranstaltungen[$id]
      # Konzertfassungen nicht aufnehmen: "in Concert" oder "Live-Orchester" in Titel oder Untertitel
      if ("$($v.TITEL) $($v.UNTERTITEL)" -match '(?i)\bin\s+concert\b|live-?\s*orchester') { continue }
      $titel = ConvertFrom-Html $v.TITEL
      foreach ($termin in $v.ALLETERMINE.PSObject.Properties.Name) {
        if ($termin -notmatch '^\d{4}-\d\d-\d\d') { continue }
        $t = [pscustomobject]@{ Titel = $titel; Datum = $termin.Substring(0, 10); Link = "$basis/veranstaltung/$id" }
        if ($art -eq 'leinwand') { $t | Add-Member Reihe 'Film mit Live-Orchester' }
        $erg.Termine.Add($t)
      }
    }
    # Einordnung speichern, nur fuer Veranstaltungen, die noch im Kalender stehen
    $sortiert = [ordered]@{}
    foreach ($k in ($neu.Keys | Sort-Object)) { $sortiert[$k] = $neu[$k] }
    $inhalt = [ordered]@{ hinweis = 'Einordnung der Veranstaltungen der Meistersingerhalle (tools/quellen/meistersingerhalle.ps1). film: leinwand (Film mit Live-Orchester), tour (Film-Tour) oder leer (kein Film). Von Hand korrigierbar.'; veranstaltungen = $sortiert }
    [IO.File]::WriteAllText($datei, ($inhalt | ConvertTo-Json -Depth 4), (New-Object Text.UTF8Encoding $false))

    # Gelesen ist der ganze Kalender der Textsuche bis zum letzten Termin. Auch ohne Filmtermin ist das Ergebnis gueltig,
    # damit abgesagte Vorfuehrungen verschwinden.
    $erg.Von = $heute; $erg.Bis = $letzterTag; $erg.Ok = $true
  } catch { $erg.Fehler = $_.Exception.Message }
  $erg
}
