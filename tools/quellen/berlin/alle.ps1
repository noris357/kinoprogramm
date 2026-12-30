# Alle Ausleser der Region Berlin, genutzt von aktualisieren.ps1 -Region berlin (siehe daten/regionen.json).
# Nicht angebunden: Filmkunst 66 (Programm nur ueber kinoheld), Kino & Bar in der Koenigstadt (Wix-Seite),
# Astor Film Lounge (bis etwa Ende 2027 geschlossen).

function Get-BerlinProgramme {
  Get-IndiekinoProgramme             # 47 Programmkinos ueber indiekino.de, darunter alle Yorck-Haeuser
  Get-YorckProgramme                 # 14 Yorck-Kinos ueber yorck.de, ergaenzt Sondervorstellungen Wochen im Voraus
  Get-CineamoProgramme berlin        # Cineplex, CinemaxX, UCI, CineMotion, Colosseum, Astra, Spreehoefe, Thalia
  Get-CineStarBerlinProgramme        # Cubix, Tegel, Hellersdorf, Kulturbrauerei
  Get-PremiumkinoProgramme berlin    # Zoo Palast
}
