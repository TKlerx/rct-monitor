import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

extension AppTranslation on BuildContext {
  String readingTime(DateTime time) {
    final localizations = MaterialLocalizations.of(this);
    final local = time.toLocal();
    return '${localizations.formatShortDate(local)} · '
        '${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(local))}';
  }

  String number(num value, {int decimals = 0}) =>
      NumberFormat.decimalPatternDigits(
        locale: Localizations.localeOf(this).languageCode,
        decimalDigits: decimals,
      ).format(value);

  String tr(String value) {
    if (Localizations.localeOf(this).languageCode != 'en') return value;
    final translation = _english[value];
    if (translation != null) return translation;
    for (final (source, target) in const [
      ('Verbinden: ', 'Connect: '),
      ('Gerätekennung: ', 'Device ID: '),
      ('Zuletzt gelesen um ', 'Last updated at '),
      ('Zuletzt gelesen am ', 'Last updated on '),
      (' um ', ' at '),
      (' Uhr', ''),
      ('Batteriekapazität: ', 'Battery capacity: '),
      ('Lädt · ', 'Charging · '),
      ('Entlädt · ', 'Discharging · '),
      (' Messungen wiederhergestellt.', ' readings restored.'),
      (' lokale Messungen', ' local readings'),
      ('Archivgröße: ', 'Archive size: '),
      ('Letzter Ladezustand · ', 'Last state of charge · '),
      (' W Einspeisung', ' W export'),
      (' W Bezug', ' W import'),
      (' W Laden', ' W charging'),
      (' W Entladen', ' W discharging'),
    ]) {
      if (value.contains(source)) value = value.replaceFirst(source, target);
    }
    return value;
  }
}

class AppText extends StatelessWidget {
  const AppText(
    this.value, {
    super.key,
    this.style,
    this.textAlign,
    this.semanticsLabel,
  });

  final String value;
  final TextStyle? style;
  final TextAlign? textAlign;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) => Text(
    context.tr(value),
    style: style,
    textAlign: textAlign,
    semanticsLabel: semanticsLabel == null ? null : context.tr(semanticsLabel!),
  );
}

const _english = {
  'MAC-Adresse des Endpunkts': 'Endpoint MAC address',
  'Im Hintergrund messen': 'Record in the background',
  'Nur am bestätigten Heim-WLAN': 'Only on the confirmed home Wi-Fi',
  'Hintergrundmessung einrichten': 'Set up background sampling',
  'Solaranlage verwendet den Android-Standortzugriff, um WLAN-Namen und Zugangspunktkennung zu lesen, auch wenn die App geschlossen ist oder nicht verwendet wird. So speichert die App Hintergrundmesswerte nur im bestätigten Heim-WLAN. Die WLAN-Daten bleiben auf diesem Gerät. Die App liest keine GPS-Koordinaten.':
      'Solaranlage uses Android location access to read the Wi-Fi network name and access point identifier even when the app is closed or not in use. This lets the app save background readings only on your confirmed home Wi-Fi. Wi-Fi data stays on this device. The app does not read GPS coordinates.',
  'Datenschutzerklärung': 'Privacy policy',
  'Open-Source-Lizenzen': 'Open-source licenses',
  'Der Browser konnte nicht geöffnet werden.': 'Could not open the browser.',
  'Erlaube in Android den präzisen Standortzugriff „Immer zulassen“ und versuche es erneut.':
      'In Android settings, allow precise location all the time, then try again.',
  'Android-Einstellungen': 'Android settings',
  'WLAN oder Wechselrichter konnten nicht bestätigt werden.':
      'Could not verify the Wi-Fi or the inverter.',
  'Heim-WLAN bestätigen': 'Confirm home Wi-Fi',
  'Aktuellen Zugangspunkt hinzufügen': 'Add current access point',
  'Dieser Zugangspunkt ist bereits bestätigt.':
      'This access point is already confirmed.',
  'Zugangspunkt entfernen': 'Remove access point',
  'Zugangspunkt entfernen?': 'Remove access point?',
  'Diesen Zugangspunkt für Hintergrundmessungen dieses Wechselrichters verwenden?':
      'Use this access point for this inverter’s background samples?',
  'Die Einstellung konnte nicht gespeichert werden.':
      'Could not save this setting.',
  'Die Hintergrundmessung konnte nicht eingerichtet werden.':
      'Could not update background sampling.',
  'Energiefluss': 'Energy flow',
  'Bis zum nächsten Abruf': 'Until next refresh',
  'Prüfe, ob du mit deinem WLAN zu Hause verbunden bist.':
      'Check that you are connected to your home Wi-Fi.',
  'Gerätekennung': 'Device ID',
  'Eingang': 'Input',
  'Ausgang': 'Output',
  'Über Huawei EMMA verbunden': 'Connected via Huawei EMMA',
  'Direkt verbunden': 'Directly connected',
  'Wallbox suchen': 'Find EV charger',
  'Mögliche Modbus-Wallbox': 'Possible Modbus EV charger',
  'Keine Wallbox gefunden.': 'No EV charger found.',
  'Für eine direkte Verbindung muss Modbus TCP an der Wallbox freigegeben sein.':
      'Enable Modbus TCP on the EV charger to connect directly.',
  'Geräte und Verbindungen': 'Devices and connections',
  'Anzeige und Aktualisierung': 'Display and refresh',
  'Verlauf und Sicherung': 'History and backup',
  'Hilfe': 'Help',
  'Verbindungsart': 'Connection type',
  'Über Huawei EMMA': 'Via Huawei EMMA',
  'Direkt am Wechselrichter': 'Direct to inverter',
  'Automatisch': 'Automatic',
  'Geben Sie die lokale IP des EMMA ein. Die App liest die gesamte Anlage über Modbus TCP.':
      'Enter the local EMMA IP. The app reads the whole site via Modbus TCP.',
  'Die IP-Adresse des EMMA steht in der Geräteliste Ihres Routers.':
      'Find the EMMA IP address in your router’s device list.',
  'Gesamte Anlage über Huawei EMMA': 'Whole site via Huawei EMMA',
  'Huawei SCharger über EMMA': 'Huawei SCharger via EMMA',
  'AC-Ertrag der Anlage heute': 'Site AC yield today',
  'AC-Leistung der Anlage': 'Site AC power',
  'Insgesamt geladen': 'Total energy charged',
  'Wallbox-Temperatur': 'EV charger temperature',
  'Bereit': 'Ready',
  'Fahrzeug verbunden': 'Vehicle connected',
  'Wartet auf Ladestart': 'Waiting to start charging',
  'Ladevorgang beendet': 'Charging finished',
  'Wallbox meldet eine Störung': 'EV charger reports a fault',
  'Wallbox wird aktualisiert': 'EV charger updating',
  'Ladevorgang startet': 'Charging starting',
  'Verbrauch': 'Consumption',
  'PV-Erzeugung gesamt': 'Total PV yield',
  'Batterie geladen heute': 'Battery energy charged today',
  'Batterie entladen heute': 'Battery energy discharged today',
  'Installierte Speicherkapazität': 'Installed battery capacity',
  'AC-Ertrag der Anlage gesamt': 'Total site AC yield',
  'PV-Leistung des Wechselrichters': 'Inverter PV power',
  'Batterieleistung des Wechselrichters': 'Inverter battery power',
  'Ladezustand am Wechselrichter': 'Inverter battery state of charge',
  'EMMA-Zählerstand Haus (kleiner als Tageswert)':
      'EMMA household counter (lower than today’s reading)',
  'Netzspannung': 'Grid voltage',
  'Netzstrom': 'Grid current',
  'Wechselrichter': 'Inverter',
  'Huawei Schritt für Schritt': 'Huawei step-by-step guide',
  'Huawei einrichten': 'Set up Huawei',
  'Schritt': 'Step',
  'Fertig': 'Done',
  'Zurück': 'Back',
  'Weiter': 'Next',
  'Modbus in FusionSolar aktivieren': 'Enable Modbus in FusionSolar',
  'Aktivieren Sie mit Installateurzugang Modbus TCP am EMMA, Smart Dongle oder Wechselrichter. Falls eine Client-IP verlangt wird, geben Sie die lokale IP des Handys oder PCs mit Solaranlage ein. Die App benötigt lokales Modbus TCP ohne TLS.':
      'With installer access, enable Modbus TCP on the EMMA, Smart Dongle or inverter. If it asks for a client IP, enter the local IP of the phone or PC running Solaranlage. The app needs local Modbus TCP without TLS.',
  'FusionSolar → Modbus TCP': 'FusionSolar → Modbus TCP',
  'Adresse des Modbus-Endpunkts finden': 'Find the Modbus endpoint address',
  'Suchen Sie im Router nach dem EMMA, Smart Dongle oder Wechselrichter, der Modbus bereitstellt. Verwenden Sie dessen private IP und den konfigurierten Port. Bei EMMA ist der Port üblicherweise 502.':
      'Look in your router for the EMMA, Smart Dongle or inverter that provides Modbus. Use its private IP and configured port. EMMA usually uses port 502.',
  'Lokale IP und Modbus-Port': 'Local IP and Modbus port',
  'Verbindungsart und Geräteadresse wählen':
      'Choose the connection mode and unit ID',
  'Wählen Sie in der App „Über Huawei EMMA“ für die gesamte Anlage. Die App ermittelt die angeschlossenen Wechselrichter. Wählen Sie „Direkt am Wechselrichter“ für einen SUN2000 oder Smart Dongle und übernehmen Sie die Modbus-ID des gewünschten Wechselrichters aus FusionSolar.':
      'Choose “Via Huawei EMMA” in the app for the whole site. The app detects the connected inverters. Choose “Direct to inverter” for a SUN2000 or Smart Dongle, and enter the desired inverter’s Modbus ID from FusionSolar.',
  'Huawei SUN2000 → Verbindungsart': 'Huawei SUN2000 → Connection mode',
  'Verbindung in der App testen': 'Test the connection in the app',
  'Tippen Sie auf „Verbinden und speichern“ und vergleichen Sie die Live-Werte mit FusionSolar. Bei einem Verbindungsfehler prüfen Sie das Heimnetz, die Modbus-Freigabe, die Client-IP und den Port.':
      'Tap “Connect and save” and compare live readings with FusionSolar. If the connection fails, check the home network, Modbus access, client IP and port.',
  'Huawei SUN2000 → Verbinden und speichern':
      'Huawei SUN2000 → Connect and save',
  'Der Modbus-TCP-Port lehnt die Verbindung ab. Prüfen Sie in FusionSolar, ob Modbus TCP am Wechselrichter, Smart Dongle oder EMMA aktiviert ist.':
      'The Modbus TCP port refused the connection. In FusionSolar, check that Modbus TCP is enabled on the inverter, Smart Dongle or EMMA.',
  'Die Anlage sendet keine lesbaren Messwerte. Bitte prüfen Sie Hersteller, Geräteadresse und Verbindungseinstellungen.':
      'The system is not sending readable measurements. Check the manufacturer, unit ID and connection settings.',
  'Hersteller': 'Manufacturer',
  'Port': 'Port',
  'Modbus-Geräteadresse': 'Modbus unit ID',
  'Port: 1–65535': 'Port: 1–65535',
  'Geräteadresse: 0–247': 'Unit ID: 0–247',
  'Geräteadresse: 0–247 oder 255': 'Unit ID: 0–247 or 255',
  'Deine Energie': 'Your energy',
  'Live': 'Live',
  'Letzter Stand': 'Last reading',
  'Solarleistung': 'Solar power',
  'Energie vom eigenen Dach': 'Energy from your roof',
  'Letzter bekannter Messwert': 'Last known reading',
  'AC-Ertrag heute': 'AC yield today',
  'Wallbox': 'EV charger',
  'Wallbox verbinden': 'Connect EV charger',
  'Wallbox aktualisieren': 'Refresh EV charger',
  'Wallbox trennen': 'Disconnect EV charger',
  'Wallbox konnte nicht entfernt werden.': 'Could not remove EV charger.',
  'Dein Auto. Deine Energie.': 'Your car. Your energy.',
  'Nicht verbunden': 'Not connected',
  'Phasenwerte': 'Phase readings',
  'Ladeleistung unbekannt': 'Charging power unknown',
  'Keine Ladeleistung': 'No charging power',
  'Ladevorgang aktiv': 'Charging',
  'Ladeleistung und Phasenwerte direkt aus deiner Wallbox.':
      'Charging power and phase readings directly from your EV charger.',
  'Experimentelle Anbindung: noch nicht am Gerät bestätigt.':
      'Experimental connection: not yet verified on hardware.',
  'Experimentelle Anbindung: noch nicht am Gerät bestätigt. Die App liest ausschließlich Messwerte.':
      'Experimental connection: not yet verified on hardware. The app only reads measurements.',
  'Huawei benötigt eine freigegebene lokale Modbus-TCP-Verbindung. Port meist 502, bei direkter Verbindung auch 6607. Geräteadresse passend zur Anlage wählen.':
      'Huawei requires an enabled local Modbus TCP connection. The port is usually 502, or 6607 for a direct connection. Choose the unit ID configured for your system.',
  'Direkte Verbindung im Heimnetz. Modbus TCP muss an der Wallbox freigegeben sein. Die Anbindung über EMMA verwendet andere Register und wird hier nicht unterstützt.':
      'Direct connection on your home network. Modbus TCP must be enabled on the charger. EMMA uses different registers and is not supported here.',
  'Wallbox nicht lesbar. Prüfen Sie Heim-WLAN, IP-Adresse und die direkte Modbus-TCP-Freigabe an der Wallbox.':
      'Cannot read the EV charger. Check your home Wi-Fi, IP address and the direct Modbus TCP interface on the charger.',
  'Die gespeicherte Wallbox konnte nicht geladen werden.':
      'Could not load the saved EV charger.',
  'Messungen wiederhergestellt. Geräteprofile konnten nicht vollständig gespeichert werden.':
      'Readings restored. Some device profiles could not be saved.',

  'Startseite': 'Home screen',
  'Mehr Werte': 'More readings',
  'Akku': 'Battery',
  'Solaranlage': 'Solar system',
  'Anlage einrichten': 'Set up your system',
  'Verbinden Sie das Handy mit Ihrem Heim-WLAN.':
      'Connect your phone to your home Wi-Fi.',
  'Wechselrichter suchen': 'Find inverter',
  'Wechselrichter wiederfinden': 'Find inverter again',
  'Manuelle Eingabe ausblenden': 'Hide manual setup',
  'IP-Adresse eingeben': 'Enter IP address',
  'IP-Adresse': 'IP address',
  'IP-Adresse des Wechselrichters': 'Inverter IP address',
  'z. B. 192.168.1.25': 'e.g. 192.168.1.25',
  'Bitte eine IP-Adresse im Heimnetz eingeben.':
      'Enter an IP address on your home network.',
  'Verbinden und speichern': 'Connect and save',
  'Zurück zur Anlage': 'Back to your system',
  'Aktuelle Leistung': 'Current power',
  'Noch kein Messwert': 'No reading yet',
  'Letzte bekannte Leistung': 'Last known power',
  'Leistung am Wechselrichter': 'Inverter power',
  'Suche abbrechen': 'Cancel search',
  'Wechselrichter wird im Heimnetz gesucht …':
      'Looking for your inverter on your home network…',
  'Verbindung wird geprüft …': 'Checking connection…',
  'Mit Ihrer Anlage verbunden': 'Connected to your system',
  'Messwerte neu abrufen': 'Refresh readings',
  'Verbindung erneut versuchen': 'Retry connection',
  'Wechselrichter-Adresse ändern': 'Change inverter address',
  'Die IP-Adresse des Wechselrichters finden Sie in der Geräteliste Ihres Routers.':
      'Find the inverter IP address in your router’s device list.',
  'Hier antwortet ein anderer Wechselrichter. Bitte prüfen Sie die Adresse unter „Wechselrichter-Adresse ändern“.':
      'A different inverter responded. Use Change inverter address to check the address.',
  'Keine Verbindung zur Anlage. Prüfen Sie das Heim-WLAN und die Adresse des Wechselrichters.':
      'No connection. Check your home Wi-Fi and the inverter address.',
  'Der Wechselrichter antwortet nicht. Prüfen Sie, ob er erreichbar ist, und versuchen Sie es erneut.':
      'The inverter did not respond. Check that it is reachable and try again.',
  'Die Anlage sendet keine lesbaren Messwerte. Bitte prüfen Sie, ob die Adresse zum RCT-Wechselrichter gehört.':
      'Could not read the data. Check that the address belongs to your RCT inverter.',
  'Kein privates /24-Heimnetz verfügbar.':
      'No private /24 home network available.',
  'Die Suche im Heimnetz war nicht möglich.':
      'Could not search your home network.',
  'Kein passender Wechselrichter gefunden.': 'No matching inverter found.',
  'Die gespeicherte Einrichtung konnte nicht geladen werden.':
      'Could not load the saved setup.',
  'An dieser Adresse antwortet ein anderer Wechselrichter.':
      'A different inverter responded at this address.',
  'Die Einrichtung konnte nicht gespeichert werden.':
      'Could not save your setup.',
  'Keine Verbindung. Ist das Handy im Heim-WLAN?':
      'No connection. Is your phone on your home Wi-Fi?',
  'Der Wechselrichter antwortet nicht. Bitte später erneut versuchen.':
      'The inverter did not respond. Please try again later.',
  'Vom Wechselrichter kamen keine lesbaren Daten.':
      'The inverter returned unreadable data.',
  'Die Daten konnten nicht abgerufen werden.': 'Could not read the inverter.',
  'Der letzte gespeicherte Messwert konnte nicht geladen werden.':
      'Could not load the last recorded reading.',
  'Der Messwert konnte nicht im Archiv gespeichert werden.':
      'Could not save the reading to the archive.',
  'Netz': 'Grid',
  'Haus': 'Home',
  'Batterie': 'Battery',
  'Kein Austausch': 'No flow',
  'Bezug': 'Import',
  'Einspeisung': 'Export',
  'Nettoüberschuss': 'Net surplus',
  'Nettoverbrauch': 'Net consumption',
  'Kein Speicher': 'No battery',
  'Ruht': 'Idle',
  'Voll': 'Full',
  'Nicht verfügbar': 'Unavailable',
  'Batteriekapazität: nicht verfügbar': 'Battery capacity unavailable',
  'Verlauf': 'History',
  'Lokal aufgezeichnete Messwerte': 'Locally recorded readings',
  'Heute': 'Today',
  'Gestern': 'Yesterday',
  'Letzte 7 Tage': 'Last 7 days',
  'Diesen Monat': 'This month',
  'Dieses Jahr': 'This year',
  'Gesamter Zeitraum': 'All time',
  'Zeitraum wählen': 'Choose date range',
  'Batterieleistung': 'Battery power',
  'Batteriekapazität': 'Battery capacity',
  'Batterie und Verlauf': 'Battery and history',
  'Letzte Batteriewerte': 'Latest battery readings',
  'Netzbezug': 'Grid import',
  'Laden': 'Charging',
  'Entladen': 'Discharging',
  'Ladeleistung': 'Charging power',
  'Entladeleistung': 'Discharging power',
  'Verbindungsdiagnose': 'Connection diagnostics',
  'Diagnoseprotokoll': 'Diagnostic log',
  'Aufnahme läuft': 'Recording',
  'Aufnahme aus': 'Recording off',
  'Dauerhaft protokollieren': 'Keep recording',
  'Protokoll nicht verfügbar': 'Log unavailable',
  'Protokoll konnte nicht geändert werden.': 'Could not change the log.',
  'JSON speichern': 'Save JSON',
  'Protokoll löschen': 'Clear log',
  'Protokoll löschen?': 'Clear log?',
  'Die Messwerte im Archiv bleiben erhalten.':
      'Archived readings will be kept.',
  'Diagnoseprotokoll gespeichert.': 'Diagnostic log saved.',
  'Protokoll konnte nicht gespeichert werden.': 'Could not save the log.',
  'Bei vollem Protokoll wird der älteste Eintrag ersetzt. Nur vertraulich teilen.':
      'When the log fills up, the oldest entry is replaced. Share privately.',
  'Maximale Einträge': 'Maximum entries',
  'Größe der JSON-Einträge': 'Stored JSON size',
  'Ältester Eintrag': 'Oldest entry',
  'Protokoll verkleinern?': 'Reduce log size?',
  'Ältere Einträge über dem neuen Limit werden sofort gelöscht. Das Messwertarchiv bleibt erhalten.':
      'Older entries beyond the new limit will be deleted immediately. Archived readings will be kept.',
  'Gespeicherte Wechselrichter': 'Saved inverters',
  'Messungen wiederhergestellt. Geräteprofile konnten nicht gespeichert werden.':
      'Readings restored. Could not save device profiles.',
  'Seriennummer': 'Serial number',
  'Letzter erfolgreicher Abruf': 'Last successful update',
  'Verbindung prüfen': 'Check connection',
  'Beispielverlauf': 'Sample history',
  'Ladezustand': 'State of charge',
  'Der Verlauf konnte nicht geladen werden.': 'Could not open history.',
  'Keine Messwerte für diesen Zeitraum.': 'No readings in this period.',
  'Messwerte als CSV speichern': 'Save readings as CSV',
  'CSV gespeichert.': 'CSV saved.',
  'CSV konnte nicht gespeichert werden.': 'Could not save CSV.',
  'Einstellungen': 'Settings',
  'Aktualisierungsintervall': 'Refresh interval',
  'Darstellung': 'Appearance',
  'Hell': 'Light',
  'Dunkel': 'Dark',
  'Sprache': 'Language',
  'Sicherung erstellen': 'Create backup',
  'Sicherung wiederherstellen': 'Restore backup',
  'Sicherung gespeichert.': 'Backup saved.',
  'Die Sicherung konnte nicht gelesen werden.': 'Could not read the backup.',
  'Die Sicherung konnte nicht gespeichert werden.':
      'Could not save the backup.',
  'Weitere Messwerte': 'More measurements',
  'PV-Erzeugung heute': 'Total solar generation today',
  'Technische Messwerte': 'Technical readings',
  'Wechselrichter-Abgabe heute': 'Inverter output today',
  'Wechselrichter-Abgabe gesamt': 'Total inverter output',
  'Netzfrequenz': 'Grid frequency',
  'Gerätename': 'Device name',
  'Firmware-Version': 'Firmware version',
  'PV-Eingang A: Leistung': 'PV input A power',
  'PV-Eingang A: Spannung': 'PV input A voltage',
  'PV-Eingang A: Energie heute': 'PV input A energy today',
  'PV-Eingang A: Energie gesamt': 'PV input A total energy',
  'PV-Eingang B: Leistung': 'PV input B power',
  'PV-Eingang B: Spannung': 'PV input B voltage',
  'PV-Eingang B: Energie heute': 'PV input B energy today',
  'PV-Eingang B: Energie gesamt': 'PV input B total energy',
  'PV-Leistung zum Messzeitpunkt': 'Solar power at the selected time',
  'Stromverbrauch heute': 'Electricity use today',
  'Netzbezug heute': 'Grid import today',
  'Einspeisung heute': 'Grid export today',
  'Autarkie (Schätzung)': 'Self-sufficiency (estimate)',
  'Eigenverbrauch (Schätzung)': 'Self-consumption (estimate)',
  'Netzbezug gesamt': 'Total grid import',
  'Einspeisung gesamt': 'Total grid export',
  'Haus gesamt': 'Total household energy',
  'Wechselrichtertemperatur': 'Inverter temperature',
  'Batteriespannung': 'Battery voltage',
  'Batteriestrom': 'Battery current',
  'Batterietemperatur': 'Battery temperature',
  'Batterie geladen gesamt': 'Total battery charge energy',
  'Batterie entladen gesamt': 'Total battery discharge energy',
  'Betriebszustand (Gerätecode)': 'Inverter status (device code)',
  'Demo-Szenario': 'Demo scenario',
  'Wechselhaft mit Akku': 'Variable sun with battery',
  'Sonnig ohne Akku': 'Sunny without a battery',
  'Bewölkt mit Netzbezug': 'Cloudy with grid import',
  'Abends mit Akku': 'Evening with battery',
  'Demo ansehen': 'View demo',
  'Demo mit Beispielwerten': 'Demo using sample data',
  'Gerätedaten': 'Device readings',
  'Sicherungsdatei': 'Backup file',
};
