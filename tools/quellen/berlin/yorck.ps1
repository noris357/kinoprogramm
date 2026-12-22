# Ausleser fuer die 14 Yorck-Kinos ueber yorck.de (robots.txt erlaubt alles).
# Jede Kinoseite https://www.yorck.de/de/kinos/<slug> ist eine Next.js-Seite. Im Block
# <script id="__NEXT_DATA__"> steht props.pageProps.filmsSpecials: je Film title, slug und sessions[].fields.startTime.
# Eintraege mit type (Film Series, Festival, Film Special) buendeln nur Vorstellungen der Filme.
# Reihen und Festivals werden als Reihe an den Film mit derselben Anfangszeit gehaengt.
# Ergaenzt indiekino.de (gleiche Kinonamen, die Ergebnisse werden in aktualisieren.ps1 zusammengefuehrt):
# yorck.de hat keine Angaben zu Jahr, Regie und Land, dafuer Sondervorstellungen Wochen im Voraus.

$script:YorckKinos = [ordered]@{
  'yorck'                         = 'Yorck Kino'
  'babylon-kreuzberg'             = 'Babylon Kreuzberg'
  'blauer-stern'                  = 'Blauer Stern Pankow'
  'capitol-dahlem'                = 'Capitol Dahlem'
  'cinema-paris'                  = 'Cinema Paris'
  'delphi-filmpalast'             = 'Delphi Filmpalast'
  'delphi-lux'                    = 'Delphi Lux'
  'filmtheater-am-friedrichshain' = 'Filmtheater am Friedrichshain'
  'kino-international'            = 'Kino International'
  'kant-kino'                     = 'Kant Kino'
  'neues-off'                     = 'Neues Off'
  'odeon'                         = 'Odeon Berlin'
  'passage'                       = 'Passage Berlin'
  'rollberg'                      = 'Rollberg Kinos'
}

function Get-YorckProgramme {
  foreach ($slug in $script:YorckKinos.Keys) { Get-YorckProgramm $script:YorckKinos[$slug] 'https://www.yorck.de' $slug }
}

# Ein Kino der Yorck-Gruppe. Die City Kinos Muenchen haben eine eigene Adresse mit gleichem Aufbau.
function Get-YorckProgramm([string]$Kino, [string]$Basis, [string]$Slug) {
  $url = "$Basis/de/kinos/$Slug"
  $erg = New-KinoErgebnis $Kino $url
  $einmal = @{}
  try {
    $html = Get-Seite $url
    $m = [regex]::Match($html, '<script id="__NEXT_DATA__" type="application/json">(.*?)</script>', 'Singleline')
    if (-not $m.Success) { throw 'Kein __NEXT_DATA__ gefunden' }
    # PowerShell 7 wandelt Datumstexte beim JSON-Einlesen in DateTime um (Format und Zeitzone gingen verloren).
    # Ein vorangestelltes "@" haelt startTime als Text, unten wird es wieder entfernt.
    $json = $m.Groups[1].Value -replace '"startTime":"', '"startTime":"@'
    $filme = @(($json | ConvertFrom-Json).props.pageProps.filmsSpecials)
    $heute = (Get-Heute).ToString('yyyy-MM-dd')

    # Anfangszeit -> Name der Reihe (nur Film Series und Festival)
    $reihen = @{}
    foreach ($f in $filme | Where-Object { $_.fields.type -in 'Film Series', 'Festival' }) {
      foreach ($s in @($f.fields.sessions)) { if ($s.fields.startTime) { $reihen[[string]$s.fields.startTime] = [string]$f.fields.title } }
    }

    foreach ($f in $filme | Where-Object { -not $_.fields.type }) {
      $titel = [string]$f.fields.title
      $link = if ($f.fields.slug) { "$Basis/de/filme/$($f.fields.slug)" } else { $url }
      foreach ($s in @($f.fields.sessions)) {
        $zeit = [string]$s.fields.startTime
        $iso = $zeit.TrimStart('@')
        if ($iso -notmatch '^\d{4}-\d\d-\d\d') { continue }
        $tag = $iso.Substring(0, 10)
        if ($tag -lt $heute) { continue }
        Add-Termin $erg $einmal $titel $tag @{ Link = $link; Reihe = $reihen[$zeit] }
      }
    }
  } catch { $erg.Fehler = $_.Exception.Message }
  Complete-KinoErgebnis $erg
  Start-Sleep -Milliseconds 500
}
