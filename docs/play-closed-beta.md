# Solaranlage closed beta

## Release

Use the **Closed testing** track and the regular Android ID **`de.klerx.solarlocal`**, target API **36**. Merge the reviewed changes from [#16](https://github.com/TKlerx/solar-local/pull/16) and [#19](https://github.com/TKlerx/solar-local/pull/19) into `dev` once they are ready. Tag the exact tested source and build its release App Bundle using the real upload key. Keep it as the candidate for subsequent promotion to Production. Use the next unused version code in Play Console. [Play release guide](https://support.google.com/googleplay/android-developer/answer/9859348) · [Android target API](https://support.google.com/googleplay/android-developer/answer/11926878)

Before uploading, run `python tool/check_android_notices.py build/app/outputs/bundle/release/app-release.aab`. The check verifies the bundled license texts and the Linux source URLs against the locked dependency versions. The app displays them under **Settings → Open-source licenses**.

In Play Console, create the app as **Solaranlage**. Add the tester email list or Google Group, enable the intended countries, and share the opt-in link after the release becomes available. For a newly registered personal account, keep at least 12 testers continuously opted in for 14 days before applying for production access. [Closed testing setup](https://support.google.com/googleplay/android-developer/answer/9845334) · [Personal account testing requirements](https://support.google.com/googleplay/android-developer/answer/14151465)

## Listing copy

| Field | Deutsch | English |
| --- | --- | --- |
| App name | Solaranlage | Solaranlage |
| Short description | Solarleistung, Batterie und Stromverbrauch im Heimnetz überwachen. | Monitor solar power, battery charge and energy use on your home Wi-Fi. |

**Deutsch**

Solaranlage zeigt die aktuellen Messwerte deiner RCT-Power- oder kompatiblen Huawei-Anlage im Heimnetz. Sieh PV-Erzeugung, Netzbezug und Einspeisung, Hausverbrauch und Batterieladung, soweit deine Anlage diese Werte liefert. Gespeicherte Messwerte kannst du im Verlauf ansehen oder als CSV exportieren. Mit dem integrierten Demo-Modus kannst du die App ohne Wechselrichter ausprobieren.

Optional zeichnet Solaranlage auf Android Messwerte auf, während du die App nicht verwendest. Dafür nutzt sie den Android-Standortzugriff, um den Namen und die Kennung deines bestätigten WLAN-Zugangspunkts zu prüfen, auch wenn die App geschlossen ist. Die WLAN-Daten bleiben auf deinem Gerät. Die App liest keine GPS-Koordinaten.

**English**

Solaranlage shows live readings from your RCT Power or compatible Huawei system on your home network. View solar power, grid import and export, home consumption, and battery charge where your system reports them. Browse recorded readings or export them as CSV. Use the built-in demo to try the app without an inverter.

On Android, you can choose to record readings while you are away from the app. Solaranlage uses Android location access to recognize your confirmed Wi-Fi name and access point identifier even when the app is closed. Wi-Fi identifiers stay on your device. The app does not read GPS coordinates.

**First beta release notes**

- **de-DE** · Lokale Live-Werte und Verlauf für RCT Power und kompatible Huawei-Anlagen. Optionale Hintergrundmessung im bestätigten Heim-WLAN.
- **en-US** · Local live readings and history for RCT Power and compatible Huawei systems. Optional background sampling on your confirmed home Wi-Fi.

## Background-location declaration draft

**Main purpose** · Solaranlage monitors local photovoltaic systems and builds a history of energy readings on the Android device.

**Feature requiring access** · Opt-in background recording for the inverter on the user's confirmed home Wi-Fi. A scheduled worker needs the current SSID and BSSID to check that the phone is connected to one of the access points explicitly approved for that inverter before contacting the saved local inverter address. The private IPv4 address alone cannot distinguish home from another network using the same address range. Android location access is required by the Wi-Fi information APIs the app uses for those identifiers in the background. If the permission is revoked or the access point cannot be verified, the worker skips the read. The app stores the confirmed identifiers locally and does not request GPS coordinates. Without access while the app is closed, this implementation cannot safely collect those readings to build a continuous history. Foreground readings remain available.

Google evaluates whether the declared feature justifies background location for the app's core purpose. The draft describes what the app does and the review outcome remains with Google. [Background-location declaration requirements](https://support.google.com/googleplay/android-developer/answer/9799150)

## App content and review evidence

- **Privacy policy URL** · Use the [public Solaranlage privacy policy](https://github.com/TKlerx/solar-local/blob/dev/PRIVACY.md) once #16 is merged into `dev`. Open the URL signed out and from **Settings → Help → Privacy policy** on the signed candidate. Confirm the Play listing support email and developer identity.
- **Data safety** · The audited code reads from local equipment and stores profiles, Wi-Fi identifiers and measurements on-device. There is no app account or analytics SDK. CSV exports and backups go to the destination the user selects. In Play Console, verify the collection and sharing answers against the exact release and its dependencies. The Play form generally excludes data that is only processed locally and user-initiated transfers may qualify for an exemption. [Data safety form](https://support.google.com/googleplay/android-developer/answer/10787469)
- **Mesh Wi-Fi** · With background recording enabled, connect to another access point and select **Add current access point** in Settings. Confirm the Wi-Fi name and access point ID after a successful inverter read. Under **Saved inverters**, remove one access point to revoke its approval. Removing the last one disables background recording for that inverter.
- **App access instructions** · No app account is required. **View demo** from the start screen shows sample readings without local hardware. The background recording setting is available after a successful connection to a supported local inverter or gateway. The review video demonstrates that path with an Android device on the test LAN. [App content guidance](https://support.google.com/googleplay/android-developer/answer/9859455)
- **Other App content fields** · The app contains no ads. Complete the content rating questionnaire and confirm the intended audience, store contact email and countries when creating the app entry. [App content guidance](https://support.google.com/googleplay/android-developer/answer/9859455)
- **Store assets** · Supply a 512 × 512 icon, 1024 × 500 feature graphic, and at least two phone screenshots. Use demo data or a synthetic test installation so the listing reveals no private plant or network details. [Play asset specifications](https://support.google.com/googleplay/android-developer/answer/9866151)

### Record the Android review video

Use a physical Android test phone and a dedicated test access point with an inverter or LAN simulator reachable from it. Use a fresh install or reset location access for the app. Avoid private Wi-Fi names, serial numbers and readings. Aim for 30 seconds. Keep the system permission screens and the app disclosure legible.

For a synthetic test without enabling Modbus on a real inverter, run `dart run tool/emma_test_server.dart 192.168.1.50` on the test computer. Replace the example with the computer's own private IP on the test LAN. Leave the simulator running. On the phone, choose **Huawei SUN2000 → Via Huawei EMMA** and enter that IP and the port printed by the tool. Keep the simulator on the local network.

| Time | Show |
| --- | --- |
| 0–5 s | A successful live reading, followed by **Settings → Devices and connections → Record in the background**. |
| 5–17 s | The app’s Wi-Fi and location disclosure, Android's foreground location prompt, then **Allow all the time** in Android's permission settings. |
| 17–22 s | Confirmation of the test Wi-Fi and pressing Home to leave Solaranlage in the background. |
| 22–30 s | Cut after a scheduled run. Reopen History and point to a timestamp from the period when the app was in the background. Label the elapsed time. |

Upload the recorded clip to a reviewer-accessible link and verify it while signed out. A real scheduled background sample and the separate wrong-Wi-Fi case still need to be verified on a phone. [Video requirements](https://support.google.com/googleplay/android-developer/answer/9799150#video)

## Tester instructions

1. Open the closed track opt-in link with the invited Google account and install Solaranlage from Google Play.
2. Select your own inverter or use **View demo**. For Huawei, enable local Modbus TCP and follow the [inverter setup guide](supported-inverters.md).
3. After a successful live read, enable background sampling, grant permissions and confirm the test Wi-Fi. Leave the app in the background. Check for a sample after a scheduled run, which Android can delay.
4. Switch to a second Wi-Fi while the app stays in the background and check that no new sample appears for that interval. Test pausing or removing the confirmed network as well.
5. Report Android version, inverter model, connection mode, and what you observed. Omit IP addresses, SSIDs, access point identifiers and serial numbers.
