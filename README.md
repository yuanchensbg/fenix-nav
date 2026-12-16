# Fenix Nav

Auto-Navigation direkt auf der **Garmin fēnix 8** – Abbiegepfeile im Google-Maps-Stil (auch Y-Gabelungen,
Kreisverkehre mit Ausfahrtnummer, Autobahnausfahrten), Spurempfehlung, Meter bis zur Abbiegung, Ankunftszeit,
**Live-Verkehr** mit Stau-Alternativen und eine **mitdrehende Karte** (hell, dunkel oder Satellit, zoombar).

Die Uhr rechnet selbst (GPS, Route verfolgen, neu berechnen). Routen, Verkehr und Karten kommen von **TomTom**,
über das Internet des Handys – die Garmin-Connect-App erledigt das im Hintergrund. Keine eigene iPhone-App, kein Mac.
Kostenlos (TomTom-Gratiskontingent: 2.500 Abfragen und 50.000 Kartenkacheln pro Tag, ohne Kreditkarte).

Open Source, MIT-Lizenz.

## Einrichten (einmalig)

1. **TomTom-Schlüssel:** auf <https://my.tomtom.com> kostenlos registrieren → *Keys* →
   den vorhandenen Schlüssel kopieren.
   **Für China (optional):** auf <https://console.amap.com> mit chinesischer Handynummer registrieren,
   als 个人开发者 verifizieren → *应用管理* → *创建新应用* → *添加Key* → Dienstplattform **Web服务** → Schlüssel kopieren.
2. **App auf die Uhr:** als Beta-App über den Connect IQ Store (siehe „Updates“) – oder per USB:
   `FenixNav.prg` nach `GARMIN\APPS` kopieren.
3. **Einstellungen:** iPhone → **Connect IQ**-App → *Geräte* → fēnix 8 → *Meine Apps* → **Fenix Nav** →
   *Einstellungen*:
   * *TomTom-Schlüssel* einfügen (und für China den *AMap-Schlüssel*)
   * *Kartendienst*: **Automatisch** = in Festland-China AMap, sonst TomTom (Hongkong, Macau, Taiwan = TomTom)
   * *Favorit 1–6*: `Name = Adresse`, z. B. `Zuhause = Getreidegasse 9, Salzburg`
   * *Ziel*: eine Adresse oder ein Ort (z. B. `Hofer Salzburg`) – die Uhr startet die Navigation sofort.

## Bedienung

| Taste | Abbiegeansicht | Karte |
|---|---|---|
| **START** | Menü (Ziel wählen, Kartentyp, 3D-Schrägansicht, Ausrichtung, beenden) | Menü |
| **UP / DOWN** | Karte öffnen | hinein- / herauszoomen |
| **BACK** | App verlassen | zurück zur Abbiegeansicht |
| Display antippen | Ansicht wechseln | Ansicht wechseln |

* **Beim Start:** *Auto* oder *Zu Fuß* wählen (später im Menü unter *Unterwegs* änderbar).
  Auto = Karte dreht mit der Fahrtrichtung (GPS), auch an der Ampel; Zu Fuß = Karte dreht mit dem Kompass der Uhr,
  Fußwege-Route, näherer Zoom, keine Verkehrsprüfung.
* **Schnellere Route bei Stau:** alle 3 Minuten prüft die Uhr die Verkehrslage. Ist eine Alternative mindestens
  2 Minuten schneller, vibriert sie: **START** = neue Route, **BACK** = bleiben (verschwindet nach 20 s).
* **Falsch abgebogen:** nach wenigen Sekunden neue Route.
* Die Karte geht auch ohne Navigation (Menü → *Karte anzeigen*).
* **Demo-Fahrt mit Karte** (Salzburg, TomTom) und **Demo-Fahrt China** (Shanghai, AMap) fahren eine echte Route
  automatisch ab – beide funktionieren von überall, ideal zum Testen der Schlüssel.
* **China (AMap):** Route, Pfeile, Kreisverkehr-Ausfahrt, Verkehrsfarben, alle 3 Minuten Verkehrsprüfung mit
  Angebot einer schnelleren Route. Keine Spurpfeile, keine Ampel-Countdowns, kein Satellit von AMap
  (Satellit kommt dann von TomTom). Karte maximal Zoom 17. Koordinaten werden automatisch zwischen GPS (WGS-84)
  und dem chinesischen System (GCJ-02) umgerechnet.
* Ohne Handyverbindung laufen die Pfeile auf der geladenen Route weiter; neue Routen, Verkehr und Karte fehlen dann.

## Updates (schnell)

Am Laptop eine Zeile – baut, erhöht die Version und stellt das Paket auf GitHub:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tools\release.ps1 -Notes "was sich geändert hat"
```

Dann am **iPhone**:

1. Paket laden: <https://github.com/yuanchensbg/fenix-nav/releases/latest/download/FenixNav.iq>
2. <https://apps-developer.garmin.com> → *Fenix Nav* → *Neue Version hochladen* → Datei wählen → Senden
3. Im selben Dashboard bei *Fenix Nav* → *Download* → Uhr bestätigen → *Erlauben* – die Uhr bekommt die App beim nächsten Sync über die Connect IQ-App

Die erste Veröffentlichung: auf der Entwicklerseite *App hochladen* → `FenixNav.iq` wählen → als **Beta-App**
markieren (nur für das eigene Garmin-Konto sichtbar, keine Prüfung durch Garmin).

## Entwickeln

* Connect IQ SDK ≥ 8 und Entwicklerschlüssel `%USERPROFILE%\Garmin\developer_key.der`
  (immer denselben verwenden – sonst nimmt der Store keine Updates an; sicher aufbewahren).
* Einzelnes Uhrmodell bauen: `tools\build.ps1 -Device fenix847mm` → `watch\bin\FenixNav-fenix847mm.prg`
* Demo-Build (startet die Demo selbst): `tools\build.ps1 -Test`

| Datei | Inhalt |
|---|---|
| `watch/source/Tom.mc` | TomTom-Adressen, Routen-URL, Abbiegeschritte und Spuren aus der Antwort |
| `watch/source/Amap.mc` | China: Dienstwahl, AMap-Suche/Route/Karte, GCJ-02-Umrechnung, AMap-Routen-Dekoder |
| `watch/source/Guide.mc` | Route dekodieren, GPS auf die Route legen, nächste Abbiegung, Neuberechnung, Verkehr, Alternativen |
| `watch/source/MapTiles.mc` | Kartenkacheln laden und gedreht zeichnen |
| `watch/source/NavView.mc` | Abbiegeansicht, Karte, Hinweise |
| `watch/source/Icons.mc` | Pfeile, Gabelungen, Kreisverkehre, Spurpfeile |
| `watch/source/NavDelegate.mc` | Tasten und Menü |
| `ios/` | ältere iPhone-App mit Google Navigation SDK (braucht Mac + Xcode; nicht mehr nötig) |

## Grenzen

* Kein echtes 3D: die Schrägansicht staucht die Karte, Gebäude bleiben flach.
* Karte und Spurdaten von TomTom, nicht Google.
* Akku: GPS dauerhaft an – ähnlich wie eine GPS-Aktivität.
* Getestet nur auf echten Fahrten (kein Simulator); bitte Fehler melden.
* Vor öffentlicher Verbreitung die TomTom- und AMap-Nutzungsbedingungen prüfen.
* AMap-Straßennamen sind chinesisch – ob die Uhr chinesische Zeichen anzeigt, hängt von der Firmware/Sprache ab.
* Ob Garmin Connect in China die Internetanfragen der Uhr weiterleitet, ist ungetestet.
