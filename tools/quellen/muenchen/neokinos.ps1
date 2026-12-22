# Ausleser fuer die Websites der NEO Kinos (Rio, Arena, Monopol, Neues Maxim) und von Leopold und ABC.
# Beide Seiten sind gleich aufgebaut und zeigen das ganze Programm aller Haeuser nach Filmen:
#   Block data-program-movie je Film, der Titel steht im ersten <span>
#   darin je Kino <div class="mb-2 text-lg">Kinoname</div>
#   darunter je Tag data-movie-playtimes-day-list-date mit "Heute", "Di., 22.12." oder "So., 03.01.27"
# robots.txt erlaubt den Abruf allgemein und sperrt nur Verwaltung und KI-Crawler.
# Das Lichtspielhaus Fuerstenfeldbruck steht auch auf der Seite der NEO Kinos, gehoert aber nicht zur Region.

$script:NeoSeiten = @(
  @{ Seite = 'https://neokinos.de/programm/gesamtprogramm'; Kinos = [ordered]@{
      'Rio Filmpalast' = 'Rio Filmpalast'; 'Arena Filmtheater' = 'Arena Filmtheater'
      'Monopol' = 'Monopol München'; 'Neues Maxim' = 'Neues Maxim' } }
  @{ Seite = 'https://leopold-abckinos.de/programm/programm'; Kinos = [ordered]@{
      'Leopold' = 'Leopold'; 'ABC' = 'ABC Kino München' } }
)

# "Heute", "Morgen", "Di., 22.12." oder "So., 03.01.27" als JJJJ-MM-TT, sonst leer
function ConvertFrom-TagText([string]$Text) {
  if ($Text -match '^\s*Heute') { return (Get-Heute).ToString('yyyy-MM-dd') }
  if ($Text -match '^\s*Morgen') { return (Get-Heute).AddDays(1).ToString('yyyy-MM-dd') }
  if ($Text -notmatch '(\d{1,2})\.\s?(\d{1,2})\.(?:(\d{2,4}))?') { return $null }
  $tag = [int]$Matches[1]; $monat = [int]$Matches[2]
  if (-not $Matches[3]) { return ConvertTo-IsoDatum $tag $monat }
  $jahr = [int]$Matches[3]; if ($jahr -lt 100) { $jahr += 2000 }
  return ConvertTo-IsoDatum $tag $monat $jahr
}

function Get-NeoProgramme {
  foreach ($s in $script:NeoSeiten) {
    $ergebnisse = [ordered]@{}; $einmal = @{}
    foreach ($name in $s.Kinos.Keys) { $ergebnisse[$name] = New-KinoErgebnis $s.Kinos[$name] $s.Seite; $einmal[$name] = @{} }
    try {
      $html = Get-Seite $s.Seite
      foreach ($film in [regex]::Split($html, '<div[^>]* data-program-movie=') | Select-Object -Skip 1) {
        $t = [regex]::Match($film, '<span[^>]*>([^<]+)</span>')
        if (-not $t.Success) { continue }
        $titel = [System.Net.WebUtility]::HtmlDecode($t.Groups[1].Value)
        foreach ($block in [regex]::Split($film, '<div class="mb-2 text-lg">') | Select-Object -Skip 1) {
          $kino = [System.Net.WebUtility]::HtmlDecode(($block -split '<')[0])
          # Gross- und Kleinschreibung wechselt auf den Seiten ("LEOPOLD KINO MÜNCHEN")
          $name = @($s.Kinos.Keys | Where-Object { $kino -match "^\s*$([regex]::Escape($_))\b" })[0]
          if (-not $name) { continue }
          foreach ($d in [regex]::Matches($block, 'data-movie-playtimes-day-list-date=[^>]*>([^<]+)<')) {
            Add-Termin $ergebnisse[$name] $einmal[$name] $titel (ConvertFrom-TagText $d.Groups[1].Value)
          }
        }
      }
    } catch { foreach ($e in $ergebnisse.Values) { $e.Fehler = $_.Exception.Message } }
    foreach ($e in $ergebnisse.Values) { Complete-KinoErgebnis $e }
  }
}
