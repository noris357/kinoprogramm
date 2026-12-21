# Liest Zeitraeume wie "30.9. bis 9.10.2027", "1. bis 6. Juni 2027" oder "June 1-6, 2027" aus Seitentext.
# Nur Zeitraeume mit Jahr und hoechstens 45 Tagen, damit aus Einzelterminen und Anmeldefristen keine Festivals werden.
# Eingebunden von tools/festivals-pruefen.ps1, getestet in tests/festivals.test.ps1.

$script:Monate = @{}
$nr = 0
foreach ($namen in 'januar jan january', 'februar feb february', 'märz mär mrz march mar', 'april apr', 'mai may', 'juni jun june', 'juli jul july', 'august aug', 'september sept sep', 'oktober okt october oct', 'november nov', 'dezember dez december dec') {
  $nr++
  foreach ($n in $namen -split ' ') { $script:Monate[$n] = $nr }
}
$monat = '(?:' + (($script:Monate.Keys | Sort-Object Length -Descending) -join '|') + ')(?!\p{L})'
$bis = '(?:–|—|-|bis(?:\s+zum)?|und|&|\+|to|until)'
$tagName = '(?:\p{L}{2,10}\.?,?\s+)?'
$script:MusterTagZuerst = "(?i)(?<!\d)(?<t1>\d{1,2})\.?\s*(?:(?<m1>$monat|\d{1,2}(?=\s*\.))\.?\s*)?(?<j1>20\d\d)?\s*$bis\s*$tagName(?<t2>\d{1,2})\.?\s*(?<m2>$monat|\d{1,2}(?=\s*\.))\.?\s*(?<j2>20\d\d)(?!\d)"
$script:MusterMonatZuerst = "(?i)(?<!\p{L})(?<m1>$monat)\.?\s+(?<t1>\d{1,2})\s*$bis\s*(?:(?<m2>$monat)\.?\s+)?(?<t2>\d{1,2}),?\s+(?<j2>20\d\d)(?!\d)"

function Get-MonatNummer([string]$Text) {
  if ($Text -match '^\d+$') { return [int]$Text }
  return $script:Monate[$Text.ToLowerInvariant()]
}

function Get-FestivalZeitraeume([string]$Text) {
  $gesehen = @{}
  foreach ($muster in $script:MusterTagZuerst, $script:MusterMonatZuerst) {
    foreach ($m in [regex]::Matches($Text, $muster)) {
      $g = $m.Groups
      $j2 = [int]$g['j2'].Value
      $m1 = if ($g['m1'].Success) { Get-MonatNummer $g['m1'].Value } else { Get-MonatNummer $g['m2'].Value }
      $m2 = if ($g['m2'].Success) { Get-MonatNummer $g['m2'].Value } else { $m1 }
      try {
        # Ohne eigenes Jahr beginnt der Zeitraum im Vorjahr, wenn der Anfangsmonat spaeter liegt (28.12. bis 3.1.2027)
        $j1 = if ($g['j1'].Success) { [int]$g['j1'].Value } elseif ($m1 -gt $m2) { $j2 - 1 } else { $j2 }
        $von = New-Object DateTime $j1, $m1, ([int]$g['t1'].Value)
        $ende = New-Object DateTime $j2, $m2, ([int]$g['t2'].Value)
      } catch { continue }   # kein gueltiges Datum, z. B. Teil einer Telefonnummer
      $tage = ($ende - $von).TotalDays
      if ($tage -lt 1 -or $tage -gt 45) { continue }
      $k = $von.ToString('yyyy-MM-dd') + '|' + $ende.ToString('yyyy-MM-dd')
      if ($gesehen.ContainsKey($k)) { continue }
      $gesehen[$k] = $true
      $a = [Math]::Max(0, $m.Index - 90)
      $e = [Math]::Min($Text.Length, $m.Index + $m.Length + 60)
      [pscustomobject]@{ von = $von.ToString('yyyy-MM-dd'); bis = $ende.ToString('yyyy-MM-dd'); text = $Text.Substring($a, $e - $a).Trim() }
    }
  }
}
