# Gemeinsame Hilfsfunktionen fuer die Ausleser der Kinoseiten.
# Laeuft mit Windows PowerShell 5.1 und mit PowerShell 7 (z. B. in GitHub Actions).

$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$script:UserAgent = 'Mozilla/5.0 (compatible; KinoprogrammNuernberg/1.0; privates Hobbyprojekt, woechentlicher Abruf)'

function Get-Seite([string]$Url) {
  # Hoeflich abrufen: ein Abruf pro Seite, kurze Pause danach
  $antwort = Invoke-WebRequest -Uri $Url -UseBasicParsing -TimeoutSec 40 -UserAgent $script:UserAgent
  Start-Sleep -Milliseconds 800
  # Inhalt als UTF-8 lesen, unabhaengig davon, was der Server angibt
  $bytes = $antwort.RawContentStream.ToArray()
  return [Text.Encoding]::UTF8.GetString($bytes)
}

function ConvertFrom-Html([string]$Text) {
  $t = [regex]::Replace($Text, '<[^>]+>', ' ')
  $t = [System.Net.WebUtility]::HtmlDecode($t)
  return ([regex]::Replace($t, '\s+', ' ')).Trim()
}

function Get-Heute {
  # Abfragetag in deutscher Zeit, auch wenn das Skript in UTC laeuft
  $tz = [TimeZoneInfo]::FindSystemTimeZoneById($(if ($IsLinux -or $IsMacOS) { 'Europe/Berlin' } else { 'W. Europe Standard Time' }))
  return [TimeZoneInfo]::ConvertTimeFromUtc([DateTime]::UtcNow, $tz).Date
}

# "05.11" ohne Jahr: liegt das Datum mehr als 60 Tage zurueck, gehoert es ins naechste Jahr
function ConvertTo-IsoDatum([int]$Tag, [int]$Monat, [Nullable[int]]$Jahr = $null) {
  $heute = Get-Heute
  if (-not $Jahr) {
    $Jahr = $heute.Year
    $d = New-Object DateTime $Jahr, $Monat, $Tag
    if ($d -lt $heute.AddDays(-60)) { $Jahr++ }
  }
  return (New-Object DateTime $Jahr, $Monat, $Tag).ToString('yyyy-MM-dd')
}

# Fassungen und Formate gehoeren nicht zum Filmtitel (Vorgabe: keine eigenen Termine je Fassung)
# Feste Titelkorrekturen aus daten/titel-korrekturen.json, z. B. "Persepolis von Marjane Satrapi" -> "Persepolis".
# Gilt nach der allgemeinen Bereinigung, Gross- und Kleinschreibung egal.
$script:Titelkorrekturen = @{}
$script:KurzfilmAusnahmen = @()   # Programme einzelner Regisseur:innen, die nicht zum "Kurzfilmprogramm" zaehlen
$korrekturDatei = Join-Path $PSScriptRoot '../daten/titel-korrekturen.json'
if (Test-Path $korrekturDatei) {
  $korrekturJson = Get-Content $korrekturDatei -Raw -Encoding UTF8 | ConvertFrom-Json
  $korrekturJson.korrekturen.PSObject.Properties | ForEach-Object { $script:Titelkorrekturen[$_.Name.ToLowerInvariant()] = $_.Value }
  if ($korrekturJson.kurzfilmAusnahmen) { $script:KurzfilmAusnahmen = @($korrekturJson.kurzfilmAusnahmen | ForEach-Object { $_.ToLowerInvariant() }) }
}

# Enthaelt der Text Buchstaben ausserhalb der lateinischen Schrift (japanisch, kyrillisch, griechisch, arabisch ...)?
# Lateinische Buchstaben mit Akzent (Ö, é, ł, ő ...) zaehlen als lateinisch.
function Test-FremdeSchrift([string]$Text) {
  if (-not $Text) { return $false }
  return [regex]::IsMatch($Text, '(?![\p{IsBasicLatin}\p{IsLatin-1Supplement}\p{IsLatinExtended-A}\p{IsLatinExtended-B}\p{IsLatinExtendedAdditional}])\p{L}')
}

function Get-BereinigterTitel([string]$Titel) {
  # Korrektur zuerst fuer den unveraenderten Titel, dann fuer den bereinigten
  $roh = $Titel.Trim().ToLowerInvariant()
  if ($script:Titelkorrekturen.ContainsKey($roh)) { return $script:Titelkorrekturen[$roh] }
  $t = Get-BereinigterTitelOhneKorrektur $Titel
  $k = $t.ToLowerInvariant()
  if ($script:Titelkorrekturen.ContainsKey($k)) { return $script:Titelkorrekturen[$k] }
  return $t
}

function Get-BereinigterTitelOhneKorrektur([string]$Titel) {
  $t = $Titel.Trim()
  # "Originaltitel | deutscher Titel" (Filmhaus, z. B. "Tre Ciotole | Drei Abschiede"): deutschen Teil nehmen.
  # Steht hinter dem Strich ein Vorfilm ("Why Worry? | Vorfilm: Harvest Hands"), den Teil davor.
  # Der senkrechte Strich trennt sonst intern Titel und Jahr.
  # Steht hinter dem Strich nur die Fassung ("Colony | Korean. OmeU", "Full Phil | Engl. OV & Franz. OmeU", Zoo Palast und Savoy), zuerst abtrennen.
  # Eine Sprache zaehlt nur als Abkuerzung mit Punkt, sonst fiele ein deutscher Titel wie "Sirat | Wueste OmU" weg.
  $fassung = '(?:\p{L}{2,8}\.\s*)?(?:OmU|OmdU|OmeU|OmenglU|OV|OF|DF)'
  $t = [regex]::Replace($t, "\s+\|\s+$fassung(?:\s*[&/+,]\s*$fassung)*\s*$", '', 'IgnoreCase').Trim()
  if ($t -match '^(.+?)\s+\|\s+(.+)$') { $t = if ($Matches[2] -match '(?i)^Vor(film|programm)\b') { $Matches[1].Trim() } else { $Matches[2].Trim() } }
  # Ueberraschungsfilme einheitlich: alte Filme (Review, Kult, Retro) -> "Kult Sneak", neue Filme -> "Sneak Preview"
  if ($t -match '(?i)\bsneak\b|überraschungs(film|preview)') {
    # Ganzes Wort pruefen: "Preview" enthaelt sonst auch "review"
    if ($t -match '(?i)\b(review|kult|retro)') { return 'Kult Sneak' } else { return 'Sneak Preview' }
  }
  # Kurzfilm-Vorstellungen einheitlich "Kurzfilmprogramm", ausser Programme einzelner Regisseur:innen (kurzfilmAusnahmen)
  # "Shorts" als ganzes Wort oder am Wortende ("OHMshorts"), nicht das einzelne Wort "Short"
  # "Open Screen": offener Kurzfilmabend, z. B. "Open Screen - Ein kurzes Jahr"
  if ($t -match '(?i)kurz\.?\s?film|shorts\s+attack|shorts\b|\bopen[\s-]screen\b') {
    if ($script:KurzfilmAusnahmen -notcontains $t.ToLowerInvariant()) { return 'Kurzfilmprogramm' }
  }
  # Fassungen am Ende, z. B. "(OV)", " - OmU", "(jap.OmU)", "(Hindi OmU/OmeU)", "(Extended)"
  # Reihenfolge wichtig: zuerst ganze Klammern mit Sprachangabe, sonst bleibt "(jap." stehen
  $hinten = @(
    '\s*\([^)]*\b(?:OmU|OmdU|OmeU|OV)\b[^)]*\)\s*$'
    '\s*(?:[-–|:]\s*)?[\(\[]?\s*(?:OmU|OmdU|OmeU|OmenglU|OV|OF|O\.V\.|engl\.?\s*OV|Original\s*(?:Version|Fassung)|3D|2D|IMAX|Dolby\s*Atmos|D-BOX|4DX|ScreenX|Deutsche\s*Fassung|DF)\s*[\)\]]?\s*$'
    '\s*\((?:Extended|Extended Edition|Director.s Cut)\)\s*$'
    # Reihenzusaetze der Kinos am Ende
    '\s+[-–]\s*(?:Best of Cinema|Seniorenkino|CineSpecial|Anime Nights(?: \d{4})?|Das Kinoerlebnis)\s*$'
    # Anlaesse und Wiederauffuehrungen: "(Eroeffnungsfilm)", "(35-jaehriges Jubilaeum)", "(WA: 2026)", "(1990)"
    '\s*\((?:Er(?:ö|oe)ffnungsfilm|Abschlussfilm|\d+[-.\s]*j(?:ä|ae)hriges Jubil(?:ä|ae)um|Jubil(?:ä|ae)umsfassung|WA(?::?\s*\d{4})?|\d{4})\)\s*$'
    # Vorprogramm: "Astero | Vorprogramm: Die Abenteuer des Villar" -> "Astero"
    '\s*\|\s*Vorprogramm:.*$'
  )
  # Reihen und Sonderformate davor, z. B. "CineSpecial: ", "Preview: ", "Mein erster Kinobesuch: "
  $vorne = '^\s*(?:CineSpecial|CineLady(?: Preview| Special)?|Happy Family[- ]Preview|Preview|Vorpremiere|Premiere|Mein erster Kinobesuch|Sneak Preview|Stummfilmmatinee|Jonathans Retroflimmern|Midnight Movie)\s*:\s+|^\s*\([A-Za-z]{2,3}\)\s+|^\s*(?:Er(?:ö|oe)ffnungsfilm|Abschlussfilm)\s*:?\s+'   # auch Sprachkuerzel wie "(Hi) " und "Eroeffnungsfilm Predator"
  do {
    $vorher = $t
    foreach ($m in $hinten) { $t = [regex]::Replace($t, $m, '', 'IgnoreCase').Trim() }
    $t = [regex]::Replace($t, $vorne, '', 'IgnoreCase').Trim()
  } while ($t -ne $vorher -and $t)
  return $t
}

# Vergleichsschluessel: Kleinbuchstaben, nur Buchstaben und Ziffern
function Get-TitelSchluessel([string]$Titel) {
  $t = (Get-BereinigterTitel $Titel).ToLowerInvariant()
  $t = $t.Replace('ß', 'ss').Replace('&', 'und')
  return [regex]::Replace($t, '[^\p{L}\p{Nd}]', '')
}

# Sucht einen Film im Bestand. $bekannt (Titelschluessel -> Zeile) und $haupttitel (Haupttitel ohne Untertitel -> Zeile)
# legt aktualisieren.ps1 an. Der ungekuerzte Titel gilt immer. Gekuerzte Titel nur, wenn das Jahr der Kinoseite nicht
# widerspricht, sonst wird aus "Mad Max" (1979) der Film "Mad Max: Fury Road" (2015).
function Find-Film([string]$Titel, [string]$Jahr = '') {
  $s = Get-TitelSchluessel $Titel
  if ($s -and $bekannt.ContainsKey($s)) { return $bekannt[$s] }
  $passt = { param($Film) -not ($Jahr -match '^(\d{4})') -or -not ("$($Film.Produktionsjahr)" -match '^\d{4}') -or [math]::Abs([int]$Jahr.Substring(0, 4) - [int]"$($Film.Produktionsjahr)".Substring(0, 4)) -le 1 }
  $kandidaten = New-Object System.Collections.Generic.List[string]
  $kandidaten.Add($Titel)
  # Zusaetze wie "(35-jaehriges Jubilaeum)" oder " - Studio Ghibli (2024)" abtrennen
  $kurz = [regex]::Replace((Get-BereinigterTitel $Titel), '\s*\([^)]*\)\s*$', '')
  $kandidaten.Add($kurz)
  $kandidaten.Add(($kurz -split '\s+[-–]\s+')[0])
  # Reihenname davor, z. B. "Jonathans Retroflimmern: Hard Boiled" oder "Stummfilmmatinee: Nosferatu"
  if ($kurz -match '^[^:]{3,40}:\s+(.+)$') { $kandidaten.Add($Matches[1]); $kandidaten.Add(($Matches[1] -split '\s+[-–]\s+')[0]) }
  foreach ($k in $kandidaten) {
    $s = Get-TitelSchluessel $k
    if ($s -and $bekannt.ContainsKey($s) -and (& $passt $bekannt[$s])) { return $bekannt[$s] }
  }
  foreach ($k in $kandidaten) {
    $s = Get-TitelSchluessel $k
    if ($s -and $haupttitel.ContainsKey($s) -and $haupttitel[$s] -and (& $passt $haupttitel[$s])) { return $haupttitel[$s] }
  }
  return $null
}

# Felder eines HTML-Formulars mit ihren Vorgabewerten (Eingabefelder und ausgewaehlte Optionen)
function Get-FormularFelder([string]$FormHtml) {
  $felder = [ordered]@{}
  foreach ($inp in [regex]::Matches($FormHtml, '<input[^>]*>')) {
    $n = [regex]::Match($inp.Value, 'name="([^"]+)"')
    if (-not $n.Success) { continue }
    $v = [regex]::Match($inp.Value, 'value="([^"]*)"')
    $felder[[System.Net.WebUtility]::HtmlDecode($n.Groups[1].Value)] = if ($v.Success) { [System.Net.WebUtility]::HtmlDecode($v.Groups[1].Value) } else { '' }
  }
  foreach ($sel in [regex]::Matches($FormHtml, '(?s)<select[^>]*name="([^"]+)"[^>]*>(.*?)</select>')) {
    $opt = [regex]::Match($sel.Groups[2].Value, '<option value="([^"]*)"[^>]*selected')
    $felder[[System.Net.WebUtility]::HtmlDecode($sel.Groups[1].Value)] = if ($opt.Success) { [System.Net.WebUtility]::HtmlDecode($opt.Groups[1].Value) } else { '' }
  }
  return $felder
}

function Send-Formular([string]$Url, $Felder, $Sitzung = $null) {
  $koerper = ($Felder.Keys | ForEach-Object { [uri]::EscapeDataString($_) + '=' + [uri]::EscapeDataString([string]$Felder[$_]) }) -join '&'
  $p = @{ Uri = $Url; Method = 'Post'; Body = $koerper; ContentType = 'application/x-www-form-urlencoded; charset=utf-8'; UserAgent = $script:UserAgent; TimeoutSec = 60; UseBasicParsing = $true }
  if ($Sitzung) { $p.WebSession = $Sitzung }
  $antwort = Invoke-WebRequest @p
  Start-Sleep -Milliseconds 800
  return [Text.Encoding]::UTF8.GetString($antwort.RawContentStream.ToArray())
}

# Ergebnis eines Auslesers fuer ein Kino
function New-KinoErgebnis([string]$Kino, [string]$Url) {
  return [pscustomobject]@{ Kino = $Kino; Url = $Url; Ok = $false; Fehler = $null; Von = $null; Bis = $null; Termine = New-Object System.Collections.Generic.List[object] }
}

# ---------- Regionen (daten/regionen.json) ----------
# Liefert die Angaben einer Region, Pfade als absolute Pfade (ordner) bzw. Dateinamen.
function Get-Region([string]$Id = 'nuernberg') {
  $wurzel = (Resolve-Path "$PSScriptRoot/..").Path
  $r = @((Get-Content "$wurzel/daten/regionen.json" -Raw -Encoding UTF8 | ConvertFrom-Json).regionen | Where-Object { $_.id -eq $Id })
  if (-not $r.Count) { throw "Unbekannte Region '$Id' (siehe daten/regionen.json)" }
  $r = $r[0]
  $ordner = Join-Path $wurzel $r.ordner
  if (-not (Test-Path $ordner)) { New-Item -ItemType Directory $ordner | Out-Null }
  $r | Add-Member -NotePropertyName pfad -NotePropertyValue ((Resolve-Path $ordner).Path) -Force
  $r | Add-Member -NotePropertyName ziel -NotePropertyValue (Join-Path $wurzel $r.datei) -Force
  return $r
}
function Get-Regionen {
  $wurzel = (Resolve-Path "$PSScriptRoot/..").Path
  @((Get-Content "$wurzel/daten/regionen.json" -Raw -Encoding UTF8 | ConvertFrom-Json).regionen | ForEach-Object { Get-Region $_.id })
}
# Alle Bestandszeilen aller Regionen, fuer die gemeinsamen Filmangaben (TMDB, Wertungen)
function Get-AlleProgrammZeilen {
  foreach ($r in Get-Regionen) {
    $datei = Join-Path $r.pfad 'programm.json'
    if (Test-Path $datei) { (Get-Content $datei -Raw -Encoding UTF8 | ConvertFrom-Json).zeilen }
  }
}

# Tag als JJJJ-MM-TT aus einem JSON-Wert. PowerShell 7 macht aus Datumstexten beim Einlesen DateTime-Werte,
# Windows PowerShell 5.1 laesst sie als Text. Beides wird hier gleich behandelt.
function ConvertTo-IsoTag($Wert) {
  if ($Wert -is [datetime]) { return $Wert.ToString('yyyy-MM-dd') }
  return ([string]$Wert).Substring(0, 10)
}

# Wie Get-Seite, aber fuer Seiten in Latin-1 (ISO-8859-1) ohne Zeichensatzangabe, z. B. abaton.de
function Get-SeiteLatin1([string]$Url) {
  $antwort = Invoke-WebRequest -Uri $Url -UseBasicParsing -TimeoutSec 40 -UserAgent $script:UserAgent
  Start-Sleep -Milliseconds 800
  return [Text.Encoding]::GetEncoding(28591).GetString($antwort.RawContentStream.ToArray())
}

# Titel in Grossbuchstaben ("THE NEW WEST") in uebliche Schreibweise bringen, sonst unveraendert
function ConvertFrom-Grossschrift([string]$Titel) {
  if ($Titel -cmatch '\p{Ll}' -or $Titel -notmatch '\p{L}{3}') { return $Titel }
  $t = (Get-Culture).TextInfo.ToTitleCase($Titel.ToLower())
  # "Can'T" -> "Can't"
  return [regex]::Replace($t, "(['’])(\p{Lu})\b", { param($m) $m.Groups[1].Value + $m.Groups[2].Value.ToLower() })
}
