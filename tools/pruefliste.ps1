# Schreibt kommende Filme ohne TMDB-Treffer nach daten/pruefliste.json, damit Claude sie dem Besitzer vorlegen kann.
# Bewusst eine Datei und kein GitHub-Issue: Issues und Kommentare loesen Mails aus.
# Aufruf im Workflow nach tools/tmdb.ps1. "seit" ist der Tag, an dem ein Film zum ersten Mal auf der Liste stand.
# Erledigt ist ein Film, sobald er in daten/tmdb-zuordnung.json steht (Nummer oder null fuer "kein TMDB-Eintrag"),
# in daten/titel-korrekturen.json umbenannt oder in daten/ausschluss.txt ausgeschlossen ist.

. "$PSScriptRoot/gemeinsam.ps1"
$daten = (Resolve-Path "$PSScriptRoot/../daten").Path
$ziel = "$daten/pruefliste.json"
$heute = (Get-Heute).ToString('yyyy-MM-dd')

$infos = @{}
(Get-Content "$daten/filminfos.json" -Raw -Encoding UTF8 | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $infos[$_.Name] = $_.Value }
$zuordnung = @{}
(Get-Content "$daten/tmdb-zuordnung.json" -Raw -Encoding UTF8 | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $zuordnung[$_.Name] = $true }

# Seit wann steht ein Film auf der Liste? Aus der vorherigen Fassung uebernehmen
$seit = @{}
if (Test-Path $ziel) { foreach ($f in (Get-Content $ziel -Raw -Encoding UTF8 | ConvertFrom-Json).filme) { $seit[$f.schluessel] = ConvertTo-IsoTag $f.seit } }

$offen = [ordered]@{}
foreach ($r in Get-Regionen) {
  $datei = Join-Path $r.pfad 'programm.json'
  if (-not (Test-Path $datei)) { continue }
  foreach ($z in (Get-Content $datei -Raw -Encoding UTF8 | ConvertFrom-Json).zeilen) {
    $tag = ConvertTo-IsoTag $z.Datum
    if (-not $tag -or $tag -lt $heute) { continue }
    $k = "$($z.Titel)|$($z.Produktionsjahr)"
    if (-not $infos.ContainsKey($k) -or -not $infos[$k].nichtGefunden -or $zuordnung.ContainsKey($k)) { continue }
    if ((Get-BereinigterTitel $z.Titel) -match '^(Sneak Preview|Kult Sneak|Kurzfilmprogramm)$') { continue }
    if (-not $offen.Contains($k)) { $offen[$k] = [pscustomobject]@{ Titel = $z.Titel; Jahr = $z.Produktionsjahr; Regie = $z.'Regisseur:in'; Kino = $z.Kino; Datum = $tag; Link = $null } }
    $f = $offen[$k]
    if ($tag -lt $f.Datum) { $f.Datum = $tag; $f.Kino = $z.Kino }
    if (-not $f.Link -and $z.PSObject.Properties['Link'] -and "$($z.Link)" -match '^https?://[^\s<>()|]+$') { $f.Link = $z.Link }
  }
}
$filme = @($offen.GetEnumerator() | Sort-Object { $_.Value.Datum }, { $_.Value.Titel } | ForEach-Object {
  $f = $_.Value
  [ordered]@{
    schluessel = $_.Key; titel = $f.Titel; jahr = $f.Jahr; regie = $f.Regie; kino = $f.Kino; ersterTermin = $f.Datum; link = $f.Link
    seit = $(if ($seit[$_.Key]) { $seit[$_.Key] } else { $heute })
  }
})
# Adressen, auf die kommende Termine verlinken und die noch nicht in link-domains.json stehen (etwa ein neues Portal)
$erlaubt = @((Get-Content "$daten/link-domains.json" -Raw -Encoding UTF8 | ConvertFrom-Json).domains)
$seitLink = @{}
if (Test-Path $ziel) { foreach ($l in (Get-Content $ziel -Raw -Encoding UTF8 | ConvertFrom-Json).neueLinks) { if ($l) { $seitLink[$l.domain] = ConvertTo-IsoTag $l.seit } } }
$neu = [ordered]@{}
foreach ($r in (Get-Content "$daten/regionen.json" -Raw -Encoding UTF8 | ConvertFrom-Json).regionen) {
  $datei = "$daten/../$($r.datei)"
  if (-not (Test-Path $datei)) { continue }
  $text = Get-Content $datei -Raw -Encoding UTF8
  $von = $text.IndexOf('{')
  $d = $text.Substring($von, $text.LastIndexOf('}') - $von + 1) | ConvertFrom-Json
  foreach ($t in $d.termine) {
    if ((ConvertTo-IsoTag $t[2]) -lt $heute) { continue }
    $link = $d.kinoLinks[$t[1]]
    if ($t.Count -gt 4 -and $null -ne $t[4] -and $t[4] -ge 0) { $link = $d.filmLinks[$t[4]] }
    if ("$link" -notmatch '^https?://(www\.)?([^/?#:]+)') { continue }
    $domain = $Matches[2].ToLowerInvariant()
    if ($erlaubt -contains $domain -or $neu.Contains($domain)) { continue }
    $neu[$domain] = [ordered]@{ domain = $domain; region = $r.name; kino = $d.kinos[$t[1]]; link = $link; seit = $(if ($seitLink[$domain]) { $seitLink[$domain] } else { $heute }) }
  }
}
$ausgabe = [ordered]@{
  hinweis = 'Kommende Filme ohne TMDB-Treffer, erzeugt von tools/pruefliste.ps1, nicht von Hand bearbeiten.'
  filme = $filme
  neueLinks = @($neu.Values)
}
[IO.File]::WriteAllText($ziel, ($ausgabe | ConvertTo-Json -Depth 4), (New-Object Text.UTF8Encoding $false))
"Pruefliste: $($filme.Count) Filme ohne TMDB-Treffer, davon $(@($filme | Where-Object { $_.seit -eq $heute }).Count) neu"
"Pruefliste: $($neu.Count) neue Link-Adressen"
