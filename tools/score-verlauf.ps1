# Schreibt den Verlauf der Scores nach daten/score-verlauf.json. Die Website zeigt ihn im Filmfenster.
# Aufruf aus dem Ordner website, nach mdblist.ps1:  powershell -ExecutionPolicy Bypass -File tools\score-verlauf.ps1
#
# Je Film (TMDB-ID) ein Eintrag [Tag, Score] fuer jeden Tag, an dem mdblist.ps1 die Wertungen neu abgerufen hat.
# Fruehere Tage bleiben unveraendert, nur der heutige Eintrag wird bei einem zweiten Lauf ersetzt.
# "schnitt": durchschnittlicher Score aller Filme an diesem Tag. Einzelwertungen stehen nicht in der Datei.
# Die Tage vom 06.11. bis 21.12.2026 sind aus der Git-Historie von wertungen.json nachgetragen, mit der Formel vom 21.12.2026.
$tools = $PSScriptRoot
. (Join-Path $tools 'gemeinsam.ps1')
. (Join-Path $tools 'score.ps1')
$daten = (Resolve-Path "$tools/../daten").Path
$ziel = Join-Path $daten 'score-verlauf.json'
$heute = (Get-Heute).ToString('yyyy-MM-dd')

$mdb = @{}
(Get-Content (Join-Path $daten 'wertungen.json') -Raw -Encoding UTF8 | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $mdb[$_.Name] = $_.Value }
$infos = @((Get-Content (Join-Path $daten 'filminfos.json') -Raw -Encoding UTF8 | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $_.Value })
$einstellungen = Get-ScoreEinstellungen (Join-Path $daten 'score-gewichte.json')
$bezug = Get-ScoreBezug $infos $mdb $einstellungen
$werte = (Get-Scores $bezug $bezug $einstellungen).werte
if (-not $werte.Count) { 'Score-Verlauf: keine Scores, Datei bleibt unveraendert.'; return }

$verlauf = Read-ScoreVerlauf $ziel
$neu = 0
foreach ($id in $werte.Keys) {
  if (-not $mdb.ContainsKey($id)) { continue }
  $tag = ConvertTo-IsoTag $mdb[$id].geprueft
  if (Add-ScorePunkt $verlauf.filme $id $tag $werte[$id] $heute) { $neu++ }
}
[void](Add-ScorePunkt $verlauf 'schnitt' $heute ($werte.Values | Measure-Object -Average).Average $heute)
Write-ScoreVerlauf $ziel $verlauf
"Score-Verlauf: $neu neue Messungen, $($verlauf.filme.Count) Filme"
