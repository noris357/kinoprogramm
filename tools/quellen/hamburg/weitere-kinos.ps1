# Ausleser fuer Passage Kino, Magazin Filmkunsttheater, Hansa Filmstudio Bergedorf sowie nestkino und Holi (critic.de).
# Nutzt Add-Termin und Complete-KinoErgebnis aus programmkinos.ps1.

# Passage: Die Seite /spielplan/ ist laut robots.txt gesperrt. Wir lesen deshalb nur die Startseite (Filmliste)
# und die erlaubten Filmseiten /<name>--film-<id> bzw. /index.php/FN/<id>/PID/2616.html.
# Je Vorstellung ein Link mit <time datetime="JJJJ-MM-TTTHH:MM:SS">, dazu Regie und Produktionsjahr.
function Get-PassageProgramm {
  $basis = 'https://www.das-passage.de'
  $erg = New-KinoErgebnis 'Passage Kino Hamburg' "$basis/"
  $einmal = @{}
  try {
    $start = Get-Seite "$basis/"
    $filme = [ordered]@{}
    foreach ($m in [regex]::Matches($start, 'href="(/[a-z0-9-]+--film-(\d+))"')) { $filme[$m.Groups[2].Value] = $basis + $m.Groups[1].Value }
    foreach ($m in [regex]::Matches($start, 'href="/index\.php/FN/(\d+)/PID/2616\.html"')) {
      if (-not $filme.Contains($m.Groups[1].Value)) { $filme[$m.Groups[1].Value] = "$basis/index.php/FN/$($m.Groups[1].Value)/PID/2616.html" }
    }
    foreach ($id in $filme.Keys) {
      $link = $filme[$id]
      try { $html = Get-Seite $link } catch { continue }
      $titel = [System.Net.WebUtility]::HtmlDecode([regex]::Match($html, '<h1>([^<]+)</h1>').Groups[1].Value)
      if (-not $titel) { continue }
      # Opern-, Ballett- und Konzertuebertragungen sind keine Filme
      if ([regex]::Match($html, 'itemprop="genre">([^<]*)<').Groups[1].Value -match '(?i)oper|ballett|konzert') { continue }
      $regie = [regex]::Match($html, 'itemprop="director"[^>]*><span itemprop="name">([^<]+)<').Groups[1].Value.Trim()
      $jahr = [regex]::Match($html, 'itemprop="dateCreated">(\d{4})<').Groups[1].Value
      foreach ($d in [regex]::Matches($html, 'class="day-time[^"]*"[^>]*>\s*<time datetime="(\d{4}-\d\d-\d\d)T')) {
        Add-Termin $erg $einmal $titel $d.Groups[1].Value @{ Regie = [System.Net.WebUtility]::HtmlDecode($regie); Jahr = $jahr; Link = $link }
      }
    }
  } catch { $erg.Fehler = $_.Exception.Message }
  Complete-KinoErgebnis $erg
}

# Magazin: Kalender auf der Startseite, <li data-date="JJJJMMTT"> mit Eintraegen
# <span class="calendar-day-time">16:00</span> Titel <span> &ndash; Zusatz</span>.
# Die auskommentierten Filmlinks davor sind teils veraltet. Wir verlinken deshalb den Tag in der Programmvorschau.
# Zusatz mit Personennamen (z. B. "Michael Martin") sind Reisevortraege, keine Filme.
function Get-MagazinProgramm {
  $basis = 'https://www.magazinfilmkunst.de'
  $erg = New-KinoErgebnis 'Magazin Filmkunsttheater' "$basis/"
  $einmal = @{}
  try {
    $html = Get-Seite "$basis/"
    foreach ($tag in [regex]::Split($html, '<li data-date="') | Select-Object -Skip 1) {
      $k = [regex]::Match($tag, '^(\d{4})(\d\d)(\d\d)"')
      if (-not $k.Success) { continue }
      $datum = '{0}-{1}-{2}' -f $k.Groups[1].Value, $k.Groups[2].Value, $k.Groups[3].Value
      $muster = '(?s)<a>\s*<span class="calendar-day-time">[^<]*</span>([^<]*)(?:<span>([^<]*)</span>)?'
      foreach ($m in [regex]::Matches($tag, $muster)) {
        $titel = [System.Net.WebUtility]::HtmlDecode($m.Groups[1].Value).Trim() -replace '\s+', ' ' -replace '\s+([?!])', '$1'
        $zusatz = ([System.Net.WebUtility]::HtmlDecode($m.Groups[2].Value) -replace '^[\s–-]+', '').Trim()
        if ($zusatz -cmatch '^\p{Lu}\p{Ll}+ \p{Lu}\p{Ll}+$') { continue }
        if ($titel -match '(?i)\bfilm ?festival\b') { continue }   # Sammeltermin aus mehreren Kurzfilmen
        $reihe = $null
        $p = [regex]::Match($titel, '(?i)^((?:MAGAZIN )?Kultfilmnacht|Sing Along(?: Night| for Kids)?|Filmfrühstück im MAGAZIN)\s*:\s*(.+)$')
        if ($p.Success) { $reihe = $p.Groups[1].Value; $titel = $p.Groups[2].Value.Trim() }
        if (-not $reihe -and $zusatz -and $zusatz -notmatch '(?i)^(Matin[ée]e|Kaffeeklatsch)$') { $reihe = $zusatz }
        $jahr = $null
        $j = [regex]::Match($titel, '\s*\((?:[A-Z]{2,3}\s+)?(\d{4})\)$')
        if ($j.Success) { $jahr = $j.Groups[1].Value; $titel = $titel.Substring(0, $j.Index).Trim() }
        $link = "$basis/programmvorschau/#tag-$datum"
        Add-Termin $erg $einmal $titel $datum @{ Jahr = $jahr; Reihe = $reihe; Link = $link }
      }
    }
  } catch { $erg.Fehler = $_.Exception.Message }
  Complete-KinoErgebnis $erg
}

# Kinos ueber critic.de (robots.txt erlaubt es), fuer Kinos ohne lesbare eigene Seite:
# nestkino (bettet nur kinoheld ein).
# Je Film <article class="highlight_movie_..."> mit <h3>Titel</h3>, Produktion ("USA 2026"), Regie und einer
# Tabelle: Kopfzeile "Heute", "So, 20.12.", ..., darunter je Tag eine Zelle, gespielte Tage mit class='wird_gezeigt'.
# Die Seite zeigt etwa eine Woche. Link je Termin: die Programmseite des Kinos selbst.
$script:CriticKinos = @(
  @{ Kino = 'nestkino Hamburg'; Seite = 'https://schanzenkino-73-hamburg.critic.de/kinoprogramm/'; Link = 'https://nestkino.de/programm/'; Region = 'hamburg' }
  # Holi: Bei critic.de fehlten am 19.12.2026 8 von 23 Terminen der CinemaxX-Seite. critic.de ergaenzt deshalb nur
  # und entfernt nichts. Vollstaendig liest das Holi weiter der lokale Lauf (cinemaxx.ps1), der auch Ausfaelle entfernt.
  @{ Kino = 'Holi Hamburg'; Seite = 'https://holi-hamburg.critic.de/kinoprogramm/'; Link = 'https://www.cinemaxx.de/kinoprogramm/holi-hamburg/jetzt-im-kino'; NurErgaenzen = $true; Region = 'hamburg' }
  # Muenchen: bei Cineamo ohne Programm, Rio und ABC laden es auf der eigenen Seite erst ueber kinoheld nach
  @{ Kino = 'Royal Filmpalast'; Seite = 'https://royal-filmpalast-muenchen.critic.de/kinoprogramm/'; Link = 'https://royal-muenchen.de/'; Region = 'muenchen' }
  @{ Kino = 'Rio Filmpalast'; Seite = 'https://rio-filmpalast-muenchen.critic.de/kinoprogramm/'; Link = 'https://neokinos.de/rio'; Region = 'muenchen' }
  @{ Kino = 'ABC Kino München'; Seite = 'https://abc-kino-muenchen.critic.de/kinoprogramm/'; Link = 'https://leopold-abckinos.de/programm/programm'; Region = 'muenchen' }
)
function Get-CriticProgramme([string]$Region) {
  foreach ($k in $script:CriticKinos | Where-Object { $_.Region -eq $Region }) { Get-CriticProgramm $k.Kino $k.Seite $k.Link ([bool]$k.NurErgaenzen) }
}
function Get-CriticProgramm([string]$Kino, [string]$Url, [string]$Link, [bool]$NurErgaenzen = $false) {
  $erg = New-KinoErgebnis $Kino $Link
  $einmal = @{}
  try {
    $html = Get-Seite $url
    $heute = (Get-Heute).ToString('yyyy-MM-dd')
    foreach ($a in [regex]::Split($html, '<article class="highlight_movie_') | Select-Object -Skip 1) {
      $a = ($a -split '</article>')[0]
      $t = [regex]::Match($a, '<h3><a href="([^"]+)"[^>]*>([^<]+)</a></h3>')
      if (-not $t.Success) { continue }
      $titel = [System.Net.WebUtility]::HtmlDecode($t.Groups[2].Value)
      $jahr = [regex]::Match($a, '<dt class="hidden">Produktion</dt><dd[^>]*>[^<]*?(\d{4})</dd>').Groups[1].Value
      $regie = [System.Net.WebUtility]::HtmlDecode([regex]::Match($a, '<dt>Regie</dt><dd>([^<]+)</dd>').Groups[1].Value).Trim()
      $tage = @([regex]::Matches($a, '<th>([^<]+)</th>') | ForEach-Object {
        $k = [regex]::Match($_.Groups[1].Value, '(\d{1,2})\.(\d{1,2})\.')
        if ($_.Groups[1].Value -match '^\s*Heute') { $heute }
        elseif ($k.Success) { ConvertTo-IsoDatum ([int]$k.Groups[1].Value) ([int]$k.Groups[2].Value) }
        else { $null }
      })
      $zellen = @([regex]::Matches(([regex]::Match($a, '(?s)<tbody>(.*?)</tbody>').Groups[1].Value), '<td([^>]*)>'))
      for ($i = 0; $i -lt [Math]::Min($tage.Count, $zellen.Count); $i++) {
        if ($tage[$i] -and $zellen[$i].Groups[1].Value -match 'wird_gezeigt') {
          Add-Termin $erg $einmal $titel $tage[$i] @{ Jahr = $jahr; Regie = $regie; Link = $Link }
        }
      }
    }
  } catch { $erg.Fehler = $_.Exception.Message }
  $erg = Complete-KinoErgebnis $erg
  # Nur ergaenzen: Zeitraum auf heute setzen, dann ersetzt aktualisieren.ps1 keine spaeteren Termine
  if ($NurErgaenzen) { $erg.Bis = $erg.Von }
  $erg
}

# Hansa Filmstudio Bergedorf: Seite /programm mit JSON-LD (ScreeningEvent mit name, startDate, offers.url).
function Get-HansaBergedorfProgramm {
  $url = 'https://bergedorf-kino.de/programm'
  $erg = New-KinoErgebnis 'Hansa Filmstudio Bergedorf' $url
  $einmal = @{}
  try {
    $html = Get-Seite $url
    foreach ($s in [regex]::Matches($html, '(?s)<script type="application/ld\+json">(.*?)</script>')) {
      $daten = try { $s.Groups[1].Value | ConvertFrom-Json } catch { $null }
      foreach ($e in @($daten)) {
        if ($e.'@type' -ne 'ScreeningEvent') { continue }
        $titel = if ($e.workPresented.name) { [string]$e.workPresented.name } else { [string]$e.name }
        $link = if ($e.offers.url) { [string]$e.offers.url } else { $url }
        Add-Termin $erg $einmal $titel (ConvertTo-IsoTag $e.startDate) @{ Link = $link }
      }
    }
  } catch { $erg.Fehler = $_.Exception.Message }
  Complete-KinoErgebnis $erg
}
