# RCT Monitor

App für Android, Windows und Linux zur Überwachung einer RCT-Power- oder Huawei-Anlage im Heimnetz. **Solaranlage** zeigt die aktuelle PV-Erzeugung, Netzbezug oder Einspeisung, den Nettoverbrauch im Haus und den Ladezustand der Batterie. Bewegte Punkte zeigen die Richtung aktiver Energieflüsse. Bei einem Verbindungsfehler bleiben die letzten lokal gespeicherten Werte sichtbar und die Animation pausiert.

## Einrichten

Die [Liste unterstützter Wechselrichter und die Einrichtungsanleitung](docs/supported-inverters.md) zeigen die nötigen Freigaben, Verbindungsdaten und lokalen Tests für RCT Power, Huawei SUN2000 und EMMA.

1. Handy oder PC mit dem Heimnetz der Anlage verbinden.
2. **Wechselrichter suchen** antippen und die eigene Anlage auswählen. Die Suche prüft ein privates lokales IPv4-/24-Netz auf RCT Power, Huawei EMMA und Huawei SUN2000 an gängigen Modbus-Ports mit Standard-Geräteadressen. Die App übernimmt die erkannte Verbindungsart. Die Suche lässt sich abbrechen.
3. Für die manuelle Einrichtung **IP-Adresse eingeben** antippen. Das beendet auch eine laufende Suche. Die lokale IPv4-Adresse steht in der Geräteübersicht des Routers. **Verbinden und speichern** übernimmt die Adresse nach einem erfolgreichen Abruf.

Die App braucht weder Konto noch Internetzugang oder zusätzlichen Server. Bei einer neuen RCT-Geräteadresse sucht **Wechselrichter wiederfinden** nach der gespeicherten Seriennummer. Die App liest beim Öffnen und standardmäßig alle 30 Sekunden im Vordergrund. Die kleine Uhr am Energiefluss zeigt die verbleibende Zeit. Das Intervall lässt sich in den Einstellungen ändern.

Unter Windows und Linux merkt sich die App nach einer erfolgreichen Verbindung die MAC-Adresse des erreichbaren Wechselrichters oder Gateways, falls sie im lokalen ARP-Cache steht. Bei einem fehlgeschlagenen Live-Abruf und über **Wechselrichter wiederfinden** prüft sie, ob der Cache inzwischen genau eine neue Adresse für diese MAC-Adresse kennt. Das Profil übernimmt die neue IP erst nach Prüfung der gespeicherten Seriennummer. Die Cache-Prüfung durchsucht das Netzwerk nicht aktiv. Android verwendet weiterhin die RCT-Suche nach Seriennummer oder die manuelle Adresseingabe.

Unter **Einstellungen → Geräte und Verbindungen → Im Hintergrund messen** kann die Hintergrundmessung für den ausgewählten Wechselrichter auf Android aktiviert werden. Bestätige das aktuelle WLAN nach einem erfolgreichen Abruf. Android benötigt präzisen Standortzugriff mit **Immer zulassen**, damit die App auch im Hintergrund den WLAN-Namen und die Kennung des Zugangspunkts lesen kann. Die App speichert diese Angaben lokal beim Profil. Bei einem anderen oder nicht erkennbaren Zugangspunkt fällt der Abruf aus. Nach einem Routerwechsel oder beim Wechsel zu einem anderen Mesh-Zugangspunkt kann der neue Zugangspunkt durch Aus- und erneutes Einschalten bestätigt werden. Android plant die Messungen ungefähr alle 15 Minuten und kann sie verzögern.

Der Schalter pausiert die Hintergrundmessung und behält die WLAN-Bestätigung. Unter **Gespeicherte Wechselrichter** stehen die IP-Adresse und das bestätigte Heim-WLAN beim jeweiligen Profil. Über **Heim-WLAN entfernen** lässt sich die Bestätigung auch bei einem inaktiven Profil löschen. Damit endet die Hintergrundmessung dieses Wechselrichters.

Die [Datenschutzerklärung](PRIVACY.md) beschreibt die lokal gespeicherten Daten. Die [Play-Beta-Unterlagen](docs/play-closed-beta.md) enthalten den Store-Text, Testanweisungen und den Entwurf zur Standortfreigabe.

Unter **Verlauf** stehen lokal aufgezeichnete Werte auch offline bereit. Pro Gerät und Fünf-Minuten-Intervall bleibt der letzte erfolgreiche Abruf erhalten. Die Zeitreihe lässt sich als CSV exportieren. Die Einstellungen bieten eine wiederherstellbare Sicherung der Messwerte und Anzeigeoptionen. Der [Abruf früherer Werte aus dem Geräte-Logger](docs/historical-data.md) steht noch aus. **Demo ansehen** öffnet Beispieldaten ohne Verbindung zur Anlage.

Die Batteriekachel öffnet den Akkuverlauf mit Ladezustand und Kapazität. **Mehr Werte** bietet dort unter anderem Lade- und Entladeleistung, Spannung und Temperatur. Im allgemeinen Verlauf können Tageszähler und geschätzte Quoten ausgewählt werden. Die **Verbindungsdiagnose** in den Einstellungen zeigt den letzten erfolgreichen Abruf und erlaubt eine erneute Prüfung.

```powershell
flutter pub get
flutter test
flutter build apk --release
```

Die APK unter `build/app/outputs/flutter-apk/app-release.apk` wird für die private Installation mit dem lokalen Debug-Schlüssel signiert.

## Diagnoseprotokoll für einen Vor-Ort-Test

Das Diagnoseprotokoll ist standardmäßig aktiv. Unter **Einstellungen → Geräte und Verbindungen → Diagnoseprotokoll → Maximale Einträge** stehen 1.000, 3.000, 10.000 und 50.000 Abrufe zur Wahl. Die Voreinstellung von 3.000 entspricht bei einem Abruf alle 30 Sekunden rund 25 Stunden. Auch fehlgeschlagene Abrufe zählen. Sobald das Protokoll voll ist, ersetzt jeder neue Eintrag den ältesten. Protokoll und Einstellungen bleiben nach einem Neustart erhalten.

Die Anzeige zeigt die Größe der gespeicherten JSON-Einträge ohne Datenbank-Verwaltungsdaten sowie die lokale Zeit des ältesten Eintrags. Wenn du das Limit verkleinerst, werden nach Bestätigung die überzähligen ältesten Einträge sofort gelöscht. Exportiere sie bei Bedarf vorher. Ein höheres Limit gilt für künftige Abrufe.

1. Verbinde den Wechselrichter. Das Protokoll nutzt die normalen Abrufe ohne zusätzliche Geräteabfragen. Android-Hintergrundmessungen werden nur erfasst, wenn du diese separat aktiviert hast.
2. Notiere zum Vergleich die Uhrzeit und die Werte auf der Wechselrichteranzeige.
3. Öffne **Einstellungen → Geräte und Verbindungen → Diagnoseprotokoll → JSON speichern**. Du kannst während der Aufnahme exportieren. Über **Dauerhaft protokollieren** schaltest du die Aufnahme aus und wieder ein. **Protokoll löschen** entfernt die bisherigen Einträge. Das Messwertarchiv, exportierte Dateien und die Einstellung bleiben erhalten.

Die Datei enthält Beginn und Ende jedes Abrufs in UTC, Hersteller, eine laufende Gerätenummer, Messwerte oder Fehlerkategorien. Positive Netzleistung bedeutet Bezug, positive Batterieleistung Entladung. Der Ladezustand ist ein Anteil von 0 bis 1. Fehlende Werte stehen als `null` in der Datei. Die Werte eines Abrufs können zeitlich versetzt sein. Gleichzeitiger Netzbezug und Batterieladung allein belegen keine Netzladung.

Teile die Datei nur vertraulich, da Zeitstempel und Verbrauch Rückschlüsse auf den Haushalt erlauben. Die Datei enthält keine Seriennummern, Gerätenamen, Netzwerkadressen oder WLAN-Kennungen. Reguläre Archivsicherungen enthalten das Diagnoseprotokoll nicht.

## Windows

Das ZIP **Solaranlage-Windows-x64** aus einem erfolgreichen Lauf des GitHub-Actions-Workflows **Windows validation** vollständig entpacken und **Solaranlage.exe** öffnen. Über **Einstellungen** lässt sich eine Sicherung der Android-App auf dem PC einlesen. Falls der PC mehrere private Netzwerke meldet, die RCT-IP-Adresse manuell eingeben.

Für einen lokalen Build unter Windows mit Flutter und Visual Studio mit **Desktopentwicklung mit C++** ausführen:

```powershell
flutter pub get --enforce-lockfile
flutter build windows --release
```

Das Paket entsteht unter `build/windows/x64/runner/Release/`. EXE, DLLs und den Ordner `data` zusammen weitergeben. Bei fehlender C++-Laufzeit die [offizielle Microsoft Visual C++ Redistributable für x64](https://learn.microsoft.com/en-us/cpp/windows/latest-supported-vc-redist) installieren.

## Linux (CachyOS)

Das x86-64-Paket vollständig entpacken und im entpackten Ordner `./solaranlage` starten. Die Ordner `lib` und `data` gehören zur App. Eine bestehende Android-Sicherung lässt sich über **Einstellungen** importieren.

Mit installiertem Flutter, Clang, CMake, Ninja, pkg-config und GTK 3:

```sh
flutter build linux --release
./build/linux/x64/release/bundle/solaranlage
```

In einer grafischen Linux-Sitzung prüft `python3 tool/linux_e2e.py` das kompilierte Programm mit einer lokalen EMMA-Simulation. Der Test legt ein temporäres Profil an, prüft die gespeicherten Anlagen-, Wechselrichter- und Wallboxwerte und wiederholt den Abruf nach einem Neustart. Python 3, `ip` und `dart` müssen verfügbar sein. `--app` akzeptiert auch das ausführbare Programm aus dem entpackten Paket.

## Huawei und Wallbox (experimentell)

Bei **Anlage einrichten** den Hersteller **Huawei SUN2000** wählen. Der lokale Modbus-TCP-Zugang muss freigegeben sein.

- **Über Huawei EMMA** verwendet die lokale EMMA-IP und üblicherweise Port 502. Die App zeigt PV-Erzeugung, Hausverbrauch, Netz, Speicher, Tageswerte und die erkannten Wechselrichter für die Anlage. Eine über EMMA erreichbare Huawei SCharger erscheint automatisch mit Ladeleistung, Status und verfügbaren Phasenwerten.
- **Direkt am Wechselrichter** verwendet die IP des Wechselrichters oder Dongles sowie Port und Geräteadresse. Netz und Haus können angezeigt werden, wenn der abgefragte Wechselrichter Zugriff auf einen aktiven Zähler meldet. Bei mehreren Geräten lässt sich je Wechselrichter ein Profil anlegen.
- **Automatisch** behält die gewählte Geräteadresse und verwendet bei Erkennung einer EMMA deren Anlagenwerte. Bestehende Huawei-Profile bleiben nutzbar.

Die Wallbox erscheint in der Übersicht beim Energiefluss. Ohne EMMA lässt sich nach einer kompatiblen **Huawei SCharger** mit aktivierter Northbound-Modbus-TCP-Schnittstelle suchen. Die Suche prüft plausible Messwerte, da diese Schnittstelle keine Modellkennung liefert. Eigene Ports und Geräteadressen lassen sich manuell eingeben. Bei angeschlossener EMMA zeigt die Phasenansicht Eingangs- und Ausgangsspannungen getrennt. Die animierte Anleitung ist in der Huawei-Einrichtung und in den Einstellungen verfügbar.

Die Anbindung über EMMA-A02 wurde mit zwei SUN2000 und einer Huawei SCharger an echter Hardware bestätigt. Für die direkte Wallbox-Anbindung liegen synthetische Modbus-Tests vor. Die [Protokolldokumentation](docs/huawei-protocol.md) nennt Quellen, Register und Kompatibilitätsgrenzen.

## Vorschau neben einer vorhandenen Installation

Wenn die installierte APK mit einem anderen Schlüssel signiert ist, lehnt Android ein Update ab. Die bestehende App sollte dafür nicht deinstalliert werden. Eine separat installierbare Vorschau mit eigener App-ID und dem Namen **Solaranlage Preview** lässt sich so bauen:

```sh
ORG_GRADLE_PROJECT_rctPreviewInstall=true flutter build apk --release --target-platform android-arm64
```

Die Vorschau verwendet die App-ID `de.klerx.solarlocal.preview` und besitzt einen eigenen Datenspeicher. Eine in der bisherigen App exportierte Sicherung kann über ihre Einstellungen importiert werden. Der reguläre Build **Solaranlage** verwendet `de.klerx.solarlocal`.

## Android-Integrationstest

Starte in Android Studio einen separaten Emulator ohne installierten RCT Monitor. Ermittle seine Geräte-ID mit `adb devices`. Führe mit Python 3, Flutter, `adb` und `uvx` im Suchpfad das Testskript aus:

```text
python3 tool/android_e2e.py emulator-5554
```

Das Skript startet den Referenzsimulator auf `127.0.0.1:8899` und prüft auf Android die Einrichtung und die Anzeige von `0 W`. Anschließend beendet es den App-Prozess und prüft nach dem erneuten Start, dass die App mit der gespeicherten Einrichtung wieder einen Live-Wert liest. Nach dem Test entfernt das Skript die Testinstallation.

## Proof of Concept

Mit Dart SDK aus dem Projektverzeichnis ausführen. Die Adresse muss zum eigenen Wechselrichter oder Simulator gehören. Port 8899 ist der Standard.

```powershell
dart run bin/probe.dart 127.0.0.1
flutter test test/probe_test.dart
```

Der Probe liest Seriennummer und AC-Leistung. Für den ersten Befehl kann in einem zweiten Terminal der Referenzsimulator laufen. Python dient dabei als Entwicklungswerkzeug.

```powershell
uvx --from "rctclient[cli] @ git+https://github.com/svalouch/python-rctclient.git@636aabf077998f2e79f120acba3fcca160ff2026" rctclient simulator
```

## Codequalität

Die Android-Validierung prüft Dart-Formatierung, Analyse, Tests und die folgenden Grenzwerte für den Produktionscode in `bin/` und `lib/`. Die Grenzwerte liegen knapp über dem Stand bei Einführung der Prüfung.

| Codeint-Messwert | Obergrenze |
| --- | ---: |
| Duplizierte Quelltextzeilen | 0,6 % |
| Gewichteter Anteil von Funktionen mit hoher zyklomatischer Komplexität (Codeint-Erosion) | 68 % |
| Kognitive Komplexität nach Codeint | 56 % |
| Zyklische Imports | 0 % |

```sh
npx --yes --package=codeint@0.13.0 codeint check --format text
dart format --output=none --set-exit-if-changed bin lib test tool
```

Der gezielte Mutationstest verändert sechs Stellen in der Verbindungsvalidierung und der RCT-Prüfsumme. Die Tests müssen alle sechs Änderungen ohne Zeitüberschreitung erkennen. Das Werkzeug ändert die geprüften Dateien vorübergehend. Führe es in einem sauberen Checkout aus.

```sh
flutter pub get --enforce-lockfile
dart pub global activate mutation_test 1.8.1
dart pub global run mutation_test --no-builtin --format none --output build/quality/mutation tool/mutation.xml
```

## Planung

- [Spec Kit](https://github.com/github/spec-kit) ist für Codex eingerichtet. Siehe [Constitution](.specify/memory/constitution.md), [erste Spezifikation](specs/001-local-monitoring/spec.md) und [Implementierungsplan](specs/001-local-monitoring/plan.md).
- Die [Produktanforderungen](docs/requirements.md) halten den ursprünglichen Projektumfang und spätere Funktionen fest.
- [Recherche](docs/research.md) und [Architektur](docs/architecture.md) dokumentieren Produkt- und Stack-Entscheidungen.
- [Protokoll](docs/rct-protocol.md), [Historie](docs/historical-data.md) und [Synchronisierung](docs/synchronization.md) beschreiben die technische Grundlage.
- Die [Android-Spezifikation](specs/002-android-lan-archive/spec.md) deckt Gerätesuche und lokales Messarchiv ab. [Roadmap](docs/roadmap.md) und [offene Fragen](docs/open-questions.md) halten die nächsten überprüfbaren Schritte fest.

## Lizenz

Der Projektcode steht unter der [MIT-Lizenz](LICENSE). Die [Drittanbieterhinweise](licenses/README.md) nennen die Lizenzen der mitgelieferten Vorlagen und Skills. RCT Monitor ist ein unabhängiges Projekt.
