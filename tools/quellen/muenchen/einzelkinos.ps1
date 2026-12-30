# Ausleser fuer einzelne Muenchner Kinos mit eigener Website: Neues Rottmann, Cincinnati, Cinema, City Kinos,
# Werkstattkino, Forum 2 im Olympiadorf und tu film.
# Nutzt Add-Termin und Complete-KinoErgebnis aus hamburg/programmkinos.ps1.

# Zeitpunkt in UTC als Kalendertag in deutscher Zeit
function ConvertFrom-UtcTag([datetime]$Utc) {
  $tz = [TimeZoneInfo]::FindSystemTimeZoneById($(if ($IsLinux -or $IsMacOS) { 'Europe/Berlin' } else { 'W. Europe Standard Time' }))
  return [TimeZoneInfo]::ConvertTimeFromUtc([DateTime]::SpecifyKind($Utc, 'Utc'), $tz).ToString('yyyy-MM-dd')
}

# Kinowebsites, die Cineamo betreibt. /de/programm?date=all enthaelt im Seitenzustand (self.__next_f.push)
#   allContents: id, hasMovie, title, releaseYear    und je Vorstellung: contentId, name, startDatetime (UTC)
# Vorstellungen ohne Film (z. B. Kasperltheater im Cincinnati) stehen nicht in allContents und bleiben weg.
$script:CineamoWebsites = @(
  @{ Kino = 'Neues Rottmann'; Basis = 'https://www.neuesrottmann.de' }
  @{ Kino = 'Cincinnati München'; Basis = 'https://www.cincinnati-muenchen.de' }
)
function Get-CineamoWebsites {
  foreach ($k in $script:CineamoWebsites) {
    $erg = New-KinoErgebnis $k.Kino "$($k.Basis)/de/programm"
    $einmal = @{}
    try {
      $html = Get-Seite "$($k.Basis)/de/programm?date=all"
      $teile = foreach ($m in [regex]::Matches($html, 'self\.__next_f\.push\(\[1,("(?:[^"\\]|\\.)*")\]\)')) { "[$($m.Groups[1].Value)]" | ConvertFrom-Json }
      $zustand = $teile -join ''
      $filme = @{}
      foreach ($b in [regex]::Split($zustand, '\{"id":(?=\d+,"movieId":[^,]*,"hasCustomContent")') | Select-Object -Skip 1) {
        if ($b -notmatch '"hasMovie":true') { continue }
        $titel = [regex]::Match($b, '"title":("(?:[^"\\]|\\.)*")')
        if (-not $titel.Success) { continue }
        $filme[[regex]::Match($b, '^\d+').Value] = @{
          Titel = [string]("[$($titel.Groups[1].Value)]" | ConvertFrom-Json)
          Jahr = [regex]::Match($b, '"releaseYear":"?(\d{4})').Groups[1].Value }
      }
      foreach ($v in [regex]::Matches($zustand, '"contentId":(\d+),[^{}]*?"startDatetime":"(\d{4})-(\d\d)-(\d\d)T(\d\d):(\d\d)')) {
        $film = $filme[$v.Groups[1].Value]
        if (-not $film) { continue }
        $z = 2..6 | ForEach-Object { [int]$v.Groups[$_].Value }
        Add-Termin $erg $einmal $film.Titel (ConvertFrom-UtcTag (New-Object DateTime $z[0], $z[1], $z[2], $z[3], $z[4], 0)) @{
          Jahr = $film.Jahr; Link = "$($k.Basis)/de/programm/$($v.Groups[1].Value)" }
      }
    } catch { $erg.Fehler = $_.Exception.Message }
    Complete-KinoErgebnis $erg
  }
}

# Cinema: Die Programmuebersicht enthaelt die Daten als "var pmkinoFrontVars = {...}":
#   apiData.movies.items.<id>.title    apiData.performances.items.<id>.moviePk, timeUtc (Millisekunden)
function Get-CinemaMuenchenProgramm {
  $url = 'https://cinema-muenchen.com/de/programmuebersicht/'
  $erg = New-KinoErgebnis 'Cinema München' $url
  $einmal = @{}
  try {
    $m = [regex]::Match((Get-Seite $url), '(?m)var pmkinoFrontVars = (\{.*\});\s*$')
    if (-not $m.Success) { throw 'Keine Programmdaten gefunden' }
    $daten = ($m.Groups[1].Value | ConvertFrom-Json).apiData
    foreach ($p in $daten.performances.items.PSObject.Properties) {
      $film = $daten.movies.items.($p.Value.moviePk)
      if (-not $film) { continue }
      $utc = [DateTimeOffset]::FromUnixTimeMilliseconds([long]$p.Value.timeUtc).UtcDateTime
      Add-Termin $erg $einmal ([string]$film.title) (ConvertFrom-UtcTag $utc)
    }
  } catch { $erg.Fehler = $_.Exception.Message }
  Complete-KinoErgebnis $erg
}

# City Kinos (frueher City und Atelier): gehoeren zur Yorck-Gruppe, Seite wie yorck.de
function Get-CityKinosProgramm { Get-YorckProgramm 'City Kinos München' 'https://www.city-kinos.de' 'munich' }

# Wochentag eines Datums als Kuerzel, zum Abgleich mit der Angabe auf der Seite
function Get-WochentagKurz([string]$Datum) { @('So', 'Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa')[[int][datetime]::ParseExact($Datum, 'yyyy-MM-dd', $null).DayOfWeek] }

# Hinter einem senkrechten Strich stehen Hinweise, keine Titel: "BEARCAVE (OmU) | Letzte Vorstellung!", "TECHNICOLOR DREAMS** (DF) | 16mm".
function Get-WerkstattkinoTitel([string]$Text) {
  $t = ($Text -split '\s+\|\s+')[0] -replace '\*+', ''
  # Fassung und Hinweise in Klammern am Ende abtrennen, sonst bleibt der Titel in Grossbuchstaben
  do { $vorher = $t; $t = ($t -creplace '\s*\((?:O[a-zA-Z]*|DF|[a-z]+F|siehe [^)]*)\)\s*$', '').Trim() } while ($t -ne $vorher)
  $t
}

# Werkstattkino: Unten auf der Startseite steht eine Uebersicht mit Zeilen wie "Fr. 25.12. um 20.00 h: ARSA (OmU)".
function Get-WerkstattkinoProgramm {
  $url = 'https://www.werkstattkino.de/'
  $erg = New-KinoErgebnis 'Werkstattkino' $url
  $einmal = @{}
  $vorigesDatum = $null
  try {
    $html = Get-Seite $url
    $i = $html.LastIndexOf('PROGRAMMÜBERSICHT')
    if ($i -lt 0) { throw 'Keine Programmuebersicht gefunden' }
    foreach ($zeile in [regex]::Split($html.Substring($i), '</div>|</p>|<br\s*/?>')) {
      $m = [regex]::Match((ConvertFrom-Html $zeile), '^(\p{L}{2})\.?\s*(\d{1,2})\.(\d{1,2})\.\s*um\s*\d{1,2}[.:]\d\d\s*h\s*:\s*(.+)$')
      if (-not $m.Success) { continue }
      $datum = ConvertTo-IsoDatum ([int]$m.Groups[2].Value) ([int]$m.Groups[3].Value)
      # Tippfehler im Datum ("Sa. 2.2." direkt nach "Sa. 2.1."): Passt der Wochentag nicht, wohl aber der des vorigen Termins, gilt dessen Datum
      if ($vorigesDatum -and (Get-WochentagKurz $datum) -ne $m.Groups[1].Value -and (Get-WochentagKurz $vorigesDatum) -eq $m.Groups[1].Value) { $datum = $vorigesDatum }
      $vorigesDatum = $datum
      Add-Termin $erg $einmal (Get-WerkstattkinoTitel $m.Groups[4].Value) $datum
    }
  } catch { $erg.Fehler = $_.Exception.Message }
  Complete-KinoErgebnis $erg
}

# Forum 2 (Kulturverein Olympiadorf): Startseite mit Veranstaltungen, Filme heissen "KINO: Titel" oder "KINDERKINO: Titel",
# darunter "Fr, 8. Januar um 19.30 Uhr". Es laufen nur wenige Filme im Monat.
function Get-Forum2Programm {
  $url = 'https://www.kultur-forum2.de/'
  $erg = New-KinoErgebnis 'Forum 2 im Olympiadorf' $url
  $einmal = @{}
  $monate = @{ 'Januar' = 1; 'Februar' = 2; 'März' = 3; 'April' = 4; 'Mai' = 5; 'Juni' = 6; 'Juli' = 7; 'August' = 8; 'September' = 9; 'Oktober' = 10; 'November' = 11; 'Dezember' = 12 }
  try {
    foreach ($b in [regex]::Split((Get-Seite $url), '<h2 class="post-title entry-title">') | Select-Object -Skip 1) {
      $t = [regex]::Match($b, '^\s*<a href="([^"]+)"[^>]*>\s*(?:KINO|KINDERKINO|SENIORENKINO|Kino|Kinderkino|Seniorenkino)\s*:\s*([^<]+)</a>')
      if (-not $t.Success) { continue }
      $d = [regex]::Match((ConvertFrom-Html $b), '\b\p{L}{2},?\s+(\d{1,2})\.\s*(' + ($monate.Keys -join '|') + ')\b')
      if (-not $d.Success) { continue }
      Add-Termin $erg $einmal ([System.Net.WebUtility]::HtmlDecode($t.Groups[2].Value)) (ConvertTo-IsoDatum ([int]$d.Groups[1].Value) $monate[$d.Groups[2].Value]) @{ Link = $t.Groups[1].Value }
    }
  } catch { $erg.Fehler = $_.Exception.Message }
  Complete-KinoErgebnis $erg
}

# tu film: Semesterprogramm als Tabelle, je Zeile Ort (MUC oder GAR), Datum "12. 01. '27" und Titel.
# GAR ist Garching und gehoert nicht zur Region. Die Adresse des laufenden Semesters steht auf der Startseite.
function Get-TuFilmProgramm {
  $basis = 'https://www.tu-film.de'
  $erg = New-KinoErgebnis 'tu film' "$basis/"
  $einmal = @{}
  try {
    $semester = [regex]::Match((Get-Seite "$basis/"), 'href="(?:https://www\.tu-film\.de)?(/program/[ws]s\d{4}/)"')
    if (-not $semester.Success) { throw 'Kein Semesterprogramm gefunden' }
    foreach ($m in [regex]::Matches((Get-Seite ($basis + $semester.Groups[1].Value)), "(?s)<td class=`"?place`"?>MUC</td>.*?<td class=`"?date`"?>(\d\d)\. (\d\d)\. (?:'|&#39;|&rsquo;|’)(\d\d)</td>.*?<a href=`"?([^`" >]+)`"?>([^<]+)</a>")) {
      $link = $m.Groups[4].Value; if ($link -notmatch '^http') { $link = $basis + $link }
      Add-Termin $erg $einmal ([System.Net.WebUtility]::HtmlDecode($m.Groups[5].Value)) (ConvertTo-IsoDatum ([int]$m.Groups[1].Value) ([int]$m.Groups[2].Value) (2000 + [int]$m.Groups[3].Value)) @{ Link = $link }
    }
    # In den Semesterferien liegen alle Termine in der Vergangenheit, das ist kein Fehler der Seite
    $heute = (Get-Heute).ToString('yyyy-MM-dd')
    $kommend = @($erg.Termine | Where-Object { $_.Datum -ge $heute })
    $erg.Termine.Clear(); $kommend | ForEach-Object { $erg.Termine.Add($_) }
  } catch { $erg.Fehler = $_.Exception.Message }
  Complete-KinoErgebnis $erg
}
