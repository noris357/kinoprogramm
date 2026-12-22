# Ausleser fuer artechock.de, das Muenchner Filmmagazin (robots.txt erlaubt den Abruf).
# Fuer Spielorte ohne andere lesbare Quelle: Filmmuseum (Tickets nur ueber eine gesperrte Seite) und Projektor im Gasteig HP8.
# Die Kinoseite /film/muenchen/<name>.htm zeigt die Kinowoche (Do bis Mi) aus <h3>Kinoprogramm München: Do. 17.12.2026 – Mi. 23.12.2026</h3>.
# Je Film eine Tabellenzeile: Titel in <span class="link">, daneben die Tage als Text ("tgl. außer Do./So. 16:50; Do. 16:15").
# Jahr, Regie und Land stehen auf der verlinkten Filmseite, wichtig fuer alte Filme im Filmmuseum.

$script:ArtechockKinos = [ordered]@{ 'filmmuseum' = 'Filmmuseum München'; 'gasteig_hp' = 'Projektor im Gasteig HP8' }
$script:ArtechockFilme = @{}   # Filmseite -> Jahr, Regie, Land, einmal je Lauf abrufen

# Seite in Windows-1252 mit weichen Trennzeichen (Silbentrennung), beides hier aufgeloest
function Get-ArtechockSeite([string]$Url) {
  $bytes = [Text.Encoding]::GetEncoding(28591).GetBytes((Get-SeiteLatin1 $Url))
  return [Text.Encoding]::GetEncoding(1252).GetString($bytes).Replace([string][char]0xAD, '') -replace '&shy;', ''
}

# Wochentage eines Spielzeitentextes als Liste, z. B. "tgl. außer Do." -> Mo, Di, Mi, Fr, Sa, So
function ConvertFrom-Spieltage([string]$Text) {
  $alle = 'Do', 'Fr', 'Sa', 'So', 'Mo', 'Di', 'Mi'   # Reihenfolge der Kinowoche
  # Klammern enthalten Gaeste, Saele oder Ausnahmen einzelner Uhrzeiten ("18:30 (außer Fr./Mo.)")
  $t = [regex]::Replace($Text, '\([^)]*\)', ' ')
  $tag = '(?:Mo|Di|Mi|Do|Fr|Sa|So)\b\.?'
  $gruppe = "$tag(?:\s*[/,–-]\s*$tag)*"
  $gefunden = @{}
  $lies = {
    param([string]$G)
    $liste = @{}
    foreach ($teil in $G -split '\s*[/,]\s*') {
      $n = @([regex]::Matches($teil, 'Mo|Di|Mi|Do|Fr|Sa|So') | ForEach-Object { $_.Value })
      if ($n.Count -eq 2) {
        $i = $alle.IndexOf($n[0]); $liste[$alle[$i]] = $true
        while ($alle[$i] -ne $n[1]) { $i = ($i + 1) % 7; $liste[$alle[$i]] = $true }
      } else { foreach ($x in $n) { $liste[$x] = $true } }
    }
    $liste
  }
  foreach ($m in [regex]::Matches($t, "\b(tgl)\b\.?(?:\s*außer\s*($gruppe))?|\b($gruppe)")) {
    if ($m.Groups[1].Success) {
      $ohne = if ($m.Groups[2].Success) { & $lies $m.Groups[2].Value } else { @{} }
      foreach ($x in $alle) { if (-not $ohne.ContainsKey($x)) { $gefunden[$x] = $true } }
    } else { foreach ($x in (& $lies $m.Groups[3].Value).Keys) { $gefunden[$x] = $true } }
  }
  return @($alle | Where-Object { $gefunden.ContainsKey($_) })
}

function Get-ArtechockFilm([string]$Url) {
  if (-not $script:ArtechockFilme.ContainsKey($Url)) {
    $info = @{ Jahr = $null; Regie = $null; Land = $null }
    try {
      $html = Get-ArtechockSeite $Url
      $k = [regex]::Match($html, '(?s)<b class="LandJahr">\s*([^<]*?)\s*<span[^>]*itemprop="dateCreated"[^>]*>(\d{4})')
      if ($k.Success) { $info.Land = [System.Net.WebUtility]::HtmlDecode($k.Groups[1].Value); $info.Jahr = $k.Groups[2].Value }
      $regie = @([regex]::Matches($html, '(?s)itemprop="director".*?<span itemprop="name">([^<]+)</span>') | ForEach-Object { [System.Net.WebUtility]::HtmlDecode($_.Groups[1].Value) })
      $info.Regie = $regie -join ', '
    } catch { }
    $script:ArtechockFilme[$Url] = $info
  }
  return $script:ArtechockFilme[$Url]
}

function Get-ArtechockProgramme {
  foreach ($name in $script:ArtechockKinos.Keys) {
    $url = "https://www.artechock.de/film/muenchen/$name.htm"
    $erg = New-KinoErgebnis $script:ArtechockKinos[$name] $url
    $einmal = @{}
    try {
      $html = Get-ArtechockSeite $url
      $w = [regex]::Match((ConvertFrom-Html $html), 'Kinoprogramm München:\s*Do\.\s*(\d\d)\.(\d\d)\.(\d{4})')
      if (-not $w.Success) { throw 'Keine Kinowoche gefunden' }
      $donnerstag = New-Object DateTime ([int]$w.Groups[3].Value), ([int]$w.Groups[2].Value), ([int]$w.Groups[1].Value)
      $heute = (Get-Heute).ToString('yyyy-MM-dd')
      foreach ($z in [regex]::Matches($html, '(?s)<td class="left b">\s*<a href="([^"]+)">.*?<span class="link">([^<]+)</span>.*?<td class="right c">(.*?)</td>')) {
        # "Das Appartement (The Apartment)": Originaltitel in Klammern weglassen
        $titel = [System.Net.WebUtility]::HtmlDecode($z.Groups[2].Value) -replace '^(.+?)\s+\([^)]*\)\s*$', '$1'
        $zeiten = ConvertFrom-Html (($z.Groups[3].Value -split '<br')[0])
        $daten = @(foreach ($x in ConvertFrom-Spieltage $zeiten) {
          $donnerstag.AddDays([array]::IndexOf(@('Do', 'Fr', 'Sa', 'So', 'Mo', 'Di', 'Mi'), $x)).ToString('yyyy-MM-dd')
        }) | Where-Object { $_ -ge $heute }
        if (-not $daten) { continue }
        $film = Get-ArtechockFilm $z.Groups[1].Value
        foreach ($d in $daten) { Add-Termin $erg $einmal $titel $d @{ Jahr = $film.Jahr; Regie = $film.Regie; Land = $film.Land; Link = $url } }
      }
      # Beide Orte haben Wochen oder Tage ohne Vorstellung. Dann ist die Seite gelesen, nur leer.
      $erg = Complete-KinoErgebnis $erg
      if (-not $erg.Ok) { $erg.Ok = $true; $erg.Fehler = $null }
      $mittwoch = $donnerstag.AddDays(6).ToString('yyyy-MM-dd')
      if ($mittwoch -ge $heute) { $erg.Bis = $mittwoch }
      $erg
    } catch { $erg.Fehler = $_.Exception.Message; $erg }
  }
}
