# Tourakel Navi für iPad und iPhone

Navigation für Wohnmobil und Gespann. Tourakel Navi rechnet Routen mit den Maßen deines Fahrzeugs und fährt mit einem Reisepaket auch ohne Netz.

Die App ist das Gegenstück zu [Tourakel](https://github.com/richy-0815/tourakel): Dort planst du die Reise im Browser, Tourakel Navi fährt sie ab. **Ohne einen eigenen Tourakel-Server zeigt die App nur die Karte.** Einen öffentlichen Server gibt es nicht, und im App Store ist die App auch nicht: Du baust sie selbst mit Xcode.

| Repository | Inhalt |
|---|---|
| [tourakel](https://github.com/richy-0815/tourakel) | Server und Weboberfläche |
| [tourakel-navi](https://github.com/richy-0815/tourakel-navi) | App für Android |
| [tourakel-navi-ios](https://github.com/richy-0815/tourakel-navi-ios) | diese App |

## Was die App kann

- Routen nach Höhe, Breite, Länge, Gewicht und Achslast, mit oder ohne Anhänger
- Autobahn, Maut und Fähren meiden, Autobahn auch je Abschnitt einer Reise
- Gespeicherte Reisen aus Tourakel fahren, Etappe für Etappe
- Tankstellen mit Preisen und Stellplätze entlang der Route, mit Bewertungen
- Reisepakete: Karte, Straßennetz und Orte einer Reise auf dem Gerät, Navigation ohne Netz
- Deutsche Sprachansagen, Nachtmodus, Simulation zum Ausprobieren

Noch nicht dabei, anders als bei Android: Warnungen vor Engstellen während der Fahrt, Tempo-Hinweise für Gespanne, Umweltzonen, Läden, Wetter und Verkehr. Die Oberfläche gibt es nur auf Deutsch.

## Was du brauchst

- einen Mac mit Xcode 26 oder neuer
- eine Apple-ID, die kostenlose reicht
- ein iPad oder iPhone mit iOS/iPadOS 16.4 oder neuer
- einen laufenden Tourakel-Server, siehe unten

## Server vorbereiten

Die Anleitung [Routing einrichten](https://github.com/richy-0815/tourakel/blob/main/ROUTING.md) in Tourakel führt Schritt für Schritt durch Routing-Daten, Container, Login und HTTPS. Für Tourakel Navi kommt es auf diese Punkte an:

1. **HTTPS mit gültigem Zertifikat.** Die App nimmt keine `http://`-Adressen an, weil das Passwort bei jeder Anfrage mitgeht. Ein selbst signiertes Zertifikat reicht nicht.
2. **Betrieb als Tourakel**, also mit der Umgebungsvariable `RA_APP=tourakel`.
3. **Routing-Daten für dein Gebiet.** Sie sind auch die Grundlage für Reisepakete.
4. **Ein Login** für die App.

Funktioniert die Routenplanung im Browser mit diesem Login, funktioniert sie auch in der App.

## Bauen und testen

    git clone https://github.com/richy-0815/tourakel-navi-ios.git
    cd tourakel-navi-ios
    ./build.sh

`build.sh` baut die App für den Simulator und führt die Tests aus. Beim ersten Mal lädt Xcode die Bibliotheken, das dauert ein paar Minuten. Meldet Xcode fehlende Simulatoren, hilft `xcodebuild -downloadPlatform iOS`.

Zum Entwickeln öffnest du `TourakelNavi/TourakelNavi.xcodeproj`, wählst oben einen Simulator und startest mit ▶︎. Den Standort setzt du im Simulator unter *Features → Location*.

### Server-Adresse vorgeben

Die Adresse trägst du in der App ein. Baust du die App für mehrere Leute, kannst du sie in `TourakelNavi/Info.plist` unter `TourakelServer` vorgeben. Jeder kann sie in den Einstellungen wieder ändern.

## Aufs eigene Gerät

1. **Eigene Kennung:** In Xcode das Ziel „TourakelNavi“ öffnen und unter *Signing & Capabilities* den *Bundle Identifier* ändern, zum Beispiel in `org.example.tourakelnavi`. Mit der voreingestellten Kennung kannst du nicht signieren.
2. **Konto:** Unter *Xcode → Settings → Accounts* die Apple-ID hinzufügen und danach beim Ziel als *Team* auswählen.
3. **Gerät:** per Kabel anschließen und „Diesem Computer vertrauen“ bestätigen. Unter *Einstellungen → Datenschutz & Sicherheit* den Entwicklermodus einschalten. Das Gerät startet dabei neu.
4. **Starten:** Gerät als Ziel wählen, ▶︎ drücken.
5. **Beim ersten Mal** lehnt das Gerät den Start ab. Unter *Einstellungen → Allgemein → VPN & Geräteverwaltung* der Entwickler-App vertrauen und Tourakel Navi antippen.

Mit einer kostenlosen Apple-ID läuft die Signatur nach 7 Tagen ab. Installiere die App dann einfach neu, die Einstellungen bleiben erhalten. Mit einem bezahlten Entwicklerkonto hält sie ein Jahr.

Ist alles einmal eingerichtet, geht es auch ohne Xcode-Fenster:

    ./install.sh "Name des Geräts" TEAM-ID

Die Team-ID hat zehn Zeichen und steht in den *Build Settings* des Ziels unter *Development Team*.

## Einrichten

1. Beim ersten Start öffnen sich die Einstellungen.
2. Server-Adresse, Benutzer und Passwort eintragen. Das Passwort liegt im Schlüsselbund.
3. Maße und Gewichte deines Fahrzeugs eintragen. Die Vorgaben sind nur Beispielwerte.
4. Standort erlauben.

**Reise mitnehmen:** in Tourakel eine Reise planen, „Ans Navi schicken“ wählen und das Paket in der App unter „Meine Reisen“ laden. Pakete für lange Reisen sind mehrere Gigabyte groß.

## Wenn etwas nicht geht

| Anzeige | Ursache |
|---|---|
| „Bitte eine Adresse mit https eintragen“ | Adresse beginnt mit `http://` oder enthält Tippfehler |
| „Login fehlt oder falsch“ | Benutzer oder Passwort falsch, oder der Login ist nicht für Tourakel freigeschaltet |
| Server nicht erreichbar | Adresse in Safari auf dem Gerät öffnen |
| „Keine Route gefunden“ | Start oder Ziel liegen außerhalb der Valhalla-Kacheln, oder das Fahrzeug passt nirgends durch |
| „… noch kein fertiges Paket“ | Der Server baut noch, oder `VALHALLA_TAR` fehlt |

## Aufbau des Codes

| Pfad | Inhalt |
|---|---|
| `TourakelNavi/TourakelNavi/` | App: Oberfläche (SwiftUI), Navigation, Zugriff auf den Server |
| `TourakelNaviKit/` | reine Logik ohne Oberfläche, mit Tests: Reisepakete, Routenwahl, Fahrzeugprofil, Server-Adresse |

## Datenschutz

Standort, Ziele und Fahrzeugdaten gehen an den Server, den du einträgst. Die Kartenkacheln kommen ohne Reisepaket direkt von [OpenFreeMap](https://openfreemap.org).

## Haftung

Tourakel Navi ist ein Hobbyprojekt. Kartendaten sind unvollständig und können falsch sein. Es gelten immer die Schilder vor Ort, und du bist selbst dafür verantwortlich, ob dein Fahrzeug irgendwo durchpasst.

## Lizenz

Copyright © 2026 Richard Petrick

GNU Affero General Public License v3.0 ([`LICENSE`](LICENSE), SPDX `AGPL-3.0-only`). Fremde Bestandteile behalten ihre eigene Lizenz, siehe [`THIRD-PARTY.md`](THIRD-PARTY.md).
