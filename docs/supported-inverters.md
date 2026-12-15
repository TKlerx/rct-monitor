# Unterstützte Wechselrichter einrichten

| Anlage | Verbindung in Solaranlage | Stand |
| --- | --- | --- |
| RCT Power Storage DC, Power Storage AC und Power Inverter | RCT Power mit lokaler IP des Wechselrichters. TCP-Port 8899. | RCT-Protokoll mit Referenzsimulator geprüft. Freigabe je Modell und Firmware steht aus. |
| Huawei SUN2000 mit EMMA | Huawei SUN2000 → Über Huawei EMMA. Lokale EMMA-IP, üblicherweise Port 502. | EMMA-A02 mit Firmware SmartHEMS V100R025C00SPC142, zwei SUN2000 und einer Huawei SCharger an echter Hardware ausgelesen. |
| Huawei SUN2000 direkt oder über WLAN/FE Smart Dongle | Huawei SUN2000 → Direkt am Wechselrichter. IP des Modbus-Endpunkts, Port und Geräteadresse des gewünschten SUN2000. | Direkte SUN2000-Antworten im Simulator geprüft. Verfügbarkeit und Messwerte hängen von Modell, Firmware und Zähler ab. |

Die App liest Anlagenwerte über das lokale Netzwerk. Verbinde Handy oder PC mit dem Netz, das den Wechselrichter oder das Gateway erreichen kann. Gast-WLANs können den Zugriff auf andere Geräte sperren. Die Router-Geräteliste zeigt die lokale IPv4-Adresse. Über **IP-Adresse eingeben → Verbinden und speichern** legt die App das Profil erst nach einem erfolgreichen Abruf an.

## RCT Power Storage DC, Power Storage AC und Power Inverter

1. Falls der Wechselrichter noch nicht ins Heimnetz eingebunden ist, richte seine LAN- oder WLAN-Verbindung gemäß Herstelleranleitung ein. [RCT Power · Netzwerkverbindung](https://www.rct-power.com/en/power-storage/downloads?file=files%2FDownload-Bereich%2FDownload+Bereich+EN%2F8_Technische+Dokumentation%2FTD1_Accessing+Inverter+and+Connection+to+network_Web21V1EN.pdf#page=1)
2. Tippe auf **Wechselrichter suchen** und wähle deine Anlage. Alternativ wähle **RCT Power** und gib die lokale Wechselrichter-IP ein. Der App-Adapter verwendet TCP-Port 8899.
3. Vergleiche die aktuellen Werte mit der RCT Power App. Welche Netz-, Speicher- und PV-Werte verfügbar sind, hängt von der Anlage ab. [RCT-Protokoll und Messwerte](rct-protocol.md)

## Huawei SUN2000 mit EMMA

1. Öffne in FusionSolar mit Installateurzugang das Gerät **EMMA** beziehungsweise **SmartAssistant** und die dortige Modbus-TCP-Konfiguration. Aktiviere die lokale Verbindung, sofern das Gerät und die Anlage sie zulassen. Falls das Menü eine Client-IP verlangt, trage die lokale IP des Geräts ein, auf dem Solaranlage läuft. Fehlt der Zugriff auf die Einstellung, kläre die Freigabe mit dem Installateur. [Huawei · FusionSolar-Inbetriebnahme, Tabelle 5-11](https://info.support.huawei.com/Energy/info/en_US/all/docView/EDOC1100387244)
2. Wähle in Solaranlage **Huawei SUN2000 → Über Huawei EMMA**. Gib die lokale IP des EMMA und den konfigurierten Port ein, üblicherweise `502`. Die App verwendet intern Geräteadresse `0` für die Anlagenwerte und ermittelt angeschlossene Geräte über EMMA.
3. Tippe auf **Verbinden und speichern**. Vergleiche die Anlagenwerte mit FusionSolar. Eine von EMMA gemeldete Huawei SCharger kann automatisch in der Übersicht erscheinen.

## Huawei SUN2000 direkt oder über WLAN/FE Smart Dongle

1. Ermittle zuerst den Modbus-Endpunkt deiner Anlage. Beim WLAN/FE Smart Dongle ist es dessen lokale IP, beim Direktzugang die IP des Wechselrichters auf dem Netz, das die Schnittstelle bereitstellt.
2. Prüfe mit Installateurzugang die Modbus-TCP-Freigabe **am Endpunkt**. Für den WLAN/FE Smart Dongle beschreibt Huawei im FusionSolar-Webportal die Geräteauswahl unter **Monitoring** und die Einstellung **Configuration → Modbus TCP**. Verwende die eingeschränkte Freigabe für dein Gerät, wenn sie für diese Anlage verfügbar ist. Menü und Freigabe hängen von Modell, Firmware und der Anlagenkonfiguration ab. [Huawei · FusionSolar-Installateurhandbuch, Abschnitt 12.6](https://info.support.huawei.com/Energy/info/en_US/solar/docView/EDOC1100612098)
3. Wähle in Solaranlage **Huawei SUN2000 → Direkt am Wechselrichter**. Gib die IP des Endpunkts, dessen Port und die Modbus-Geräteadresse des gewünschten SUN2000 ein. Bei einem Dongle ist das die Adresse des Wechselrichters hinter dem Dongle. Port `502` ist üblich. Bei bestimmten Direktzugängen kommt `6607` vor. Übernimm Port und Adresse aus der Anlagenkonfiguration. [Huawei Solar · Verbindungsvarianten](https://github.com/wlcrs/huawei_solar/wiki/Connecting-to-the-inverter)
4. Tippe auf **Verbinden und speichern** und vergleiche die Leistung mit FusionSolar. Netz- und Hauswerte setzen einen erreichbaren aktiven Zähler voraus. [Huawei-Protokoll und Messwerte](huawei-protocol.md)

Solaranlage verwendet lokales Modbus TCP ohne TLS. Eine Anlage mit ausschließlich TLS-geschützter Schnittstelle braucht eine von ihrem Installateur freigegebene, kompatible LAN-Anbindung. Lass Modbus im privaten Netz und richte keine Portweiterleitung aus dem Internet ein.

## Lokal testen

- Mit deaktiviertem Modbus TCP kannst du den Fehlerfall prüfen. Gib die IP deines eigenen Endpunkts manuell ein und erwarte eine verständliche Verbindungsfehlermeldung. Ein erfolgloser Abruf speichert kein neues Profil und bietet keine Grundlage für eine Hintergrundmessung.
- Unter Windows prüft `Test-NetConnection -ComputerName 192.168.1.50 -Port 502 -InformationLevel Quiet` die TCP-Erreichbarkeit. Ersetze Beispiel-IP und Port durch die Daten deines Endpunkts. Bei einer Client-IP-Freigabe gilt das Ergebnis für den Windows-PC. Ein offener Port allein bestätigt weder Modbus noch die Geräteadresse.
- `flutter test test/huawei_client_test.dart test/emma_gateway_test.dart test/device_profiles_test.dart test/energy_archive_test.dart` prüft lokale simulierte Antworten, Profile und die WLAN-Freigabe ohne eigene Anlage.
- Bei Mesh-WLAN kannst du nach dem Aktivieren der Hintergrundmessung unter **Geräte und Verbindungen → Aktuellen Zugangspunkt hinzufügen** weitere Zugangspunkte einzeln bestätigen. Verbinde das Handy dazu mit dem jeweiligen Zugangspunkt. Unter **Gespeicherte Wechselrichter** kannst du einzelne Einträge entfernen. Das Entfernen des letzten Eintrags beendet die Hintergrundmessung für diesen Wechselrichter.
- Für den Android-Test auf zwei WLANs muss zuerst ein Live-Abruf erfolgreich sein. Bestätige das Heim-WLAN unter **Einstellungen → Geräte und Verbindungen → Im Hintergrund messen**. Lass die App im Hintergrund. Prüfe den Verlauf für Zeiträume im bestätigten WLAN und im zweiten WLAN. Android plant Abrufe ungefähr alle 15 Minuten und kann sie verzögern.
