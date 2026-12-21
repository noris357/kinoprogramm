# Ausleser fuer CineStar-Kinos (Erlangen und Berlin).
# Die Website laedt das Programm aus /api/cinema/<id>/show/: je Film "title" und "showtimes" mit "datetime"
# in Ortszeit, z. B. "2026-11-05 17:00 CET". Die Kino-IDs stehen in /api/cinema/.

function Get-CineStarProgramm {
  Get-CineStarKino 19 'CineStar Erlangen'
}

# Berlin: Cubix am Alexanderplatz (3), Tegel (5), Hellersdorf (6), Kino in der KulturBrauerei (9)
function Get-CineStarBerlinProgramme {
  Get-CineStarKino 3 'CineStar Cubix am Alexanderplatz'
  Get-CineStarKino 5 'CineStar Tegel'
  Get-CineStarKino 6 'CineStar Hellersdorf'
  Get-CineStarKino 9 'Kino in der KulturBrauerei'
}

function Get-CineStarKino([int]$Id, [string]$Kino) {
  $erg = New-KinoErgebnis $Kino "https://www.cinestar.de/api/cinema/$Id/show/"
  try {
    # Windows PowerShell 5.1 gibt ein JSON-Array als ein einzelnes Objekt zurueck, daher ausrollen
    $filme = @(Invoke-RestMethod -Uri $erg.Url -UserAgent $script:UserAgent -TimeoutSec 40 | ForEach-Object { $_ })
    Start-Sleep -Milliseconds 800
    foreach ($f in $filme) {
      if (-not $f.title) { continue }
      foreach ($s in @($f.showtimes)) {
        $d = [regex]::Match([string]$s.datetime, '^\d{4}-\d\d-\d\d')
        # detailLink: Filmseite, z. B. /kino-erlangen/film/<name>
        $link = if ($f.detailLink) { 'https://www.cinestar.de' + [string]$f.detailLink } else { $null }
        if ($d.Success) { $erg.Termine.Add([pscustomobject]@{ Titel = [string]$f.title; Datum = $d.Value; Link = $link }) }
      }
    }
    if (-not $erg.Termine.Count) { throw 'Keine Vorstellungen gefunden. Hat sich die Schnittstelle geaendert?' }
    $eindeutig = @($erg.Termine | Sort-Object Titel, Datum -Unique)
    $erg.Termine.Clear(); $eindeutig | ForEach-Object { $erg.Termine.Add($_) }
    $daten = $eindeutig | ForEach-Object Datum | Sort-Object
    $erg.Von = (Get-Heute).ToString('yyyy-MM-dd'); $erg.Bis = $daten[-1]; $erg.Ok = $true
  } catch { $erg.Fehler = $_.Exception.Message }
  $erg
}
