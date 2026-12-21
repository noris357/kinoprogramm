# Legt dem Besitzer kommende Filme ohne TMDB-Treffer zur Pruefung vor: ein GitHub-Issue "Filme ohne TMDB-Treffer".
# Aufruf im Workflow nach tools/tmdb.ps1 (braucht gh und GH_TOKEN). Neue Filme meldet zusaetzlich ein Kommentar,
# denn nur Kommentare loesen eine Benachrichtigung aus. Ist nichts mehr offen, wird das Issue geschlossen.
# Erledigt ist ein Film, sobald er in daten/tmdb-zuordnung.json steht (Nummer oder null fuer "kein TMDB-Eintrag"),
# in daten/titel-korrekturen.json umbenannt oder in daten/ausschluss.txt ausgeschlossen ist.
# -NurAnzeigen gibt die Liste aus, ohne GitHub anzusprechen.
param([switch]$NurAnzeigen)

. "$PSScriptRoot/gemeinsam.ps1"
$daten = (Resolve-Path "$PSScriptRoot/../daten").Path
$issueTitel = 'Filme ohne TMDB-Treffer'
$heute = (Get-Heute).ToString('yyyy-MM-dd')

$infos = @{}
(Get-Content "$daten/filminfos.json" -Raw -Encoding UTF8 | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $infos[$_.Name] = $_.Value }
$zuordnung = @{}
(Get-Content "$daten/tmdb-zuordnung.json" -Raw -Encoding UTF8 | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $zuordnung[$_.Name] = $true }

# Titel stammen von fremden Seiten: als Code setzen, damit sie weder Formatierung noch Erwaehnungen ausloesen
function ConvertTo-Zelle([string]$Text) { '`' + ([regex]::Replace($Text, '[`|\r\n]', ' ')).Trim() + '`' }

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
# Kennung je Film, unsichtbar im Text des Issues. Daran erkennt der naechste Lauf, was schon gemeldet ist.
$sha = [Security.Cryptography.SHA256]::Create()
function Get-Kennung([string]$Text) { 'film:' + (-join ($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($Text))[0..7] | ForEach-Object { $_.ToString('x2') })) }

$liste = @($offen.GetEnumerator() | Sort-Object { $_.Value.Datum }, { $_.Value.Titel } | ForEach-Object {
  $f = $_.Value
  $d = $f.Datum.Substring(8, 2) + '.' + $f.Datum.Substring(5, 2) + '.' + $f.Datum.Substring(0, 4)
  $angaben = (@($f.Jahr, $f.Regie) | Where-Object { $_ }) -join ', '
  $suche = 'https://www.themoviedb.org/search?query=' + [uri]::EscapeDataString((Get-BereinigterTitel $f.Titel)).Replace('(', '%28').Replace(')', '%29')
  $links = "[TMDB]($suche)" + $(if ($f.Link) { " · [Kino]($($f.Link))" })
  [pscustomobject]@{ Kennung = Get-Kennung $_.Key; Zeile = "| $(ConvertTo-Zelle $f.Titel) | $(if ($angaben) { ConvertTo-Zelle $angaben }) | $d | $(ConvertTo-Zelle $f.Kino) | $links |" }
})
$kopf = "| Titel | Angaben | Erster Termin | Kino | Links |`n| --- | --- | --- | --- | --- |`n"
$text = @"
Diese Filme mit kommenden Terminen hat TMDB nicht gefunden. Je Eintrag gibt es vier Möglichkeiten:

- **Titel korrigieren**, wenn der Film dort anders heißt
- **TMDB-Nummer nennen**, wenn du den Eintrag gefunden hast
- **Ausschließen**, wenn es kein Film ist
- **So lassen**, dann wird er nicht mehr vorgelegt

Die Entscheidung am besten Claude im Chat nennen. Die Liste aktualisiert sich nach jedem Programmlauf.

"@ -replace "`r", ''
$text += "`n" + $kopf + (($liste | ForEach-Object Zeile) -join "`n") + "`n`n<!-- " + (($liste | ForEach-Object Kennung) -join ' ') + " -->`n"

"Prüfliste: $($liste.Count) Filme ohne TMDB-Treffer"
if ($NurAnzeigen) { $text; return }

$repo = "repos/$env:GITHUB_REPOSITORY"
function Invoke-Gh([string[]]$Argumente) {
  $aus = & gh api @Argumente
  if ($LASTEXITCODE -ne 0) { throw "gh api $($Argumente -join ' ') ist fehlgeschlagen" }
  return (($aus -join "`n") | ConvertFrom-Json)
}
function Save-Text([string]$Inhalt) {
  $datei = [IO.Path]::GetTempFileName()
  [IO.File]::WriteAllText($datei, $Inhalt, (New-Object Text.UTF8Encoding $false))
  return $datei
}

# Nur das eigene Issue des Workflows verwenden: im oeffentlichen Repository kann jeder eines mit gleichem Titel anlegen
$alle = @(Invoke-Gh @("$repo/issues?state=all&creator=github-actions%5Bbot%5D&per_page=100") | ForEach-Object { $_ })
$issue = @($alle | Where-Object { $_.title -eq $issueTitel -and -not $_.pull_request } | Sort-Object number -Descending) | Select-Object -First 1
$pfad = if ($issue) { "$repo/issues/$($issue.number)" }

if (-not $liste.Count) {
  if ($issue -and $issue.state -eq 'open') {
    $null = Invoke-Gh @('-X', 'PATCH', $pfad, '-f', 'state=closed', '-F', "body=@$(Save-Text "Alle Filme sind geklärt.")")
    "Issue $($issue.number) geschlossen"
  }
  return
}
$datei = Save-Text $text
if (-not $issue) {
  $i = Invoke-Gh @("$repo/issues", '-f', "title=$issueTitel", '-f', "assignees[]=$env:GITHUB_REPOSITORY_OWNER", '-F', "body=@$datei")
  "Issue $($i.number) angelegt"
  return
}
$bekannt = [string]$issue.body
$neu = @($liste | Where-Object { -not $bekannt.Contains($_.Kennung) })
# Geschlossen und nichts Neues: der Besitzer hat die Liste selbst abgehakt, dann geschlossen lassen
$argumente = @('-X', 'PATCH', $pfad, '-F', "body=@$datei")
if ($neu.Count) { $argumente += '-f', 'state=open' }
$null = Invoke-Gh $argumente
if ($neu.Count) {
  $k = Save-Text ("Neu ohne TMDB-Treffer:`n`n" + $kopf + (($neu | ForEach-Object Zeile) -join "`n") + "`n")
  $null = Invoke-Gh @("$pfad/comments", '-F', "body=@$k")
}
"Issue $($issue.number) aktualisiert, $($neu.Count) neu"
