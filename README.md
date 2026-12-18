# RCT Monitor

App für Android, Windows und Linux zur Überwachung einer RCT-Power- oder Huawei-Anlage im Heimnetz. **Solaranlage** zeigt die aktuelle PV-Erzeugung, Netzbezug oder Einspeisung, den Nettoverbrauch im Haus und den Ladezustand der Batterie. Bewegte Punkte zeigen die Richtung aktiver Energieflüsse. Bei einem Verbindungsfehler bleiben die letzten lokal gespeicherten Werte sichtbar und die Animation pausiert.

## Einrichten

1. Handy oder PC mit dem Heimnetz der Anlage verbinden.
2. **Wechselrichter suchen** antippen und die eigene Anlage auswählen. Die Suche prüft ein privates lokales IPv4-/24-Netz auf RCT Power, Huawei EMMA und Huawei SUN2000 an gängigen Modbus-Ports mit Standard-Geräteadressen. Die App übernimmt die erkannte Verbindungsart. Die Suche lässt sich abbrechen.
3. Für die manuelle Einrichtung **IP-Adresse eingeben** antippen. Das beendet auch eine laufende Suche. Die lokale IPv4-Adresse steht in der Geräteübersicht des Routers. **Verbinden und speichern** übernimmt die Adresse nach einem erfolgreichen Abruf.

Die App braucht weder Konto noch Internetzugang oder zusätzlichen Server. Bei einer neuen RCT-Geräteadresse sucht **Wechselrichter wiederfinden** nach der gespeicherten Seriennummer. Die App liest beim Öffnen und standardmäßig alle 30 Sekunden im Vordergrund. Die kleine Uhr am Energiefluss zeigt die verbleibende Zeit. Das Intervall lässt sich in den Einstellungen ändern.

Unter Windows und Linux merkt sich die App nach einer erfolgreichen Verbindung die MAC-Adresse des erreichbaren Wechselrichters oder Gateways, falls sie im lokalen ARP-Cache steht. Bei einem fehlgeschlagenen Live-Abruf und über **Wechselrichter wiederfinden** prüft sie, ob der Cache inzwischen genau eine neue Adresse für diese MAC-Adresse kennt. Das Profil übernimmt die neue IP erst nach Prüfung der gespeicherten Seriennummer. Die Cache-Prüfung durchsucht das Netzwerk nicht aktiv. Android verwendet weiterhin die RCT-Suche nach Seriennummer oder die manuelle Adresseingabe.

Unter **Verlauf** stehen lokal aufgezeichnete Werte auch offline bereit. Pro Gerät und Fünf-Minuten-Intervall bleibt der letzte erfolgreiche Abruf erhalten. Die Zeitreihe lässt sich als CSV exportieren. Die Einstellungen bieten eine wiederherstellbare Sicherung der Messwerte und Anzeigeoptionen. Der [Abruf früherer Werte aus dem Geräte-Logger](docs/historical-data.md) steht noch aus. **Demo ansehen** öffnet Beispieldaten ohne Verbindung zur Anlage.

Die Batteriekachel öffnet den Akkuverlauf mit Ladezustand und Kapazität. **Mehr Werte** bietet dort unter anderem Lade- und Entladeleistung, Spannung und Temperatur. Im allgemeinen Verlauf können Tageszähler und geschätzte Quoten ausgewählt werden. Die **Verbindungsdiagnose** in den Einstellungen zeigt den letzten erfolgreichen Abruf und erlaubt eine erneute Prüfung.

```powershell
flutter pub get
flutter test
flutter build apk --release
```

Die APK unter `build/app/outputs/flutter-apk/app-release.apk` wird für die private Installation mit dem lokalen Debug-Schlüssel signiert.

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

In einer grafischen Linux-Sitzung prüft `python3 tool/desktop_e2e.py` das kompilierte Programm mit einer lokalen EMMA-Simulation. Der Test legt ein temporäres Profil an, prüft die gespeicherten Anlagen-, Wechselrichter- und Wallboxwerte und wiederholt den Abruf nach einem Neustart. Python 3, `ip` und `dart` müssen verfügbar sein. `--app` akzeptiert auch das ausführbare Programm aus dem entpackten Paket.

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

Die Vorschau besitzt einen eigenen Datenspeicher. Eine in der bisherigen App exportierte Sicherung kann über ihre Einstellungen importiert werden. Normale Builds behalten die bisherige App-ID und den Namen Solaranlage.

## Android-Integrationstest

Starte in Android Studio einen separaten Emulator ohne installierten RCT Monitor. Ermittle seine Geräte-ID mit `adb devices`. Führe mit Python 3, Flutter, `adb` und `uvx` im Suchpfad das Testskript aus:

```text
python3 tool/ci.py --e2e android --device emulator-5554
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

## Lokale CI und GitHub Actions

Die Workflows verwenden dieselben Befehle wie die lokale Prüfung. Python 3.10+, Flutter 3.50.3 mit Dart und Node.js mit `npx` müssen im Suchpfad liegen. Unter Windows ggf. `python` statt `python3` verwenden. Bei fehlenden Werkzeugen oder fehlgeschlagenen Prüfungen endet der Lauf mit einem Fehlercode.

| Befehl | Umfang |
| --- | --- |
| `python3 tool/ci.py --quick` | Lockdatei, Codeint, Formatierung, Analyse, Unit- und Widget-Tests |
| `python3 tool/ci.py --full` | Schnelle Prüfungen, Mutationstests und Sicherheitsprüfungen |
| `python3 tool/ci.py --security` | Nur Semgrep, Trivy und OSV-Scanner |
| `python3 tool/ci.py --e2e android --device emulator-5554` | Separater Emulator mit RCT-Referenzsimulator wie oben beschrieben |
| `python3 tool/ci.py --e2e linux` | Linux-Release bauen und mit EMMA testen, ohne Bildschirm mit `xvfb-run -a` starten |
| `python3 tool/ci.py --e2e windows` | Windows-Release bauen und mit EMMA testen. Separates Testkonto verwenden. Bei vorhandenem Profil unter `%APPDATA%/de.rctmonitor/Solaranlage` bricht der Test ab. |

Die Plattformtests laufen separat und benötigen die jeweilige Build-Umgebung. Für die Desktop-Simulation ist eine lokale private IPv4-Adresse erforderlich. Nach dem Neustart muss ein neuer Messwert im Archiv stehen. GitHub Actions führt die Linux- und Android-Tests im Android-Workflow aus, den Windows-Test im Windows-Workflow.

Für `--security` und `--full` im Suchpfad installieren

- Semgrep 1.189.0 (`uv tool install semgrep==1.189.0`) prüft lokale Regeln für Zertifikatsprüfung und Shell-Aufrufe in `tool/semgrep.yml`.
- [Trivy](https://github.com/aquasecurity/trivy/releases/tag/v0.77.0) prüft Dateien auf Geheimnisse, Fehlkonfigurationen und bekannte Schwachstellen ab Schweregrad HIGH.
- [OSV-Scanner](https://github.com/google/osv-scanner/releases/tag/v2.8.0) prüft die Pakete aus `pubspec.lock` und meldet jeden Treffer als Fehler. Die Abfrage benötigt Netzwerkzugriff.

## Codequalität

Für den Produktionscode in `bin/` und `lib/` gelten folgende Obergrenzen.

| Codeint-Messwert | Obergrenze |
| --- | ---: |
| Duplizierte Quelltextzeilen | 0,4 % |
| Gewichteter Anteil von Funktionen mit hoher zyklomatischer Komplexität (Codeint-Erosion) | 66 % |
| Kognitive Komplexität nach Codeint | 52 % |
| Zyklomatische / kognitive Komplexität pro gemeldeter Funktion | 50 / 94 |
| Zyklische Imports | 0 % |

Der CI-Befehl `--full` führt `mutation_test` 1.8.1 in einer temporären Kopie aus. Die Tests müssen alle 13 Änderungen an Verbindungsvalidierung, RCT-Prüfsumme, Huawei-Messwerten, Modbus-Antworten, Zeitgrenzen und Sicherungswiederherstellung ohne Zeitüberschreitung erkennen.

## Planung

- [Spec Kit](https://github.com/github/spec-kit) ist für Codex eingerichtet. Siehe [Constitution](.specify/memory/constitution.md), [erste Spezifikation](specs/001-local-monitoring/spec.md) und [Implementierungsplan](specs/001-local-monitoring/plan.md).
- Die [Produktanforderungen](docs/requirements.md) halten den ursprünglichen Projektumfang und spätere Funktionen fest.
- [Recherche](docs/research.md) und [Architektur](docs/architecture.md) dokumentieren Produkt- und Stack-Entscheidungen.
- [Protokoll](docs/rct-protocol.md), [Historie](docs/historical-data.md) und [Synchronisierung](docs/synchronization.md) beschreiben die technische Grundlage.
- Die [Android-Spezifikation](specs/002-android-lan-archive/spec.md) deckt Gerätesuche und lokales Messarchiv ab. [Roadmap](docs/roadmap.md) und [offene Fragen](docs/open-questions.md) halten die nächsten überprüfbaren Schritte fest.

## Lizenz

Der Projektcode steht unter der [MIT-Lizenz](LICENSE). Die [Drittanbieterhinweise](licenses/README.md) nennen die Lizenzen der mitgelieferten Vorlagen und Skills. RCT Monitor ist ein unabhängiges Projekt.
