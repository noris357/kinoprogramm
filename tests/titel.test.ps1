# Prueft die Titelbereinigung (tools/gemeinsam.ps1), vor allem Kurzfilmprogramme.
# Aufruf aus dem Ordner website:  powershell -NoProfile -ExecutionPolicy Bypass -File tests/titel.test.ps1
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../tools/gemeinsam.ps1"

$faelle = [ordered]@{
  # Open Screen ist immer ein Kurzfilmprogramm
  'Open Screen - Ein kurzes Jahr' = 'Kurzfilmprogramm'
  'Open Screen' = 'Kurzfilmprogramm'
  'OPEN SCREEN Dezember' = 'Kurzfilmprogramm'
  'Open-Screen' = 'Kurzfilmprogramm'
  'Preview: Open Screen' = 'Kurzfilmprogramm'
  # Aehnliche Titel bleiben unberuehrt
  'Open Water' = 'Open Water'
  'Silent Screen' = 'Silent Screen'
  # Bisheriges Verhalten bleibt
  'Shorts Attack: Winter' = 'Kurzfilmprogramm'
  'Buster Keaton Shorts' = 'Buster Keaton Shorts'
  'Preview: We Are All Strangers' = 'We Are All Strangers'
  'Sneak Preview' = 'Sneak Preview'
  # Weihnachtsfilme unter dem Titel, den TMDB kennt
  "National Lampoon's X-Mas Vacation" = 'Schöne Bescherung'
  'Tabaluga & Leo - Der Weihnachtsfilm' = 'Tabaluga - Der Weihnachtsfilm'
}
$fehler = 0
foreach ($f in $faelle.GetEnumerator()) {
  $ist = Get-BereinigterTitel $f.Key
  if ($ist -cne $f.Value) { $fehler++; Write-Output "FEHLER: '$($f.Key)' ergibt '$ist', erwartet '$($f.Value)'" }
}
Write-Output "$($faelle.Count - $fehler) von $($faelle.Count) Titeltests bestanden"
if ($fehler) { exit 1 }
