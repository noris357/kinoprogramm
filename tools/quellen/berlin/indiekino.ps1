# Ausleser fuer die Berliner Programmkinos ueber indiekino.de (robots.txt sperrt nur /werbung/).
# Eine Seite enthaelt das Programm von rund 47 Kinos, darunter alle Yorck-Haeuser:
#   https://www.indiekino.de/kinoprogramm/de/berlin/film_kino
# Aufbau: je Film ein Block <div id='gp_N' class='gp gp_filme_termine ...'> mit
#   <h2><span class='titel'><a href='/film/de/<name>'>Titel</a></span></h2>
#   <p>(Originaltitel) | Land Jahr | Genre | R: Regie | FSK</p>
# darunter je Kino <h3 class='kino ...'><a href='/kinoprogramm/de/berlin/kinos/<kennung>'>Name</a></h3>
# und je Vorstellung <p class='datum'>21.12. – Mo</p> (heute: <span class='heute'>HEUTE</span>,
# weitere Vorstellungen am selben Tag mit leerem Datum) sowie ein Link zur Kartenreservierung.
# Die Seite reicht nur bis zum naechsten Mittwoch (rund vier Tage). Taeglich gelesen fuellt sich das Programm.

# Kennung bei indiekino -> Name auf unserer Seite (Bezirk steht in daten/regionen.json unter kinoOrte)
$script:IndiekinoKinos = [ordered]@{
  'berlin_acud_kino'                            = 'Acud Kino'
  'berlin_adria-filmtheater'                    = 'Adria Filmtheater'
  'berlin_b-ware_ladenkino'                     = 'b-ware! Ladenkino'
  'berlin_babylon'                              = 'Babylon Mitte'
  'berlin_babylon_kreuzberg'                    = 'Babylon Kreuzberg'
  'berlin_bali-kino'                            = 'Bali-Kino'
  'berlin_blauer_stern_pankow'                  = 'Blauer Stern Pankow'
  'berlin_brotfabrikkino'                       = 'Brotfabrik Kino'
  'berlin_bundesplatz-kino'                     = 'Bundesplatz-Kino'
  'berlin_capitol_dahlem'                       = 'Capitol Dahlem'
  'berlin_casablanca'                           = 'Casablanca Berlin'
  'berlin_central_hackescher_markt'             = 'Central Kino'
  'berlin_cinema_paris'                         = 'Cinema Paris'
  'berlin_city_kino_wedding'                    = 'City Kino Wedding'
  'berlin_cosima-filmtheater'                   = 'Cosima Filmtheater'
  'berlin_delphi_filmpalast'                    = 'Delphi Filmpalast'
  'berlin_delphi_lux'                           = 'Delphi Lux'
  'berlin_eva-lichtspiele'                      = 'Eva-Lichtspiele'
  'berlin_filmrauschpalast'                     = 'Filmrauschpalast'
  'berlin_filmtheater_am_friedrichshain'        = 'Filmtheater am Friedrichshain'
  'berlin_fsk_am_oranienplatz'                  = 'fsk Kino'
  'berlin_hackesche_hoefe_kino'                 = 'Hackesche Höfe Kino'
  'berlin_il_kino_kino-bar-bistro'              = 'Il Kino'
  'berlin_international'                        = 'Kino International'
  'berlin_kant_kino'                            = 'Kant Kino'
  'berlin_kino_im_kulturhaus-spandau'           = 'Kino im Kulturhaus Spandau'
  'berlin_kino_im_zeiss-grossplanetarium'       = 'Zeiss-Großplanetarium'
  'berlin_kino_intimes'                         = 'Kino Intimes'
  'berlin_kino_zukunft'                         = 'Kino Zukunft'
  'berlin_klick_kino'                           = 'Klick Kino'
  'berlin_krokodil'                             = 'Krokodil'
  'berlin_lichtblick-kino'                      = 'Lichtblick-Kino'
  'berlin_moviemento'                           = 'Moviemento'
  'berlin_neues_off'                            = 'Neues Off'
  'berlin_odeon'                                = 'Odeon Berlin'
  'berlin_passage'                              = 'Passage Berlin'
  'berlin_rollberg_kinos'                       = 'Rollberg Kinos'
  'berlin_sinema_transtopia'                    = 'Sinema Transtopia'
  'berlin_sputnik_suedstern'                    = 'Sputnik Südstern'
  'berlin_tilsiter-lichtspiele'                 = 'Tilsiter-Lichtspiele'
  'berlin_toni_und_tonino'                      = 'Toni & Tonino'
  'berlin_union_filmtheater'                    = 'Union Filmtheater Friedrichshagen'
  'berlin_wolf'                                 = 'Wolf Kino'
  'berlin_xenon'                                = 'Xenon'
  'berlin_yorck-kino'                           = 'Yorck Kino'
  'berlin_zeughauskino'                         = 'Zeughauskino'
  'kino_arsenal_im_silent_green_kulturquartier' = 'Arsenal Kino'
}

function Get-IndiekinoProgramme {
  $basis = 'https://www.indiekino.de'
  $ergebnisse = [ordered]@{}
  $einmal = @{}
  foreach ($kennung in $script:IndiekinoKinos.Keys) {
    $ergebnisse[$kennung] = New-KinoErgebnis $script:IndiekinoKinos[$kennung] "$basis/kinoprogramm/de/berlin/kinos/$kennung"
  }
  $fehler = $null
  $letzterTag = $null
  try {
    $html = Get-Seite "$basis/kinoprogramm/de/berlin/film_kino"
    $heute = (Get-Heute).ToString('yyyy-MM-dd')
    $unbekannt = @{}
    foreach ($f in [regex]::Split($html, "<div\s+id='gp_\d+' class='gp gp_filme_termine") | Select-Object -Skip 1) {
      # Titel samt Zusatz vor dem Link, z. B. "Preview: <a href='/film/de/...'>We Are All Strangers</a>"
      $t = [regex]::Match($f, "<h2><span class='titel[^']*'>(.*?)</span>")
      if (-not $t.Success) { continue }
      $titel = [System.Net.WebUtility]::HtmlDecode(($t.Groups[1].Value -replace '<[^>]+>', '')).Trim() -replace '\s+', ' '
      if (-not $titel) { continue }
      $a = [regex]::Match($t.Groups[1].Value, "<a href='(/film/de/[^']+)'")
      $filmseite = if ($a.Success) { $basis + $a.Groups[1].Value } else { $null }
      # Angaben: "(Originaltitel) | Land Jahr | Genre | R: Regie | FSK"
      $info = [System.Net.WebUtility]::HtmlDecode([regex]::Match($f, "</h2><p>([^<]*)</p>").Groups[1].Value)
      $jahr = $null; $land = $null; $regie = $null
      foreach ($teil in $info -split '\s*\|\s*') {
        # "Frankreich 2026", auch "DDR 1964/1965" (Jahr der Fertigstellung zaehlt)
        $lj = [regex]::Match($teil, '^(.*?)\s*((?:19|20)\d\d)(?:/\d{2,4})?$')
        if ($lj.Success -and -not $jahr -and $teil -notmatch '^\(') {
          $jahr = $lj.Groups[2].Value
          if ($lj.Groups[1].Value) { $land = $lj.Groups[1].Value.Trim() }
        }
        if ($teil -match '^R:\s*(.+)$') { $regie = $Matches[1].Trim() }
      }
      # Je Kino die Vorstellungen
      foreach ($k in [regex]::Split($f, "<h3 class='kino") | Select-Object -Skip 1) {
        $km = [regex]::Match($k, "^[^>]*><a href='/kinoprogramm/de/berlin/kinos/([^']+)'>([^<]+)</a>")
        if (-not $km.Success) { continue }
        $kennung = $km.Groups[1].Value
        if (-not $ergebnisse.Contains($kennung)) { $unbekannt[$kennung] = $km.Groups[2].Value; continue }
        $erg = $ergebnisse[$kennung]
        $tag = $null
        foreach ($v in [regex]::Split($k, "<div class='termin ") | Select-Object -Skip 1) {
          $d = [regex]::Match($v, "<p class='datum'>(.*?)</p>")
          if ($d.Success) {
            if ($d.Groups[1].Value -match 'heute') { $tag = $heute }
            elseif ($d.Groups[1].Value -match '(\d{1,2})\.(\d{1,2})\.') { $tag = ConvertTo-IsoDatum ([int]$Matches[1]) ([int]$Matches[2]) }
            # leeres Datum: weitere Vorstellung am selben Tag
          }
          if (-not $tag) { continue }
          if (-not $letzterTag -or $tag -gt $letzterTag) { $letzterTag = $tag }
          # Link: Reservierungsseite des Kinos, bei kinoheld lieber die Filmseite bei indiekino
          $res = [regex]::Match($v, "<span class='res_box'[^>]*>[^<]*<a href='([^']+)'").Groups[1].Value
          $link = if ($res -and $res -notmatch 'kinoheld') { $res } elseif ($filmseite) { $filmseite } else { $erg.Url }
          $s = "$kennung|$titel|$tag"
          if ($einmal.ContainsKey($s)) { continue }
          $einmal[$s] = $true
          $termin = [ordered]@{ Titel = $titel; Datum = $tag }
          if ($jahr) { $termin.Jahr = $jahr }
          if ($regie) { $termin.Regie = $regie }
          if ($land) { $termin.Land = $land }
          $termin.Link = $link
          $erg.Termine.Add([pscustomobject]$termin)
        }
      }
    }
    if ($unbekannt.Count) { Write-Warning ("indiekino: neue Kinos ohne Zuordnung: " + (($unbekannt.GetEnumerator() | ForEach-Object { "$($_.Key) ($($_.Value))" }) -join ', ')) }
  } catch { $fehler = $_.Exception.Message }

  # Zeitraum: die ganze Seite wurde gelesen, also gilt er fuer alle Kinos bis zum letzten Tag der Seite.
  # Kinos ohne Termine gelten als nicht gelesen, damit ein Fehler den Bestand nicht leert.
  foreach ($erg in $ergebnisse.Values) {
    $erg.Von = (Get-Heute).ToString('yyyy-MM-dd')
    $erg.Bis = if ($letzterTag) { $letzterTag } else { $erg.Von }
    $erg.Ok = (-not $fehler) -and $erg.Termine.Count -gt 0
    if (-not $erg.Ok) { $erg.Fehler = if ($fehler) { $fehler } else { 'Keine Vorstellungen gefunden' } }
    $erg
  }
}
