# Underworld · Stadtbild und Spielwelt

Arbeitsstand vom 18.12.2026 auf `astra/c12-street-surfaces`. Kein Freigabestand.

## Los Angeles

Im gespeicherten Stand waren die Gebäudegruppen aller 16 Zellen leer. Die JSON-Datei enthielt 7.704 Gebäude ohne räumliche Ausdehnung. Der Neuaufbau mit importierten Modellen liefert 562 Gebäude, 3.057 Straßenobjekte, 96 Parkplätze und vier Nebenjobs. Der Generator prüft die benötigten Straßen- und Gebäudemodelle vor dem Schreiben. Eine Vorschau für eine Zelle überschreibt weder die gesamte JSON-Datei noch die Weltszene.

Die erste wiederhergestellte Fassung hatte 2.631 durchlässige und 12.846 unsichtbare Treffer im Vergleich zwischen sichtbarer und physischer Geometrie. Gebäude und ausgewählte Straßenobjekte nutzen jetzt gemeinsame statische Dreiecksformen aus dem sichtbaren Modell. Der Navigationsaufbau verwendet dieselben Formen. Schilder und Markisen sitzen an gefundenen Fassaden. Bushaltestellen lassen die Gehlinie frei.

Der letzte Geometrievergleich prüfte 299.600 Strahlenpaare von 18.725 Punkten aus. Beide Zähler lagen bei null. Der Test fordert zusätzlich belegte Stadtzellen und passende Gebäudegrundrisse. Die Grenzwerte blieben unverändert. Zaun, Zeitungskasten und Wandschild bestanden einzeln den strengen Export mit null Fehlern und null Warnungen.

## Übergreifende Änderungen

- Der Straßenbelag nutzt die projekteigenen Texturen für Asphalt und Gehwegplatten. Die Weltkoordinaten verbinden gedrehte Teilstücke. Fahrspuren, Fugen und Wasserfilm reagieren auf den Blickwinkel und den Nässewert. Die Markierungen bleiben erhalten.
- Die Fenster verwenden eine gemeinsame Materialvariante pro Modelloberfläche. Der Wechsel zwischen Tag und Nacht folgt den Lichtprofilen. Die Innenansicht ist ein Shadereffekt. Die Gebäude erhalten dadurch keine begehbaren Räume.
- Der Test über alle 32 Zellen fand passende Fenster an 481 von 562 Gebäuden in LA und 761 von 801 in New York. Dafür entstanden 22 bzw. 21 Materialvarianten einschließlich der Detailstufen. Die Zählung bezieht sich auf Gebäude mit mindestens einer ersetzten Glasfläche.
- Fußgänger halten beim Erscheinen Abstand und nutzen versetzte Gehlinien. Beim Rechtsabbiegen wechselt die Verkehrssteuerung am neuen Fahrstreifen zum nächsten Streckenabschnitt. Der alte Wechselpunkt hinter dem Fahrstreifen konnte Fahrzeuge zurück in die Kreuzung lenken.

## Negativkontrollen

| Schalter | Erwartete und beobachtete Wirkung |
|---|---|
| `UW_KIT_SABOTAGE=1` | Fehlendes Straßenstück beendet den Generator vor dem Schreiben mit Status 1 |
| `UW_COLLISION_SABOTAGE=1` | Entfernte Mülleimer-Kollisionen erzeugen 203 durchlässige Treffer und zwei fehlgeschlagene Prüfungen |
| `UW_SURFACE_SABOTAGE=1` | In beiden Städten erkennt der Test die fehlende Straßenoberfläche |

| `UW_WINDOWS_SABOTAGE=1` | Fehlendes Fenstermaterial löst je vier Fehler in beiden Städten aus |

## Teststand beim Zwischencommit

Der Test der offenen Welt in LA und die Tageszeitprüfung einschließlich der Fensterbeleuchtung bestehen. Der Linux-Export startet und läuft 300 Frames ohne gemeldeten Fehler. Der vollständige Testlauf scheiterte bei der Generierung der Waffenmodelle mit Status 137. Eine vollständige Freigabe und die Hardwareprüfung stehen aus.

## Vergleichsgrundlage

Rockstars [offizielle Galerie](https://www.rockstargames.com/VI/media/screenshots) zeigt in [Vice City 09](https://www.rockstargames.com/VI/_next/static/media/Vice_City_09.0~ng.c8ack3fp.jpg) die Straße unter einer Hochtrasse. Bemalte Pfeiler rahmen den Vordergrund. Leitungen, Schilder und kleinere Gewerbebauten leiten den Blick zu den Hochhäusern im Hintergrund. Für Brooklyn bieten sich eigene Orientierungspunkte und unterschiedlich gestaltete Erdgeschosse an. Die Referenzbilder sind nicht Bestandteil des Spiels.

Für den reproduzierbaren Materialvergleich erzeugen `Tests/tools/capture_city_windows.gd` und `Tests/tools/capture_street_surfaces.gd` feste Ansichten ohne Verkehr. Die Ausgabepfade werden mit `UW_CAPTURE_DIR` gesetzt. Software-Rendering auf llvmpipe erlaubt keine Aussage zur Bildrate auf Zielhardware.
