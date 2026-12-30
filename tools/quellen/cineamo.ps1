# Ausleser fuer Kinos ueber die Plattform cineamo.com (robots.txt erlaubt alle Abrufe).
# Genutzt fuer Kinos, deren eigene Seiten automatische Abrufe sperren oder nur ueber kinoheld laufen:
# Cineplex Fuerth, CinemaxX Hamburg, UCI Hamburg (Mundsburg, Wandsbek), FilmRaum Hamburg und die Berliner Ketten.
# Die Kinoseite /de-DE/kinos/<kennung> enthaelt das Programm der naechsten etwa sieben Tage im eingebetteten
# Seitenzustand: je Film ein Link /de-DE/filme/<name> (Titel dort oft englisch), darunter Listeneintraege je Tag
# ("li","JJJJ-MM-TT"). Den deutschen Titel und das Jahr liefert die Filmseite: <title>Titel (2026) – ...</title>.
# Sondervorstellungen und weiter entfernter Vorverkauf fehlen bei Cineamo. Fuer Cineplex Fuerth ergaenzt deshalb
# eine im Browser gespeicherte Seite in eingang/ (cineplex.ps1).

$script:CineamoKinos = @(
  # Startseite: Spieltage verlinken auf die Kinoseite statt auf Cineamo
  @{ Kino = 'Cineplex Fürth'; Kennung = 'cineplex-fuerth'; Region = 'nuernberg'; Startseite = 'https://www.cineplex.de/fuerth/' }
  @{ Kino = 'CinemaxX Hamburg-Dammtor'; Kennung = 'cinemaxx-hamburg-dammtor'; Region = 'hamburg' }
  @{ Kino = 'CinemaxX Hamburg-Wandsbek'; Kennung = 'cinemaxx-hamburg-wandsbek'; Region = 'hamburg' }
  @{ Kino = 'CinemaxX Hamburg-Harburg'; Kennung = 'cinemaxx-hamburg-harburg'; Region = 'hamburg' }
  @{ Kino = 'FilmRaum Hamburg'; Kennung = 'filmraum'; Region = 'hamburg' }   # eigene Seite nur ueber kinoheld
  # UCI sperrt die Cloud. Ueber Cineamo kommt die laufende Woche, den laengeren Vorverkauf liefert der lokale Lauf (uci.ps1).
  @{ Kino = 'UCI Hamburg-Mundsburg'; Kennung = 'uci-kinowelt-mundsburg'; Region = 'hamburg' }
  @{ Kino = 'UCI Hamburg-Wandsbek'; Kennung = 'uci-kinowelt-wandsbek'; Region = 'hamburg' }
  # Berlin: Ketten, deren eigene Seiten sperren (cineplex.de, cinemaxx.de) oder die Cloud sperren (UCI),
  # und kleinere Kinos, die nicht bei indiekino stehen
  @{ Kino = 'Cineplex Alhambra'; Kennung = 'cineplex-alhambra-berlin'; Region = 'berlin' }
  @{ Kino = 'Cineplex Neukölln Arcaden'; Kennung = 'cineplex-neukoelln'; Region = 'berlin' }
  @{ Kino = 'Cineplex Spandau'; Kennung = 'cineplex-spandau'; Region = 'berlin' }
  @{ Kino = 'Cineplex Titania'; Kennung = 'cineplex-titania'; Region = 'berlin' }
  @{ Kino = 'CinemaxX Potsdamer Platz'; Kennung = 'cinemaxx-berlin'; Region = 'berlin' }
  @{ Kino = 'UCI Kinowelt am Eastgate'; Kennung = 'uci-kinowelt-am-eastgate'; Region = 'berlin' }
  @{ Kino = 'UCI Kinowelt Gropius Passagen'; Kennung = 'uci-kinowelt-gropius-passagen-luxe'; Region = 'berlin' }
  @{ Kino = 'UCI Luxe Mercedes Platz'; Kennung = 'uci-east-side-gallery-luxe'; Region = 'berlin' }
  @{ Kino = 'CineMotion Hohenschönhausen'; Kennung = 'cinemotion-berlin-hohenschoenhausen'; Region = 'berlin' }
  @{ Kino = 'Colosseum Berlin'; Kennung = 'colosseum-filmtheater'; Region = 'berlin' }
  @{ Kino = 'Astra Filmpalast'; Kennung = 'astra-filmpalast-berlin'; Region = 'berlin' }
  @{ Kino = 'Kino Spreehöfe'; Kennung = 'kino-spreehoefe'; Region = 'berlin' }
  @{ Kino = 'Thalia Movie Magic'; Kennung = 'thalia-kino-berlin'; Region = 'berlin' }
  # Muenchen: Kinos ohne eigenen Ausleser (tools/quellen/muenchen)
  @{ Kino = 'CinemaxX München'; Kennung = 'cinemaxx-muenchen'; Region = 'muenchen' }
  @{ Kino = 'Astor Film Lounge im Arri'; Kennung = 'astor-film-lounge-im-arri'; Region = 'muenchen' }
  @{ Kino = 'Astor Cinema Lounge im Bayerischen Hof'; Kennung = 'astor-cinema-lounge-im-bayerischen-hof'; Region = 'muenchen' }
  @{ Kino = 'Theatiner Filmkunst'; Kennung = 'theatiner-film'; Region = 'muenchen' }
  @{ Kino = 'Museum-Lichtspiele'; Kennung = 'museum-lichtspiele'; Region = 'muenchen' }
  @{ Kino = 'Studio Isabella'; Kennung = 'studio-isabella'; Region = 'muenchen' }
  @{ Kino = 'Cadillac & Veranda'; Kennung = 'cadillac-veranda-kino'; Region = 'muenchen' }
  # NEO Kinos und Leopold: eigene Seiten laden das Programm erst ueber kinoheld nach
  @{ Kino = 'Arena Filmtheater'; Kennung = 'arena-filmtheater'; Region = 'muenchen' }
  @{ Kino = 'Monopol München'; Kennung = 'monopol'; Region = 'muenchen' }
  @{ Kino = 'Neues Maxim'; Kennung = 'neues-maxim'; Region = 'muenchen' }
  @{ Kino = 'Leopold'; Kennung = 'leopold'; Region = 'muenchen' }
  @{ Kino = 'Neues Rex'; Kennung = 'neues-rex-filmtheater'; Region = 'muenchen' }
  @{ Kino = 'Kino Solln'; Kennung = 'kino-solln'; Region = 'muenchen' }
)
$script:CineamoTitel = @{}   # Filmseite -> deutscher Titel und Jahr, einmal je Lauf abrufen

function Get-CineamoProgramme([string]$Region) {
  foreach ($k in $script:CineamoKinos | Where-Object { $_.Region -eq $Region }) {
    $url = "https://www.cineamo.com/de-DE/kinos/$($k.Kennung)"
    $erg = New-KinoErgebnis $k.Kino $url
    try {
      $roh = Get-Seite $url
      $einmal = @{}
      $filme = New-Object System.Collections.Generic.List[object]
      # Seit Dezember 2026 als fertiges HTML: je Eintrag <li class="flex flex-col space-y-4"> mit Filmlink
      # (text-cyan) oder ohne Filmseite (z. B. "Sneak Preview", nur <span>), darunter Tage wie "Mi., 16. Dez.".
      # Eintraege ohne Filmseite werden uebersprungen, ihre Tage gehoeren keinem anderen Film.
      $heute = Get-Heute
      $monate = @{ 'Jan' = 1; 'Feb' = 2; 'Mär' = 3; 'Mrz' = 3; 'Apr' = 4; 'Mai' = 5; 'Jun' = 6; 'Jul' = 7; 'Aug' = 8; 'Sep' = 9; 'Okt' = 10; 'Nov' = 11; 'Dez' = 12 }
      foreach ($b in [regex]::Split($roh, '<li class="flex flex-col space-y-4">') | Select-Object -Skip 1) {
        $m = [regex]::Match($b, '^<a href="/de-DE/filme/([^"]+)" class="text-body-bold-14 text-cyan[^"]*">([^<]+)</a>')
        if (-not $m.Success) { continue }
        $tage = @(foreach ($t in [regex]::Matches($b, '<span class="text-body-bold-12[^"]*">[^<]*?(\d{1,2})\. ([A-Za-zä]{3})[a-z]*\.?</span>')) {
          $mo = $monate[$t.Groups[2].Value]; if (-not $mo) { continue }
          # Jahr fehlt: liegt der Monat deutlich vor dem heutigen, ist es das naechste Jahr
          $j = $heute.Year; if ($mo -lt $heute.Month - 1) { $j++ }
          (Get-Date -Year $j -Month $mo -Day ([int]$t.Groups[1].Value)).ToString('yyyy-MM-dd')
        })
        $filme.Add(@{ Name = $m.Groups[1].Value; Titel = [System.Net.WebUtility]::HtmlDecode($m.Groups[2].Value); Tage = $tage })
      }
      # Frueheres Format: Programm im eingebetteten Seitenzustand, Tage als ("li","JJJJ-MM-TT")
      if (-not $filme.Count) {
        $html = $roh.Replace('\"', '"')
        $kennTitel = '","className":"text-body-bold-14 text-cyan hover:underline self-start","children":"'
        foreach ($b in [regex]::Split($html, '"href":"/de-DE/filme/') | Select-Object -Skip 1) {
          $m = [regex]::Match($b, '^([^"]+)' + [regex]::Escape($kennTitel) + '([^"]+)"')
          if (-not $m.Success) { continue }
          # Nur die Tage dieses Films, bis zum naechsten Eintrag (auch einem ohne Filmseite, Klasse text-white)
          $ende = $b.IndexOf('text-body-bold-14 text-', $m.Length); if ($ende -lt 0) { $ende = $b.Length }
          $tage = @([regex]::Matches($b.Substring(0, $ende), '"li","(\d{4}-\d\d-\d\d)"') | ForEach-Object { $_.Groups[1].Value })
          $filme.Add(@{ Name = $m.Groups[1].Value; Titel = ($m.Groups[2].Value -replace '\\u0026', '&'); Tage = $tage })
        }
      }
      foreach ($f in $filme) {
        $name = $f.Name
        $tage = @($f.Tage | Sort-Object -Unique)
        if (-not $tage.Count) { continue }
        if (-not $script:CineamoTitel.ContainsKey($name)) {
          $info = @{ Titel = $f.Titel; Jahr = $null }
          try {
            # "<title>Titel (2026) – Film, ...</title>" oder neuer "<title>Titel – 37 Bewertungen (Ø 7,6)</title>"
            $t = [regex]::Match((Get-Seite "https://www.cineamo.com/de-DE/filme/$name"), '<title>([^<]+?)(?: \((\d{4})\) – [^<]*| – \d+ Bewertungen[^<]*)</title>')
            if ($t.Success) { $info.Titel = [System.Net.WebUtility]::HtmlDecode($t.Groups[1].Value); if ($t.Groups[2].Success) { $info.Jahr = $t.Groups[2].Value } }
          } catch { }
          $script:CineamoTitel[$name] = $info
        }
        $info = $script:CineamoTitel[$name]
        foreach ($d in $tage) {
          $s = "$($info.Titel)|$d"
          if ($einmal.ContainsKey($s)) { continue }
          $einmal[$s] = $true
          $erg.Termine.Add([pscustomobject]@{ Titel = $info.Titel; Datum = $d; Jahr = $info.Jahr; Link = $(if ($k.Startseite) { $k.Startseite } else { "https://www.cineamo.com/de-DE/filme/$name" }) })
        }
      }
      $alle = @($erg.Termine | ForEach-Object Datum | Sort-Object)
      $erg.Von = (Get-Heute).ToString('yyyy-MM-dd')
      $erg.Bis = if ($alle.Count) { $alle[-1] } else { $erg.Von }
      $erg.Ok = $alle.Count -gt 0
      if (-not $erg.Ok) { $erg.Fehler = 'Keine Vorstellungen gefunden' }
    } catch { $erg.Fehler = $_.Exception.Message }
    $erg
  }
}
