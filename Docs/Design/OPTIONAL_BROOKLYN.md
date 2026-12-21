# Nebenaufträge in Brooklyn · DRAFT zur Prüfung durch Bärbel

19.12.2026 · T-OW-14 bis 17 / T-MIS-06. Alle Zahlen, Texte und Abzweigungen sind Entwürfe. Die Bezeichnungen in `jobs` dienen dem Speichern. Das Ende einer Reihe ändert keine Kennung der Hauptgeschichte.

## Zwei Geldtransporte vor den Banken

Nach M06 bieten die Filialen am nördlichen und südlichen Rand von Downtown zu unterschiedlichen Konditionen Geldübergaben an. Vorbeigehen bleibt folgenlos. Erst die Interaktion zu Fuß am Bankaufgang startet einen Überfall. Die erste Tasche liegt beim Geldtransport. Beim Alarm beginnt die Polizeisuche. Mit einer Tasche kann Jason sofort fliehen. Für die zweite muss er unter Zeitdruck zum anderen Ende des Wagens zurück, woraufhin eine zusätzliche Einheit ausrückt. Die größere Filiale hat die längere Sperrzeit und die höhere Alarmstufe. Das Risiko soll auch bei späterer Wiederholung eine Entscheidung bleiben.

Das GPS zeigt den Übergabeort, die Anzeige trennt mitgeführte Beute vom verfügbaren Geld. Erst nach abgeschüttelter Fahndung gibt es dort Geld. Wer ohne Tasche wegläuft, stirbt, verhaftet wird oder zu lange braucht, erhält nichts. Unterbrechung vor der Auszahlung verwirft die laufende Flucht. Nach Erfolg bleiben Betrag, Auftragskennung und Sperrzeit der einzelnen Filiale bei erneutem Laden erhalten. Die M09-Filiale, ihre Crew und das gepanzerte Fahrzeug sind davon unabhängig. Begehbare Bankhallen und Tresore erfordern einen eigenen Umbau der bisherigen geschlossenen Gebäudekollision.

## Eine offene Rechnung · Dealer-Reihe

Einstieg nach M08. Die Bodega liefert an mehrere kleine Geschäfte; nach einem Überfall fehlt eine Tasche mit der Wochenabrechnung. Der Kontakt möchte herausfinden, wer seine Leute unter Druck setzt. Die Entscheidung für Bargeld oder für eine zuverlässige Verbindung zieht sich durch die Reihe.

1. `dealer_01` – Die Tasche finden, zu Fuß untersuchen und zurückbringen. Der Dealer erklärt, warum die Beträge nicht stimmen. Das nächste Treffen liegt am Wasser.
2. `dealer_02` – Ein eingeschüchterter Bote sitzt am Kai fest. Die Wachen vertreiben und den Boten vor Ablauf der Frist erreichen. Der Bote verrät die zweite Adresse. Bei einem Fehlschlag bleibt das erste Gespräch gespeichert.
3. `dealer_03` – Eine letzte Lieferung an die lokale Kundschaft oder einen weiter entfernten Abnehmer. Der nahe Kontakt bietet weniger Geld und übernimmt später kleinere Lieferungen. Die lange Strecke hat mehr Ertrag und erhöhtes Risiko. Beide Abschlüsse öffnen `gang_ops`.

Nun können zwei Standorte rivalisierender Gangs unabhängig übernommen werden. Übernahme und Verteidigung liefern begrenzte Warenbestände. Verkäufe benötigen einen Bestand, Abholung und eine erfolgreiche Übergabe. Bestand und Geld werden zusammen gespeichert. Neue Lieferungen erfordern aktive Aufträge. Der Hauptstory-Vertrag aus M08 bleibt unverändert.

## Die zweite Schicht · Garagenreihe

Ab M06 ist ein zweiter Zugang am Garagenhof verfügbar. Das Taxi bleibt ein eigener Auftrag. Die Werkstatt sammelt ihre Fahrzeuge nach einer missglückten Auslieferung wieder ein.

1. `garage_01` – Den vermissten Arbeitswagen finden und zurückbringen. Bei Totalschaden bleibt die Bergung wiederholbar.
2. `garage_02` – Den beschädigten Pickup mit Werkzeug aus dem Lager wieder fahrbereit machen und mit genügend Restgesundheit abliefern.
3. `garage_03` – Die reparierte Sportversion auf einer Route mit mehreren Kontrollpunkten unter Zeitdruck vorführen. Die Werkstatt überlässt Jason den Zugriff auf beide Sonderfahrzeuge (`special_garage`).

An der Garage stehen ein schneller dunkelroter Hecktriebler (`special_muscle`) und ein belastbarer Allrad-Pickup (`special_pickup`) zur Auswahl. Die Basis ist jeweils ein eigenes Spielmodell. Pro Variante darf es nur ein Exemplar geben. Nach einem Totalschaden oder einer neuen Sitzung kann der Spieler den Wagen wieder an der Garage abholen.

### Spielablauf · DRAFT 20.12.2026

Hof auf der Ostseite der Straße gegenüber dem Taxistand. Die drei Etappen beginnen bewusst zu Fuß. Den Lieferwagen nach Norden in die markierte Bucht fahren, anhalten, aussteigen und übergeben. Beim Pickup vor Ort zwischen einer provisorischen Reparatur für 600 Dollar und dem Umweg zum Werkzeugkasten für 900 Dollar wählen. Mit dem Werkzeug ist auch die Reserve bei weiteren Schäden größer. Die letzte Fahrt führt im Coupé durch drei Messpunkte nach Norden zur Abnahme für 1.250 Dollar. Zeitablauf, Totalschaden, zu wenig Restzustand oder Verlust der Kontrolle über den Wagen verhindern die Auszahlung. Erst die Zusage bei der Abnahme schreibt das Ergebnis ins laufende Profil. Frühere Etappen bleiben erhalten. Die Kennung `garage_03` schaltet beide Ausgaben frei. Erneute Abholung ist kostenlos und bringt kein Geld. Position und Verschleiß werden nur innerhalb der Sitzung simuliert.

## Spontane Begegnungen in beiden Städten

Tagsüber brauchen liegen gebliebene Fahrer Hilfe, spätabends muss eine letzte Lieferung noch vor Ladenschluss eintreffen. Nur in geladenen Straßen anbieten. Bei Annahme wird der bestehende Zielkanal für Nebenaufträge genutzt. Angebote verfallen bei Wegfahrt oder Zeitablauf. Während einer Mission, Taxifahrt, Fahndung oder Wiederbelebung pausieren die Angebote.

## Abnahme

Eingabe und Fahrzeugwechsel, GPS, Timer, regulärer Schaden, verlorene Beute und Wiederholen prüfen. Gesondert nachweisen: Speicherfehler, Profilwechsel, Laden nach jeder abgeschlossenen Etappe, keine zusätzliche Zahlung, kein verlorener Bestand, keine doppelten Fahrzeuge. Für den Durchspieltest alle Angebote auch auslassen und den nächsten Storymarker prüfen. Die technische Prüfung mit versetzten Figuren ersetzt die Fahrprobe und Bildabnahme nicht.
