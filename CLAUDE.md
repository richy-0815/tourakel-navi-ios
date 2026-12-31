# CLAUDE.md – Tourakel Navi für iPad und iPhone

Hinweise für Claude Code in diesem Repository. Bedienung und Einrichtung stehen in der `README.md`.

## Überblick

- SwiftUI, Mindestversion iOS/iPadOS 16.4. Neuere Schnittstellen nur mit `#available` und Ersatz.
- Navigation mit Ferrostar, Karte mit MapLibre und OpenFreeMap, Routing ohne Netz mit valhalla-mobile.
- Server ist Tourakel (`richy-0815/tourakel`). Vorbild für Funktionen ist die Android-App (`richy-0815/tourakel-navi`): dort die Logik nachlesen und übertragen.
- Oberfläche und Ansagen sind deutsch, Einheiten metrisch.

## Bauen und Testen

    ./build.sh
    cd TourakelNaviKit && swift test

- `build.sh` baut für den Simulator und führt die Tests aus. Vor jedem Commit muss es ohne Fehler durchlaufen.
- Reine Logik gehört nach `TourakelNaviKit`, dort ist sie ohne Gerät testbar.

## Architektur

- `AppSettings.server` liefert die eingestellte Adresse und wird bei jeder Anfrage frisch gelesen. Nicht zwischenspeichern.
- Anfragen an den Server über `Api.request` bauen, damit der Login mitgeht. An andere Hosts darf er nie gehen.
- Das Passwort liegt nur im Schlüsselbund, nie in `UserDefaults`.
- `RouteSwitch` entscheidet: Liegt der Standort im aktiven Reisepaket, rechnet das Gerät, sonst der Server.
- Reisepakete werden vor dem Aktivieren per SHA-256 geprüft.

## Regeln

- Jede Änderung ist eine neue Version: `MARKETING_VERSION` und `CURRENT_PROJECT_VERSION` in `project.pbxproj`, jeweils in beiden Konfigurationen.
- Nur HTTPS zum Server. Keine Zugangsdaten, Team-IDs oder eigenen Server-Adressen in Dateien oder Commits.
- Externe Datenquellen nur ohne Konto und ohne API-Schlüssel.
- Keine Kommentare im Code. Ausnahme ist die Pflichtzeile `swift-tools-version` in `Package.swift`.
- Beispieldaten in Tests frei erfinden, keine echten Adressen, Reisen oder Personen.
