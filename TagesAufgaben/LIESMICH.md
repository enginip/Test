# TagesAufgaben

Eine kleine Aufgaben-App für Windows. Sie sitzt **unten rechts in der Taskleiste** (neben der Uhr).
Das runde Symbol zeigt, wie viele Aufgaben **noch offen** sind. Sind alle erledigt, wird es grün mit ✓.

## Installieren (einmalig)
1. Den Ordner `TagesAufgaben` irgendwohin kopieren, wo er bleiben kann, z. B. `C:\Users\<Name>\TagesAufgaben`.
2. Doppelklick auf **`Installieren.bat`**.
   - Das legt eine Verknüpfung auf dem Desktop und im Startmenü an.
   - Ab jetzt startet die App **automatisch mit Windows**.

Kein Python und keine Zusatzprogramme nötig, nur das in Windows eingebaute PowerShell.

## Benutzen
- **Aufgabe hinzufügen:** oben eintippen und **Enter** drücken.
- **Erledigt:** Aufgabe anklicken, dann bekommt sie einen Haken und die Uhrzeit.
- **Ändern / Löschen:** Rechtsklick auf die Aufgabe (oder `F2` / `Entf`).
- **Verlauf:** zeigt alle erledigten Aufgaben, sortiert nach Tagen.
- **Immer vorne:** das Fenster bleibt über allen anderen Fenstern.
- **Fenster schließen (X) oder `Esc`:** die App läuft weiter. Ein Klick auf das Symbol unten rechts öffnet sie wieder.
- **Ganz beenden:** Rechtsklick auf das Symbol und dann *Beenden*.

**Jeden Tag:** Was gestern erledigt wurde, verschwindet aus der Liste und steht dann im Verlauf.
Was noch nicht erledigt ist, bleibt stehen, z. B. mit „(seit 03.12.)“.

## Symbol immer sichtbar machen
Windows versteckt neue Symbole manchmal hinter dem kleinen Pfeil **^**.
So bleibt es immer sichtbar: **Einstellungen → Personalisierung → Taskleiste → Andere Symbole der Taskleiste**,
dort *Windows PowerShell* einschalten. Oder das Symbol mit der Maus aus dem Pfeil-Menü auf die Taskleiste ziehen.

## Daten
Die Aufgaben werden hier gespeichert: `%APPDATA%\TagesAufgaben\aufgaben.json`

## Entfernen
Doppelklick auf `Deinstallieren.bat`. Das entfernt die Verknüpfungen, deine Aufgaben bleiben aber gespeichert.
