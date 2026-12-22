# Alle Ausleser der Region Muenchen, genutzt von aktualisieren.ps1 -Region muenchen (siehe daten/regionen.json).
# Nicht angebunden: Filmtheater Sendlinger Tor (seit 15.1.2025 geschlossen), Open-Air-Kinos (nur im Sommer),
# Kino im Einstein (keine Quelle), Autokino Aschheim und Filmeck Graefelfing (Umland).

function Get-MuenchenProgramme {
  Get-CineamoProgramme muenchen      # CinemaxX, Astor (2), Theatiner, Museum-Lichtspiele, Isabella, Cadillac, Rex, Solln,
                                     # Arena, Monopol, Neues Maxim, Leopold
  Get-KinopolisProgramme muenchen    # Mathaeser und Gloria Palast
  Get-CineamoWebsites                # Neues Rottmann, Cincinnati
  Get-CinemaMuenchenProgramm
  Get-CityKinosProgramm
  Get-CriticProgramme muenchen       # Royal, Rio und ABC ueber critic.de
  Get-WerkstattkinoProgramm
  Get-Forum2Programm
  Get-TuFilmProgramm
  Get-ArtechockProgramme             # Filmmuseum und Projektor im Gasteig HP8, nur laufende Kinowoche
}
