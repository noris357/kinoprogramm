# Tests fuer den Score-Verlauf (tools/score.ps1). Aufruf: pwsh -File tests/score.test.ps1
. "$PSScriptRoot/../tools/gemeinsam.ps1"
. "$PSScriptRoot/../tools/score.ps1"
$script:fehler = 0; $script:anzahl = 0
function Pruefe([string]$Name, $Ist, $Soll) { $script:anzahl++; if ("$Ist" -ne "$Soll") { $script:fehler++; "FEHLER ${Name}: '$Ist' statt '$Soll'" } }

$v = @{}
Pruefe 'neuer Tag' (Add-ScorePunkt $v '1' '2026-12-01' 70.26 '2026-12-01') $true
Pruefe 'zweiter Lauf am selben Tag' (Add-ScorePunkt $v '1' '2026-12-01' 71 '2026-12-01') $false
Pruefe 'heutiger Wert ersetzt' $v['1'][0].wert 71
[void](Add-ScorePunkt $v '1' '2026-12-01' 50 '2026-12-02')
Pruefe 'frueherer Tag bleibt' $v['1'][0].wert 71
[void](Add-ScorePunkt $v '1' '2026-11-30' 50 '2026-12-02')
Pruefe 'nichts vor dem letzten Eintrag' $v['1'].Count 1
[void](Add-ScorePunkt $v '1' '2026-12-02' 72.5 '2026-12-02')

$datei = [IO.Path]::GetTempFileName()
Write-ScoreVerlauf $datei @{ schnitt = $v['1']; filme = $v }
$neu = Read-ScoreVerlauf $datei
Remove-Item $datei
Pruefe 'Datei: Zahl der Punkte' $neu.filme['1'].Count 2
Pruefe 'Datei: Tag' $neu.filme['1'][1].tag '2026-12-02'
Pruefe 'Datei: Wert' ($neu.filme['1'][1].wert -eq 72.5) $true

if ($script:fehler) { "$script:fehler von $script:anzahl Score-Tests fehlgeschlagen"; exit 1 }
"$script:anzahl von $script:anzahl Score-Tests bestanden"
