# Test der Datumsangaben aus der Google-Drive-Ordneransicht (Cineplex Fuerth): pwsh -File tests/cineplex.test.ps1
. "$PSScriptRoot/../tools/quellen/cineplex.ps1"
$jetzt = [datetime]'2026-12-22T14:00:00'
$faelle = @(
  @('11:14 pm', $jetzt, '2026-12-22'),
  @('Dec 10', $jetzt, '2026-12-10'),
  @('Nov 21', $jetzt, '2026-11-21'),
  @('Dec 28', [datetime]'2027-01-03T09:00:00', '2026-12-28'),
  @('11/21/25', $jetzt, '2025-11-21'),
  @('unbekannt', $jetzt, '')
)
$fehler = 0
foreach ($f in $faelle) {
  $d = ConvertFrom-DriveDatum $f[0] $f[1]
  $ist = if ($d) { $d.ToString('yyyy-MM-dd') } else { '' }
  if ($ist -ne $f[2]) { $fehler++; Write-Output "FEHLER: '$($f[0])' ergibt '$ist', erwartet '$($f[2])'" }
}
# Ganze Ordneransicht mit nachgestellter Seite: eine frische Datei wird geladen, eine alte und eine fremde nicht
$script:geladen = @()
function Get-Seite { param($Url) $script:seite }
function Invoke-WebRequest { param($Uri, $OutFile, [switch]$UseBasicParsing, $TimeoutSec, $UserAgent) $script:geladen += $Uri; Set-Content $OutFile 'x' }
$kultur = [Globalization.CultureInfo]::InvariantCulture
$script:seite = ''
foreach ($e in @(@('frisch', 'a.webarchive', -3), @('alt', 'b.html', -40), @('fremd', 'c.pdf', -3))) {
  $script:seite += "<div id=`"entry-$($e[0])`"><div class=`"flip-entry-title`">$($e[1])</div><div class=`"flip-entry-last-modified`"><div>$((Get-Date).AddDays($e[2]).ToString('MMM d', $kultur))</div></div></div>"
}
$dateien = @(Get-CineplexDriveDateien 'test' (Get-Date).AddDays(-14))
if ($dateien.Count -ne 1 -or $script:geladen.Count -ne 1 -or $script:geladen[0] -notmatch 'id=frisch&') { $fehler++; Write-Output "FEHLER: Ordneransicht liefert $($dateien.Count) Dateien, erwartet 1" }
$dateien | Remove-Item
$anzahl = $faelle.Count + 1
Write-Output "$($anzahl - $fehler) von $anzahl Cineplex-Tests bestanden"
if ($fehler) { exit 1 }
