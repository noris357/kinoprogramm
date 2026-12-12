# Ergaenzt Filme mit Angaben von TMDB (The Movie Database): Plakat, Bewertung, IMDb-Nummer,
# und fuer Filme ohne eigene Angaben auch Land, Regie und Produktionsjahr.
# Aufruf aus dem Ordner website:  powershell -ExecutionPolicy Bypass -File tools\tmdb.ps1
#
# Schluessel: Umgebungsvariable TMDB_API_KEY (GitHub Actions) oder Datei tools/tmdb.key (lokal, nie hochladen).
# Ergebnisse: daten/filminfos.json (Zwischenspeicher je "Titel|Produktionsjahr") und Plakate in plakate/.
# Plakate werden heruntergeladen statt direkt von TMDB eingebunden, damit beim Seitenaufruf
# keine Besucherdaten an TMDB gehen.
# Bereits gepruefte Filme werden nicht erneut abgefragt. Nicht gefundene Filme erst nach 30 Tagen wieder.
# Ausnahme: laufende Filme mit noch unvollstaendigen Angaben (Kinostart, Laufzeit, Genres, Plakat) hoechstens alle 7 Tage (Test-Nachpruefen).
# Manuelle Zuordnung: daten/tmdb-zuordnung.json, z. B. { "Titel|2024": 12345 } oder { "Titel|": null } zum Unterdruecken.

# -Alle prueft alle Filme erneut, auch bereits gefundene (z. B. nach Verbesserungen an der Suche).
# -NurAnzeigen listet nur, welche Filme ein Lauf pruefen wuerde, ohne TMDB abzufragen.
param([int]$Hoechstens = 0, [switch]$Alle, [switch]$NurAnzeigen)

$tools = $PSScriptRoot
. (Join-Path $tools 'gemeinsam.ps1')
# PowerShell 7 wandelt Datumstexte beim Einlesen teils in DateTime um. Hier immer JJJJ-MM-TT als Text.
function ConvertTo-IsoText($Wert) { if ($Wert -is [datetime]) { $Wert.ToString('yyyy-MM-dd') } else { [string]$Wert } }
$daten = (Resolve-Path "$tools/../daten").Path
$plakatOrdner = Join-Path (Resolve-Path "$tools/..").Path 'plakate'
$infoDatei = Join-Path $daten 'filminfos.json'
$zuordnungDatei = Join-Path $daten 'tmdb-zuordnung.json'
$utf8 = New-Object System.Text.UTF8Encoding $false

$schluessel = $env:TMDB_API_KEY
$keyDatei = Join-Path $tools 'tmdb.key'
if (-not $schluessel -and (Test-Path $keyDatei)) { $schluessel = (Get-Content $keyDatei -Raw).Trim() }
if (-not $schluessel -and -not $NurAnzeigen) { 'Kein TMDB-Schluessel gefunden (TMDB_API_KEY oder tools/tmdb.key). TMDB wird uebersprungen.'; return }

# v3-Schluessel (32 Zeichen) als Parameter, v4-Lesezugriffstoken (lang) als Bearer-Kopfzeile
$istToken = $schluessel.Length -gt 40
function Invoke-Tmdb([string]$Pfad, [hashtable]$Parameter = @{}) {
  $p = @{ language = 'de-DE' }
  foreach ($k in $Parameter.Keys) { $p[$k] = $Parameter[$k] }
  if (-not $istToken) { $p.api_key = $schluessel }
  $abfrage = ($p.Keys | ForEach-Object { "$_=" + [uri]::EscapeDataString([string]$p[$_]) }) -join '&'
  $kopf = @{ Accept = 'application/json' }
  if ($istToken) { $kopf.Authorization = "Bearer $schluessel" }
  for ($versuch = 1; $versuch -le 3; $versuch++) {
    try {
      $antwort = Invoke-WebRequest -Uri "https://api.themoviedb.org/3/$Pfad`?$abfrage" -Headers $kopf -UseBasicParsing -TimeoutSec 30
      Start-Sleep -Milliseconds 120
      return ([Text.Encoding]::UTF8.GetString($antwort.RawContentStream.ToArray()) | ConvertFrom-Json)
    } catch {
      $status = 0; if ($_.Exception.Response) { $status = [int]$_.Exception.Response.StatusCode }
      if ($status -eq 401) { throw 'TMDB lehnt den Schluessel ab (401). Ist er richtig eingetragen?' }
      if ($status -eq 404) { return $null }
      if ($versuch -eq 3) { throw }
      Start-Sleep -Seconds (2 * $versuch)
    }
  }
}

# ---------- Vorhandenes laden ----------
$infos = [ordered]@{}
if (Test-Path $infoDatei) { (Get-Content $infoDatei -Raw -Encoding UTF8 | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $infos[$_.Name] = $_.Value } }
$zuordnung = @{}
if (Test-Path $zuordnungDatei) { (Get-Content $zuordnungDatei -Raw -Encoding UTF8 | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $zuordnung[$_.Name] = $_.Value } }
if (-not (Test-Path $plakatOrdner)) { New-Item -ItemType Directory $plakatOrdner | Out-Null }

$heuteTag = Get-Heute
$filme = [ordered]@{}
$kommend = @{}   # Filme mit Terminen ab heute
foreach ($z in @(Get-AlleProgrammZeilen)) {
  $k = "$($z.Titel)|$($z.Produktionsjahr)"
  if (-not $filme.Contains($k)) { $filme[$k] = $z }
  if ($z.Datum -and (ConvertTo-IsoTag $z.Datum) -ge $heuteTag.ToString('yyyy-MM-dd')) { $kommend[$k] = $true }
}

# Nachpruefung: Gefundene Filme mit Terminen ab heute, deren Angaben sich bei TMDB noch aendern koennen,
# hoechstens einmal je 7 Tage neu abfragen. Das betrifft vor allem Filme, die vor dem Start gefunden wurden (Vorpremiere, Vorverkauf).
# - Kinostart in der Zukunft oder in den letzten 14 Tagen (Termine werden verschoben oder nachgetragen)
# - bei neueren Filmen (Jahr ab Vorjahr): Kinostart, Laufzeit, Genres oder Plakat fehlen
# Aeltere Filme ohne deutschen Kinostart (Wiederaufführungen) bleiben aussen vor, sonst wuerden sie jede Woche abgefragt.
function Test-Nachpruefen([string]$Schluessel, $Info) {
  if (-not $kommend[$Schluessel]) { return $false }
  $geprueft = ConvertTo-IsoText $Info.geprueft
  if ($geprueft -match '^\d{4}-\d{2}-\d{2}$' -and $geprueft -gt $heuteTag.AddDays(-7).ToString('yyyy-MM-dd')) { return $false }
  $start = ConvertTo-IsoText $Info.kinostart
  if ($start -and $start -ge $heuteTag.AddDays(-14).ToString('yyyy-MM-dd')) { return $true }
  $neuerFilm = ("$($Info.jahr)" -match '^\d{4}$') -and ([int]$Info.jahr -ge $heuteTag.Year - 1)
  if (-not $neuerFilm) { return $false }
  return (-not $start) -or (-not $Info.laufzeit) -or (-not $Info.poster) -or (@($Info.genres).Count -eq 0)
}

$heute = (Get-Heute).ToString('yyyy-MM-dd')
$offen = @($filme.Keys | Where-Object {
  $i = $infos[$_]
  if ($Alle) { return $true }
  if ($zuordnung.ContainsKey($_)) { return -not $i -or $i.tmdb -ne $zuordnung[$_] }
  if (-not $i) { return $true }
  if ($i.nichtGefunden) { return ((Get-Date) - [datetime]::ParseExact((ConvertTo-IsoText $i.geprueft), 'yyyy-MM-dd', $null)).TotalDays -gt 30 }
  # Gefundene Filme ohne Feld kinostart (aus aelteren Laeufen): einmal neu abfragen. Ohne deutschen Eintrag steht kinostart auf leer, nicht fehlend.
  if ($i.tmdb -and -not $i.PSObject.Properties['kinostart']) { return $true }
  # Ebenso fuer das spaeter ergaenzte Feld laufzeit (Filmlaenge)
  if ($i.tmdb -and -not $i.PSObject.Properties['laufzeit']) { return $true }
  # und fuer die Genres
  if ($i.tmdb -and -not $i.PSObject.Properties['genres']) { return $true }
  # Regie oder Titel in fremder Schrift: neu pruefen, nach erfolglosem Versuch aber erst nach 30 Tagen wieder
  if ((Test-FremdeSchrift $i.regie) -or (Test-FremdeSchrift $i.titel)) {
    if (-not $i.schriftGeprueft) { return $true }
    if (((Get-Date) - [datetime]::ParseExact((ConvertTo-IsoText $i.schriftGeprueft), 'yyyy-MM-dd', $null)).TotalDays -gt 30) { return $true }
  }
  if ($i.tmdb -and (Test-Nachpruefen $_ $i)) { return $true }
  return $false
})
if ($Hoechstens -gt 0) { $offen = @($offen | Select-Object -First $Hoechstens) }
$nachpruefung = @($offen | Where-Object { $infos[$_] -and $infos[$_].tmdb -and -not $Alle -and (Test-Nachpruefen $_ $infos[$_]) }).Count
"TMDB: $($filme.Count) Filme, davon $($offen.Count) zu pruefen (darin $nachpruefung Nachpruefungen unvollstaendiger Angaben)"
if ($NurAnzeigen) { $offen | ForEach-Object { "  $_" }; return }

$laender = @{}
foreach ($l in @(Invoke-Tmdb 'configuration/countries' | ForEach-Object { $_ })) { $laender[$l.iso_3166_1] = $l.native_name }

# Lockerer Vergleichsschluessel: "&", "and" und "und" zaehlen nicht ("Mandalorian & Grogu" = "Mandalorian and Grogu")
function Get-LockererSchluessel([string]$Text) { Get-TitelSchluessel ([regex]::Replace($Text, '(?i)\s*&\s*|\b(and|und)\b', ' ')) }

# Passt ein Suchtreffer zum Titel? Vergleich der Titelschluessel, bei bekanntem Jahr +-1 Jahr Toleranz.
function Test-Treffer($Treffer, [string]$Titel, [int]$Jahr) {
  $soll = Get-LockererSchluessel $Titel
  $namen = @($Treffer.title, $Treffer.original_title) | Where-Object { $_ } | ForEach-Object { Get-LockererSchluessel $_ }
  $haupt = Get-LockererSchluessel (($Titel -split '\s+[-–]\s+|:\s+')[0])
  # In PowerShell haben -and und -or den gleichen Rang, daher ausdruecklich geklammert
  $titelPasst = $namen -contains $soll
  if (-not $titelPasst) {
    foreach ($n in $namen) {
      if ($n.Length -ge 6 -and (($n -eq $haupt) -or $n.StartsWith($soll) -or $soll.StartsWith($n))) { $titelPasst = $true }
    }
  }
  if (-not $titelPasst) { return $false }
  $start = ConvertTo-IsoText $Treffer.release_date
  if ($Jahr -and $start -match '^\d{4}') { return [math]::Abs([int]$start.Substring(0, 4) - $Jahr) -le 1 }
  return $true
}

# Zwischendurch speichern, damit ein Abbruch (z. B. Ruhezustand) nicht alles verwirft.
# Eintraege fuer Filme, die nicht mehr im Bestand sind, bleiben erhalten: sie sparen spaetere Abfragen.
function Save-Infos {
  $sortiert = [ordered]@{}
  foreach ($k in ($infos.Keys | Sort-Object)) { $sortiert[$k] = $infos[$k] }
  [IO.File]::WriteAllText($infoDatei, ($sortiert | ConvertTo-Json -Depth 4), $utf8)
}

$neu = 0; $gefunden = 0
foreach ($k in $offen) {
  $z = $filme[$k]
  $titel = Get-BereinigterTitel $z.Titel
  $jahr = 0; if ("$($z.Produktionsjahr)" -match '^(\d{4})') { $jahr = [int]$Matches[1] }
  $id = $null
  if ($zuordnung.ContainsKey($k)) { $id = $zuordnung[$k] }
  # Bereits gefundener Film, nur ein neues Feld fehlt (z. B. laufzeit): bekannte TMDB-ID behalten, nicht neu suchen
  elseif (-not $Alle -and $infos[$k] -and $infos[$k].tmdb) { $id = $infos[$k].tmdb }
  else {
    # Suchvarianten: mit Jahr, ohne Jahr, ohne Doppelpunkt ("Der Herr der Ringe: ..." heisst bei TMDB "... - ..."),
    # nur Haupttitel, und auf Englisch (manche Filme kennt TMDB auf Deutsch nur unter dem Originaltitel)
    $versuche = @()
    if ($jahr) { $versuche += , @{ query = $titel; year = $jahr } }
    $versuche += , @{ query = $titel }
    $ohneDoppelpunkt = ($titel -replace ':\s+', ' ')
    if ($ohneDoppelpunkt -ne $titel) { $versuche += , @{ query = $ohneDoppelpunkt } }
    $kurz = ($titel -split '\s+[-–]\s+')[0]
    if ($kurz -ne $titel) { $versuche += , @{ query = $kurz } }
    $versuche += , @{ query = $titel; language = 'en-US' }
    $alleTreffer = New-Object System.Collections.Generic.List[object]
    foreach ($v in $versuche) {
      $suche = Invoke-Tmdb 'search/movie' $v
      @($suche.results) | Where-Object { $_ } | ForEach-Object { $alleTreffer.Add($_) }
      $treffer = @($suche.results) | Where-Object { Test-Treffer $_ $titel $jahr } | Select-Object -First 1
      if ($treffer) { $id = $treffer.id; break }
    }
    # "Originaltitel | deutscher Titel" (Filmhaus): zusaetzlich mit dem Originaltitel suchen und pruefen
    $original = if ("$($z.Titel)" -match '^(.+?)\s+\|\s+.+$') { $Matches[1].Trim() } else { $null }
    if (-not $id -and $original) {
      foreach ($v in @(@{ query = $original; year = $jahr }, @{ query = $original })) {
        if (-not $v.year) { $v.Remove('year') }
        $suche = Invoke-Tmdb 'search/movie' $v
        $treffer = @($suche.results) | Where-Object { Test-Treffer $_ $original $jahr } | Select-Object -First 1
        if ($treffer) { $id = $treffer.id; break }
      }
    }
    # Gleicher Titel, aber anderes Jahr (z. B. falsches Jahr im Bestand): nur wenn genau ein solcher Film existiert
    if (-not $id) {
      $exakt = @($alleTreffer | Where-Object { Test-Treffer $_ $titel 0 } | Where-Object { (Get-LockererSchluessel $_.title) -eq (Get-LockererSchluessel $titel) -or (Get-LockererSchluessel $_.original_title) -eq (Get-LockererSchluessel $titel) } | ForEach-Object id | Select-Object -Unique)
      if ($exakt.Count -eq 1) { $id = $exakt[0] }
    }
  }

  if (-not $id) {
    $infos[$k] = [ordered]@{ nichtGefunden = $true; geprueft = $heute }
    $neu++; continue
  }

  $f = Invoke-Tmdb "movie/$id" @{ append_to_response = 'credits,external_ids,release_dates' }
  if (-not $f) { $infos[$k] = [ordered]@{ nichtGefunden = $true; geprueft = $heute }; $neu++; continue }

  # Titel in fremder Schrift: englischen Titel nehmen, sofern er lateinisch ist (keine Umschrift von Hand)
  $filmTitel = $f.title
  if (Test-FremdeSchrift $filmTitel) {
    $en = Invoke-Tmdb "movie/$id" @{ language = 'en-US' }
    if ($en -and $en.title -and -not (Test-FremdeSchrift $en.title)) { $filmTitel = $en.title }
  }
  $eintrag = [ordered]@{ tmdb = $f.id; titel = $filmTitel; geprueft = $heute; stimmen = [int]$f.vote_count }
  if ($f.poster_path) {
    $datei = "$($f.id).jpg"
    $ziel = Join-Path $plakatOrdner $datei
    # Neu laden, wenn die Datei fehlt oder TMDB inzwischen ein anderes Plakat fuehrt (z. B. das deutsche statt des englischen)
    $altePlakatQuelle = if ($infos[$k]) { $infos[$k].plakatQuelle } else { $null }
    if (-not (Test-Path $ziel) -or ($altePlakatQuelle -and $altePlakatQuelle -ne $f.poster_path)) {
      Invoke-WebRequest "https://image.tmdb.org/t/p/w185$($f.poster_path)" -OutFile $ziel -UseBasicParsing -TimeoutSec 30
    }
    $eintrag.poster = "plakate/$datei"
    $eintrag.plakatQuelle = $f.poster_path
  }
  # Ab 5 Stimmen anzeigen. Bei sehr wenigen Stimmen ist der Wert zu zufaellig.
  if ($f.vote_count -ge 5) { $eintrag.bewertung = ([math]::Round([double]$f.vote_average, 1)).ToString('0.0', [Globalization.CultureInfo]::GetCultureInfo('de-DE')) }
  if ($f.external_ids.imdb_id) { $eintrag.imdb = $f.external_ids.imdb_id }
  # Angaben von TMDB als Ersatz, falls im Bestand nichts steht
  $l = @($f.production_countries | ForEach-Object { if ($laender[$_.iso_3166_1]) { $laender[$_.iso_3166_1] } else { $_.name } })
  if ($l.Count) { $eintrag.land = $l -join ', ' }
  # Regienamen in fremder Schrift: lateinischen Namen von TMDB nachschlagen (person/{id} auf Englisch),
  # sonst ersten lateinischen Eintrag aus also_known_as, sonst bleibt der Originalname
  $r = @()
  foreach ($p in @($f.credits.crew | Where-Object { $_.job -eq 'Director' })) {
    $name = $p.name
    if (Test-FremdeSchrift $name) {
      $person = Invoke-Tmdb "person/$($p.id)" @{ language = 'en-US' }
      if ($person) {
        if ($person.name -and -not (Test-FremdeSchrift $person.name)) { $name = $person.name }
        else {
          $latein = @($person.also_known_as | Where-Object { $_ -and -not (Test-FremdeSchrift $_) }) | Select-Object -First 1
          if ($latein) { $name = $latein }
        }
      }
    }
    if ($r -notcontains $name) { $r += $name }
  }
  if ($r.Count) { $eintrag.regie = $r -join ', ' }
  # Bleibt fremde Schrift uebrig, den Versuch vermerken (sonst wuerde jeder Lauf erneut abfragen)
  if ((Test-FremdeSchrift $eintrag.regie) -or (Test-FremdeSchrift $eintrag.titel)) { $eintrag.schriftGeprueft = $heute }
  # Deutscher Kinostart: fruehestes Datum vom Typ 3 (Kinostart), ersatzweise Typ 2 (begrenzter Kinostart). Ohne deutschen Eintrag leer.
  $kinostart = ''
  $de = @($f.release_dates.results | Where-Object { $_.iso_3166_1 -eq 'DE' }) | Select-Object -First 1
  if ($de) {
    foreach ($typ in 3, 2) {
      $termine = @($de.release_dates | Where-Object { $_.type -eq $typ -and $_.release_date } | ForEach-Object { (ConvertTo-IsoText $_.release_date).Substring(0, 10) } | Sort-Object)
      if ($termine.Count) { $kinostart = $termine[0]; break }
    }
  }
  $eintrag.kinostart = $kinostart
  # Filmlaenge in Minuten laut TMDB. 0 heisst unbekannt.
  $eintrag.laufzeit = if ($f.runtime) { [int]$f.runtime } else { 0 }
  # Genres auf Deutsch laut TMDB, z. B. Horror, Dokumentarfilm, Komödie. Leere Liste heisst unbekannt.
  $eintrag.genres = @($f.genres | ForEach-Object { $_.name } | Where-Object { $_ })
  $start = ConvertTo-IsoText $f.release_date
  if ($start -match '^\d{4}') { $eintrag.jahr = $start.Substring(0, 4) }
  $infos[$k] = $eintrag
  $neu++; $gefunden++
  if ($neu % 25 -eq 0) { "  $neu von $($offen.Count) geprueft"; Save-Infos }
}
Save-Infos

# Nicht $alle nennen: PowerShell unterscheidet nicht nach Gross- und Kleinschreibung, das waere der Schalter -Alle
$mitAngaben = @($filme.Keys | Where-Object { $infos[$_] -and -not $infos[$_].nichtGefunden }).Count
"TMDB: $gefunden von $neu neu gepruefte Filme gefunden. Insgesamt $mitAngaben von $($filme.Count) Filmen mit TMDB-Angaben."
$fehlend = @($filme.Keys | Where-Object { $infos[$_].nichtGefunden })
if ($fehlend.Count) { "Ohne TMDB-Treffer ($($fehlend.Count)): " + (($fehlend | ForEach-Object { $_.TrimEnd('|') }) -join ' | ') }
