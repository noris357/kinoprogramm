# Sucht auf den Festivalseiten aller Regionen nach Terminen, die im Festivalkalender fehlen oder dort anders stehen.
# Schreibt daten/festival-pruefliste.json. Der Kalender (festivals.json) wird nie automatisch geaendert.
# Bewusst eine Datei und kein GitHub-Issue: Issues und Kommentare loesen Mails aus.
# Seiten: Uebersichten und Festivalseiten aus daten/festival-quellen.json und alle Links aus den festivals.json. Gesperrte Seiten werden uebersprungen.
# "seit" ist der Tag, an dem ein Fund zum ersten Mal auf der Liste stand.

. "$PSScriptRoot/gemeinsam.ps1"
. "$PSScriptRoot/festival-termine.ps1"
$daten = (Resolve-Path "$PSScriptRoot/../daten").Path
$ziel = "$daten/festival-pruefliste.json"
$heute = Get-Heute
$tag = $heute.ToString('yyyy-MM-dd')
$grenze = $heute.AddMonths(18).ToString('yyyy-MM-dd')
$quellen = Get-Content "$daten/festival-quellen.json" -Raw -Encoding UTF8 | ConvertFrom-Json
$erledigt = @($quellen.erledigt)

$alt = @{}
if (Test-Path $ziel) { foreach ($f in (Get-Content $ziel -Raw -Encoding UTF8 | ConvertFrom-Json).funde) { $alt[$f.schluessel] = $f } }

$funde = New-Object System.Collections.Generic.List[object]
$fehler = New-Object System.Collections.Generic.List[object]
$ohneTermin = New-Object System.Collections.Generic.List[string]
$texte = @{}
foreach ($r in Get-Regionen) {
  $datei = Join-Path $r.pfad 'festivals.json'
  $kalender = @()
  if (Test-Path $datei) { $kalender = @((Get-Content $datei -Raw -Encoding UTF8 | ConvertFrom-Json).festivals) }
  $bekannt = @{}
  foreach ($k in $kalender) { if ($k.von) { $bekannt["$(ConvertTo-IsoTag $k.von)|$(ConvertTo-IsoTag $k.bis)"] = $true } }
  $uebersichten = @($quellen.uebersichten.($r.id))
  $seiten = @(@($uebersichten) + @($quellen.festivalseiten.($r.id)) + @($kalender | ForEach-Object { $_.link }) | Where-Object { $_ } | Select-Object -Unique)
  $gemeldet = @{}
  foreach ($url in $seiten) {
    if (-not $texte.ContainsKey($url)) {
      try {
        $html = [regex]::Replace((Get-Seite $url), '(?is)<(script|style|noscript)\b.*?</\1>', ' ')
        $texte[$url] = ConvertFrom-Html $html
      } catch {
        $texte[$url] = $null
        $fehler.Add([ordered]@{ seite = $url; grund = $_.Exception.Message })
      }
    }
    if ($null -eq $texte[$url]) {
      # Seite nicht lesbar: fruehere Funde behalten, damit sie nicht verschwinden und spaeter als neu gelten
      foreach ($f in $alt.Values) {
        if ($f.region -eq $r.id -and $f.seite -eq $url -and (ConvertTo-IsoTag $f.bis) -ge $tag -and $erledigt -notcontains $f.schluessel -and
          -not $bekannt.ContainsKey("$(ConvertTo-IsoTag $f.von)|$(ConvertTo-IsoTag $f.bis)")) { $funde.Add($f) }
      }
      continue
    }
    $termine = @(Get-FestivalZeitraeume $texte[$url])
    if (-not $termine.Count) { $ohneTermin.Add($url) }
    $uebersicht = $uebersichten -contains $url
    $namen = @($kalender | Where-Object { $_.link -eq $url } | ForEach-Object { $_.name } | Select-Object -Unique)
    foreach ($t in $termine) {
      if ($t.bis -lt $tag -or $t.von -gt $grenze) { continue }
      if ($bekannt.ContainsKey("$($t.von)|$($t.bis)")) { continue }
      # Hinweis von berlin.de auf jeder Seite, kein Festival
      if ($t.text -match 'Wochenend-Tipps') { continue }
      # Uebersichten nennen auch Theater und Musik: nur Termine mit Filmbezug im Umfeld
      if ($uebersicht -and $t.text -notmatch '(?i)film|kino|cinema|movie') { continue }
      $schluessel = "$($r.id)|$($t.von)|$($t.bis)"
      if ($erledigt -contains $schluessel -or $gemeldet.ContainsKey($schluessel)) { continue }
      $gemeldet[$schluessel] = $true
      $funde.Add([ordered]@{
        schluessel = $schluessel; region = $r.id; von = $t.von; bis = $t.bis
        festival = $(if ($uebersicht) { $null } else { $namen -join ', ' })
        seite = $url; text = $t.text
        seit = $(if ($alt.ContainsKey($schluessel)) { ConvertTo-IsoTag $alt[$schluessel].seit } else { $tag })
      })
    }
  }
}
# Ein behaltener Fund kann zugleich auf einer anderen Seite stehen
$liste = @($funde | Group-Object { $_.schluessel } | ForEach-Object { $_.Group[0] } | Sort-Object { $_.region }, { $_.von })
$ausgabe = [ordered]@{
  hinweis = 'Zeitraeume auf Festivalseiten, die nicht im Festivalkalender stehen, erzeugt von tools/festivals-pruefen.ps1, nicht von Hand bearbeiten. Vor dem Eintragen auf der Seite pruefen.'
  geprueft = $tag
  funde = $liste
  nichtLesbar = $fehler.ToArray()
  ohneTermin = @($ohneTermin | Select-Object -Unique)
}
[IO.File]::WriteAllText($ziel, ($ausgabe | ConvertTo-Json -Depth 5), (New-Object Text.UTF8Encoding $false))
"Festivals: $($texte.Count) Seiten, $($fehler.Count) nicht lesbar, $(@($ohneTermin | Select-Object -Unique).Count) ohne Zeitraum, $($liste.Count) Funde, davon $(@($liste | Where-Object { "$(ConvertTo-IsoTag $_.seit)" -eq $tag }).Count) neu"
foreach ($f in $liste) { "  [$($f.region)] $($f.von) bis $($f.bis) $($f.festival) $($f.seite)`n      $($f.text)" }
foreach ($f in $fehler) { "  Nicht lesbar: $($f.seite) ($($f.grund))" }
foreach ($u in ($ohneTermin | Select-Object -Unique)) { "  Ohne Zeitraum: $u" }
