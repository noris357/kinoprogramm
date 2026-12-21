# Eigener Score aus mehreren Filmwertungen. Wird von build-data.ps1 und score-verlauf.ps1 eingebunden.
# Je Quelle (0-100): 1. wenige Stimmen zum Durchschnitt der Quelle ziehen (Daempfung),
# 2. auf Abstand vom Mittelwert umrechnen (z-Wert), damit z. B. ein Tomatometer von 95 % nicht automatisch
#    mehr zaehlt als ein IMDb-Wert von 7,5, 3. gewichtet mitteln, 4. zurueck auf eine Skala von 0 bis 100,
# 5. nach oben auf den hoechsten Einzelwert des Films begrenzen.

function Get-ScoreEinstellungen([string]$Datei) {
  $e = @{ gewichte = @{}; daempfung = @{}; umverteilung = 1.0; mindestStreuung = 1.0 }
  if (Test-Path $Datei) {
    $sg = Get-Content $Datei -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($null -ne $sg.umverteilung) { $e.umverteilung = [double]$sg.umverteilung }
    if ($null -ne $sg.mindeststreuung) { $e.mindestStreuung = [double]$sg.mindeststreuung }
    foreach ($p in $sg.gewichte.PSObject.Properties) { $e.gewichte[$p.Name] = [double]$p.Value }
    foreach ($p in $sg.daempfung.PSObject.Properties) { $e.daempfung[$p.Name] = [double]$p.Value }
  }
  $e
}

# Rohwerte eines Films je Quelle: @{ quelle = @{ wert; stimmen } }
function Get-Quellwerte($Info, $Mdb, $Einstellungen) {
  $q = @{}
  $m = $Mdb[[string]$Info.tmdb]
  if ($m -and $m.quellen) {
    foreach ($p in $m.quellen.PSObject.Properties) {
      if (-not $Einstellungen.gewichte.ContainsKey($p.Name)) { continue }
      $wert = [double]$p.Value.wert
      # Absicherung: Werte ausserhalb von 0-100 (z. B. doppelt umgerechnet) nicht verwenden
      if ($wert -le 0 -or $wert -gt 100) { continue }
      $q[$p.Name] = @{ wert = $wert; stimmen = $(if ($p.Value.stimmen) { [double]$p.Value.stimmen } else { $null }) }
    }
  }
  # TMDB-Wertung aus filminfos.json, falls MDBList sie nicht liefert
  if (-not $q.ContainsKey('tmdb') -and $Info.bewertung) {
    $q['tmdb'] = @{ wert = 10 * [double](([string]$Info.bewertung).Replace(',', '.')); stimmen = $(if ($Info.stimmen) { [double]$Info.stimmen } else { $null }) }
  }
  $q
}

# Rohwerte aller Filme, je TMDB-ID einmal
function Get-ScoreBezug($Infos, $Mdb, $Einstellungen) {
  $bezug = @{}
  foreach ($i in $Infos) {
    if (-not $i -or $i.nichtGefunden -or -not $i.tmdb -or $bezug.ContainsKey([string]$i.tmdb)) { continue }
    $q = Get-Quellwerte $i $Mdb $Einstellungen
    if ($q.Count) { $bezug[[string]$i.tmdb] = $q }
  }
  $bezug
}

# Scores (ungerundet) der Filme in $FilmeRoh, Mittelwert und Streuung aus der Bezugsgruppe $BezugRoh
function Get-Scores($FilmeRoh, $BezugRoh, $Einstellungen) {
  $gewichte = $Einstellungen.gewichte
  $statistik = @{}
  foreach ($quellName in $gewichte.Keys) {
    $werte = @($BezugRoh.Values | Where-Object { $_.ContainsKey($quellName) } | ForEach-Object { $_[$quellName].wert })
    if ($werte.Count -lt 10) { continue }   # zu wenige Filme fuer eine verlaessliche Verteilung
    $mittel = ($werte | Measure-Object -Average).Average
    # Daempfung: (Stimmen * Wert + k * Mittel) / (Stimmen + k), fuer die Bezugsgruppe und die Filme der Region
    $k = $Einstellungen.daempfung[$quellName]
    foreach ($film in @($BezugRoh.Values) + @($FilmeRoh.Values)) {
      if (-not $film.ContainsKey($quellName)) { continue }
      $e = $film[$quellName]
      $e.angepasst = if ($k -and $null -ne $e.stimmen) { ($e.stimmen * $e.wert + $k * $mittel) / ($e.stimmen + $k) } else { $e.wert }
    }
    $angepasst = @($BezugRoh.Values | Where-Object { $_.ContainsKey($quellName) } | ForEach-Object { $_[$quellName].angepasst })
    $m2 = ($angepasst | Measure-Object -Average).Average
    $sd = [math]::Sqrt((($angepasst | ForEach-Object { ($_ - $m2) * ($_ - $m2) } | Measure-Object -Sum).Sum) / [math]::Max(1, $angepasst.Count - 1))
    # Mindeststreuung: bei eng streuenden Quellen wuerden kleine Unterschiede sonst zu grossen z-Werten
    if ($sd -lt $Einstellungen.mindestStreuung) { $sd = $Einstellungen.mindestStreuung }
    $statistik[$quellName] = @{ mittel = $m2; sd = $sd }
  }
  # Bezugsskala: gewichtetes Mittel der Quellen, damit der Score wie eine gewohnte 0-100-Wertung aussieht
  $summeG = ($statistik.Keys | ForEach-Object { $gewichte[$_] } | Measure-Object -Sum).Sum
  $bezugMittel = if ($summeG) { ($statistik.Keys | ForEach-Object { $gewichte[$_] * $statistik[$_].mittel } | Measure-Object -Sum).Sum / $summeG } else { 0 }
  $bezugSd = if ($summeG) { ($statistik.Keys | ForEach-Object { $gewichte[$_] * $statistik[$_].sd } | Measure-Object -Sum).Sum / $summeG } else { 0 }

  $ergebnis = @{}
  foreach ($id in $FilmeRoh.Keys) {
    $sz = 0.0; $sw = 0.0; $roh = @()
    foreach ($quellName in $statistik.Keys) {
      if (-not $FilmeRoh[$id].ContainsKey($quellName)) { continue }
      $z = ($FilmeRoh[$id][$quellName].angepasst - $statistik[$quellName].mittel) / $statistik[$quellName].sd
      $sz += $gewichte[$quellName] * $z; $sw += $gewichte[$quellName]; $roh += $FilmeRoh[$id][$quellName].angepasst
    }
    if ($sw -gt 0) {
      # Fehlende Quellen: nur der Anteil 'umverteilung' ihres Gewichts geht an die uebrigen, der Rest zaehlt wie ein Durchschnittswert (z = 0)
      $nenner = $sw + (1 - $Einstellungen.umverteilung) * ($summeG - $sw)
      $wert = $bezugMittel + $bezugSd * $sz / $nenner
      # Nie ueber dem hoechsten Einzelwert des Films (nach Daempfung, sonst wuerden Wertungen mit wenigen Stimmen den Score festlegen).
      # Bewusst keine Untergrenze: bei nur einer Quelle wuerde sie den Score auf deren Rohwert festlegen.
      $ergebnis[$id] = [math]::Min($wert, ($roh | Measure-Object -Maximum).Maximum)
    }
  }
  @{ werte = $ergebnis; statistik = $statistik }
}

# ---------- Kritik und Publikum ----------
# Zwei Teilwerte aus denselben Quellen und Gewichten wie der Score. Kritiken vergeben andere Skalen und streuen staerker als das Publikum.
# Deshalb werden beide Seiten ueber alle Filme mit genug Wertungen auf denselben Mittelwert und dieselbe Streuung gebracht:
# Gleiche Zahlen heissen, dass der Film bei beiden im Vergleich zu anderen Filmen gleich gut ankommt.
$script:kritikQuellen = @('metacritic', 'tomatoes')
$script:publikumQuellen = @('letterboxd', 'imdb', 'tmdb', 'popcorn', 'metacriticuser')
$script:minKritiken = 10       # so viele Kritiken und
$script:minStimmen = 200       # so viele Publikumsstimmen braucht ein Film mindestens

function Get-GruppenWert($Film, $Quellen, $Statistik, $Gewichte, [double]$MinStimmen) {
  $sz = 0.0; $sw = 0.0; $stimmen = 0.0
  foreach ($q in $Quellen) {
    if (-not $Film.ContainsKey($q) -or -not $Statistik.ContainsKey($q)) { continue }
    if ($Film[$q].stimmen) { $stimmen += $Film[$q].stimmen }
    $sz += $Gewichte[$q] * ($Film[$q].angepasst - $Statistik[$q].mittel) / $Statistik[$q].sd; $sw += $Gewichte[$q]
  }
  if ($sw -le 0 -or $stimmen -lt $MinStimmen) { return $null }
  $sz / $sw
}
function Get-Verteilung($Werte) {
  $m = ($Werte | Measure-Object -Average).Average
  $sd = [math]::Sqrt((($Werte | ForEach-Object { ($_ - $m) * ($_ - $m) } | Measure-Object -Sum).Sum) / [math]::Max(1, @($Werte).Count - 1))
  @{ mittel = $m; sd = $sd }
}
# Rueckgabe: ID -> @{ kritik; publikum } (ganze Zahlen). Vorher muss Get-Scores mit denselben Filmen gelaufen sein ('angepasst').
# $BezugWerte: Scores der Bezugsgruppe.
function Get-KritikPublikum($FilmeRoh, $BezugRoh, $Statistik, $BezugWerte, $Einstellungen) {
  $paar = {
    param($Film)
    $k = Get-GruppenWert $Film $script:kritikQuellen $Statistik $Einstellungen.gewichte $script:minKritiken
    $p = Get-GruppenWert $Film $script:publikumQuellen $Statistik $Einstellungen.gewichte $script:minStimmen
    if ($null -ne $k -and $null -ne $p) { @{ k = $k; p = $p } }
  }
  $basis = @{}
  foreach ($id in $BezugRoh.Keys) { $x = & $paar $BezugRoh[$id]; if ($x) { $basis[$id] = $x } }
  $aus = @{}
  if ($basis.Count -lt 20) { return $aus }
  $vk = Get-Verteilung @($basis.Values | ForEach-Object { $_.k })
  $vp = Get-Verteilung @($basis.Values | ForEach-Object { $_.p })
  $ziel = Get-Verteilung @($basis.Keys | ForEach-Object { $BezugWerte[$_] })
  $skala = { param($z, $v) [int][math]::Max(1, [math]::Min(99, [math]::Round($ziel.mittel + $ziel.sd * ($z - $v.mittel) / $v.sd))) }
  foreach ($id in $FilmeRoh.Keys) {
    $x = & $paar $FilmeRoh[$id]
    if ($x) { $aus[$id] = @{ kritik = (& $skala $x.k $vk); publikum = (& $skala $x.p $vp) } }
  }
  $aus
}

# ---------- Verlauf (daten/score-verlauf.json) ----------
# Im Speicher: @{ schnitt = Liste; filme = @{ TMDB-ID = Liste } }, Listeneintraege @{ tag; wert }
function ConvertTo-ScorePunkte($Liste) {
  $l = New-Object System.Collections.ArrayList
  foreach ($p in @($Liste)) { [void]$l.Add(@{ tag = (ConvertTo-IsoTag $p[0]); wert = [double]$p[1] }) }
  , $l
}
function Read-ScoreVerlauf([string]$Datei) {
  $v = @{ schnitt = (New-Object System.Collections.ArrayList); filme = @{} }
  if (Test-Path $Datei) {
    $j = Get-Content $Datei -Raw -Encoding UTF8 | ConvertFrom-Json
    $v.schnitt = ConvertTo-ScorePunkte $j.schnitt
    foreach ($p in $j.filme.PSObject.Properties) { $v.filme[$p.Name] = ConvertTo-ScorePunkte $p.Value }
  }
  $v
}
# Haengt eine Messung an. Fruehere Tage bleiben, nur der Eintrag von heute wird ersetzt. Rueckgabe: neuer Tag?
function Add-ScorePunkt($Ziel, [string]$Id, [string]$Tag, [double]$Wert, [string]$Heute) {
  $wertRund = [math]::Round([math]::Max(1.0, [math]::Min(99.4, $Wert)), 1)
  if (-not $Ziel.ContainsKey($Id)) { $Ziel[$Id] = New-Object System.Collections.ArrayList }
  $l = $Ziel[$Id]
  $letzter = if ($l.Count) { $l[$l.Count - 1] } else { $null }
  if (-not $letzter -or [string]::CompareOrdinal($letzter.tag, $Tag) -lt 0) { [void]$l.Add(@{ tag = $Tag; wert = $wertRund }); return $true }
  if ($letzter.tag -eq $Tag -and $Tag -eq $Heute) { $letzter.wert = $wertRund }
  return $false
}
# Eine Zeile je Film, damit Aenderungen im Repository lesbar bleiben
function Write-ScoreVerlauf([string]$Datei, $Verlauf) {
  $inv = [Globalization.CultureInfo]::InvariantCulture
  $zeile = { param($l) '[' + ((@($l) | ForEach-Object { '["' + $_.tag + '",' + $_.wert.ToString('0.#', $inv) + ']' }) -join ',') + ']' }
  $filmZeilen = $Verlauf.filme.Keys | Sort-Object { [int]$_ } | ForEach-Object { '"' + $_ + '":' + (& $zeile $Verlauf.filme[$_]) }
  $text = "{`n""schnitt"":" + (& $zeile $Verlauf.schnitt) + ",`n""filme"":{`n" + ($filmZeilen -join ",`n") + "`n}}`n"
  [IO.File]::WriteAllText($Datei, $text, (New-Object System.Text.UTF8Encoding $false))
}
