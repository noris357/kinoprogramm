# Ausleser fuer die eigene Seite des KommKino Nuernberg (Joomla mit iCagenda).
# Der Monatskalender verlinkt jede Vorstellung als /spielzeiten/<id>-<name>/<JJJJ-MM-TT-HH-MM>.
# Er zeigt einen Monat, gelesen werden der laufende und der naechste (?iccaldate=JJJJ-M-1). Spaetere Termine kommen ueber
# die Filmhaus-Seite (filmhaus.ps1). Die nennt Filmwochenenden nur als eine Veranstaltung, hier stehen die Filme einzeln.

function Get-KommKinoProgramm {
  $erg = New-KinoErgebnis 'KommKino Nürnberg' 'https://www.kommkino.de/spielzeiten'
  try {
    $heute = Get-Heute
    $naechster = (New-Object DateTime $heute.Year, $heute.Month, 1).AddMonths(1)
    $html = Get-Seite $erg.Url
    # Klappt der naechste Monat nicht, bleibt es beim laufenden
    $mitNaechstem = $false
    try { $html += Get-Seite ('{0}?iccaldate={1}-{2}-1' -f $erg.Url, $naechster.Year, $naechster.Month); $mitNaechstem = $true } catch { }
    # Vergangene Tage verlinken auf /component/icagenda/..., kommende auf /spielzeiten/...
    # Der Treffer darf nicht ueber den naechsten Link hinausreichen, sonst bekommt ein Film das Datum eines anderen Links
    # Der Link fuehrt direkt zur Vorstellung (Seite mit Film, Uhrzeit und Reservierung)
    $termine = [regex]::Matches($html, '(?s)<a href="(/(?:spielzeiten|component/icagenda)/\d+-[^/"]+/(\d{4}-\d\d-\d\d)-\d\d-\d\d)">(?:(?!<a\s).)*?titletip">\s*(.*?)\s*</div>') |
      ForEach-Object { [pscustomobject]@{ Titel = ConvertFrom-Html $_.Groups[3].Value; Datum = $_.Groups[2].Value; Link = 'https://www.kommkino.de' + $_.Groups[1].Value } } |
      Sort-Object Titel, Datum -Unique
    if (-not $termine) { throw 'Keine Vorstellungen gefunden. Hat sich der Aufbau der Seite geaendert?' }
    $termine | ForEach-Object { $erg.Termine.Add($_) }
    $erg.Von = $heute.ToString('yyyy-MM-dd')
    # Der Kalender deckt jeweils den ganzen Monat ab. Der naechste zaehlt nur, wenn dort schon Termine stehen
    $ende = if ($mitNaechstem -and @($termine | Where-Object { $_.Datum -ge $naechster.ToString('yyyy-MM-dd') }).Count) { $naechster.AddMonths(1) } else { $naechster }
    $erg.Bis = $ende.AddDays(-1).ToString('yyyy-MM-dd')
    $erg.Ok = $true
  } catch { $erg.Fehler = $_.Exception.Message }
  $erg
}
