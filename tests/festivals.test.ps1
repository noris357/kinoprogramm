# Tests fuer die Terminerkennung (tools/festival-termine.ps1). Aufruf: pwsh -File tests/festivals.test.ps1
. "$PSScriptRoot/../tools/festival-termine.ps1"
$script:fehler = 0; $script:anzahl = 0
function Pruefe([string]$Text, [string]$Soll) {
  $script:anzahl++
  $ist = @(Get-FestivalZeitraeume $Text | ForEach-Object { "$($_.von)|$($_.bis)" }) -join ' '
  if ($ist -ne $Soll) { $script:fehler++; "FEHLER ${Text}: '$ist' statt '$Soll'" }
}
Pruefe 'FilmFest Hamburg 30.9.  – 9.10.2027' '2027-09-30|2027-10-09'
Pruefe 'Kurzfilm Festival (1. bis 6. Juni 2027)' '2027-06-01|2027-06-06'
Pruefe 'abgedreht! am 24. und 25. März 2027' '2027-03-24|2027-03-25'
Pruefe 'JFFH 2027 läuft von 16.06.2027 bis 20.06.2027.' '2027-06-16|2027-06-20'
Pruefe '30. September bis 9. Oktober 2027' '2027-09-30|2027-10-09'
Pruefe 'Hamburg 04.-07.02.2027' '2027-02-04|2027-02-07'
Pruefe 'Do, 4.2. bis So, 7.2.2027' '2027-02-04|2027-02-07'
Pruefe 'June 1–6, 2027' '2027-06-01|2027-06-06'
Pruefe 'from 1 to 6 June 2027' '2027-06-01|2027-06-06'
Pruefe '28.12. bis 3.1.2027' '2026-12-28|2027-01-03'
Pruefe 'Deadline: 31. Januar 2027' ''
Pruefe 'Spielzeit 1. Januar bis 30. Juni 2027' ''
Pruefe '31. bis 35. Mai 2027' ''
Pruefe 'Tel. 040 12-34 56 2027' ''
"$script:anzahl Tests, $script:fehler Fehler"
if ($script:fehler) { exit 1 }
