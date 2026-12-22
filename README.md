# UNDERWORLD – THE AMERICAN DREAM (spielbarer Stand)

Stand: **22.12.2026**

Das ist das ganze Spiel, nicht die Demo: Geschichte, offene Welt in Los Angeles und New York.
Es ist noch in Entwicklung und nicht fertig poliert.

## Windows 10/11

**Mit einem Befehl:** Windows-Taste drücken, `cmd` eintippen, Enter. Dann diese Zeile einfügen:

```bat
curl -L -o underworld.zip https://github.com/clarityosbaerbelwesterop-gif/UNDERWORLD-The-American-Dream/archive/refs/heads/agents/claude-code-spiel.zip && tar -xf underworld.zip && cd UNDERWORLD-The-American-Dream-agents-claude-code-spiel && SPIEL_STARTEN.bat
```

**Oder von Hand:** [ZIP herunterladen](https://github.com/clarityosbaerbelwesterop-gif/UNDERWORLD-The-American-Dream/archive/refs/heads/agents/claude-code-spiel.zip), alles entpacken, `SPIEL_STARTEN.bat` doppelklicken.

Meldet Windows „Der Computer wurde durch Windows geschützt“: „Weitere Informationen“ > „Trotzdem ausführen“.
Das Spiel ist noch nicht signiert.

Später wieder starten: im selben Ordner `SPIEL_STARTEN.bat` doppelklicken.

## Linux (auch auf dem Grafikkarten-Server)

```bash
git clone --depth 1 --single-branch -b agents/claude-code-spiel https://github.com/clarityosbaerbelwesterop-gif/UNDERWORLD-The-American-Dream.git underworld && cd underworld && ./spiel_starten.sh
```

## Gut zu wissen

- Du brauchst eine Grafikkarte mit Vulkan und etwa 2,5 GB freien Platz.
- Der erste Start dauert etwas länger, weil die großen Dateien einmal zusammengesetzt werden.
- Deutsch einstellen: Settings > Language > Deutsch.
- Steuerung und Hilfe stehen in `LIES_MICH.txt`, die Lizenzen in `LIZENZEN.md`.
