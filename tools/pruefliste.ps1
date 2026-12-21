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
$ausgabe = [ordered]@{
  hinweis = 'Kommende Filme ohne TMDB-Treffer, erzeugt von tools/pruefliste.ps1, nicht von Hand bearbeiten.'
  filme = $filme
}
[IO.File]::WriteAllText($ziel, ($ausgabe | ConvertTo-Json -Depth 4), (New-Object Text.UTF8Encoding $false))
"Pruefliste: $($filme.Count) Filme ohne TMDB-Treffer, davon $(@($filme | Where-Object { $_.seit -eq $heute }).Count) neu"
