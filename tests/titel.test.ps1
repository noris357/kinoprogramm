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
  'Tabaluga & Leo - Der Weihnachtsfilm' = 'Tabaluga und Leo: Der Weihnachtsfilm'
  # Tippfehler, Sprachangaben und Reihennamen der Kinos
  'Mein Frau, unsere Schwiegertochter und ich' = 'Meine Frau, unsere Schwiegertochter und ich'
  '2 Aile Arasinda (türk.)' = '2 Aile Arasında'
  'Pervaneler (türk.)' = 'Pervaneler'
  'Der Schöne Mittwoch präsentiert von radioeins: Eine Schule für Jane Cumming' = 'Eine Schule für Jane Cumming'
  'The Angry Birds Movie 3' = 'Angry Birds 3 - Der Film'
  # Doppelvorstellung und Kurzfilmabende ohne "Kurzfilm" im Titel
  'The Devil Wears Drag' = 'Double Feature: Der Teufel trägt Prada 1 + 2'
  'Best of: Tanzfilme!' = 'Kurzfilmprogramm'
  'PaderPorn: Moving In / Moving Out' = 'Kurzfilmprogramm'
  'Twilight: Breaking Dawn Part 1 + Part 2' = 'Double Feature: Twilight: Breaking Dawn 1 + 2'
  'Erich Kästner – Double Feature' = 'Double Feature: Pünktchen und Anton + Das fliegende Klassenzimmer'
  'Dune: Part II' = 'Dune: Part Two'
  '26. Heilige-Preview-Nacht' = 'Sneak Preview'
  'Kinokränzchen' = 'Sneak Preview'
  'Finding Vivian Meier' = 'Finding Vivian Maier'
  'Der kleine Maulwurf (1963-1975)' = 'Der kleine Maulwurf'
  'Von Halbstarken bis Hippies: Der Traum von Lieschen Müller' = 'Der Traum von Lieschen Müller'
  "L'amore Kasper" = "L'AmoreKasper"
  'Mo & Friese Unterwegs: Flugversuche' = 'Kurzfilmprogramm'
  'Anishort Festival - Special' = 'Kurzfilmprogramm'
  'Öffentliche Testsichtung' = 'Kult Sneak'
  'Mulholland Drive (WA)' = 'Mulholland Drive'
  'Midnight Movie: Bestie des Grauens' = 'Bestie des Grauens'
  'Adams 8' = 'Adams Acht'
  'Metropolis (1925/26)' = 'Metropolis'
  'Der Schöne Mittwoch präsentiert von radioeins: „Garten der Hoffnung“' = 'Garten der Hoffnung'
  # Hinter dem senkrechten Strich steht nur die Fassung (Zoo Palast, Savoy)
  'Black Sheeps | Engl. OV' = 'Black Sheeps'
  'Colony | Korean. OmeU' = 'Colony'
  'Full Phil | Engl. OV & Franz. OmeU' = 'Full Phil'
  'Wicker - Kein Mann von der Stange | Engl. OmdU' = 'Wicker - Kein Mann von der Stange'
  # Sonst gilt weiter der deutsche Titel hinter dem Strich
  'Tre Ciotole | Drei Abschiede' = 'Drei Abschiede'
  'Tre Ciotole | Drei Abschiede (OmU)' = 'Drei Abschiede'
}
$fehler = 0
foreach ($f in $faelle.GetEnumerator()) {
  $ist = Get-BereinigterTitel $f.Key
  if ($ist -cne $f.Value) { $fehler++; Write-Output "FEHLER: '$($f.Key)' ergibt '$ist', erwartet '$($f.Value)'" }
}
# Werkstattkino: Hinweise hinter dem senkrechten Strich sind keine Titel
. "$PSScriptRoot/../tools/quellen/muenchen/einzelkinos.ps1"
$werkstatt = [ordered]@{
  'WE ARE ALL STRANGERS (OmU) | Letzte Vorstellung!' = 'WE ARE ALL STRANGERS'
  'TECHNICOLOR DREAMS** (DF) | 16mm (siehe Newsletter)' = 'TECHNICOLOR DREAMS'
  'FADING TREASURES** (englF) | 16mm (siehe Newsletter)' = 'FADING TREASURES'
  'IN MEMORIAM CLINT EASTWOOD (siehe Newsletter)' = 'IN MEMORIAM CLINT EASTWOOD'
  'DAS AUSGEBRANNTE KINO (CINEMA BRUCIATO)' = 'DAS AUSGEBRANNTE KINO (CINEMA BRUCIATO)'
}
foreach ($f in $werkstatt.GetEnumerator()) {
  $ist = Get-WerkstattkinoTitel $f.Key
  if ($ist -cne $f.Value) { $fehler++; Write-Output "FEHLER: '$($f.Key)' ergibt '$ist', erwartet '$($f.Value)'" }
}
# Zuordnung zum Bestand: gekuerzte Titel nur bei passendem Jahr
$fury = [pscustomobject]@{ Titel = 'Mad Max: Fury Road'; Produktionsjahr = '2015' }
$heim = [pscustomobject]@{ Titel = 'Heimsuchung - Eine Jahrhundertgeschichte'; Produktionsjahr = '2026' }
$bekannt = @{ (Get-TitelSchluessel $fury.Titel) = $fury; (Get-TitelSchluessel $heim.Titel) = $heim }
$haupttitel = @{ (Get-TitelSchluessel 'Mad Max') = $fury; (Get-TitelSchluessel 'Heimsuchung') = $heim }
$suche = @(
  @('Mad Max', '1979', ''), @('Mad Max – Jenseits der Donnerkuppel', '1985', ''), @('Mad Max: Fury Road', '', 'Mad Max: Fury Road'),
  @('Heimsuchung', '2025', 'Heimsuchung - Eine Jahrhundertgeschichte'), @('Heimsuchung', '', 'Heimsuchung - Eine Jahrhundertgeschichte')
)
foreach ($f in $suche) {
  $ist = "$((Find-Film $f[0] $f[1]).Titel)"
  if ($ist -cne $f[2]) { $fehler++; Write-Output "FEHLER: '$($f[0])' ($($f[1])) findet '$ist', erwartet '$($f[2])'" }
}
$anzahl = $faelle.Count + $werkstatt.Count + $suche.Count
Write-Output "$($anzahl - $fehler) von $anzahl Titeltests bestanden"
if ($fehler) { exit 1 }
