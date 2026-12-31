# FAQ und Probleme

[English](FAQ.md) · [Français](FAQ.fr.md) · **Deutsch** · [Español](FAQ.es.md) · [Italiano](FAQ.it.md) ·
[Português](FAQ.pt.md)

## Wo ist das Log?

`FTL_HS.log`, unter Windows im FTL-Ordner und unter Linux in dessen `data`-Ordner. Es wird bei jedem Start von FTL
neu geschrieben, kopiere es also gleich nach einem Problem. Zeilen der Mod beginnen mit `[AP`.

Wenn du ein Problem meldest, häng diese Datei an und sag, was du gerade gemacht hast.

## Slipstream meldet „Patching failed"

Die Mod braucht [ftlman](https://github.com/afishhh/ftlman/releases/latest), mit dem Slipstream Mod Manager geht
sie nicht: Sie nutzt Patch-Befehle, die nur ftlman kennt. Installiere die Mods mit ftlman wie in der Anleitung für
[Windows](Setup-Windows.de.md) oder [Linux](Setup-Linux.de.md).

## Das Verbindungsfeld fehlt

Hyperspace ist nicht geladen, oder die Mod wurde nicht angewendet. Prüfe, ob oben rechts im Hauptmenü `HS-1.23.1`
steht. Wenn nicht, wende die Mods in ftlman erneut an (Hyperspace zuerst). Unter Linux starte das Spiel über
Steam, nicht mit `FTL.amd64`.

## Das Feld ist da, aber die Verbindung klappt nie

Meistens ist die `Hyperspace.dll` (oder `.so`) die offizielle und nicht die von Archipelago. Das Log sagt es dir:
Es sollte `[AP-net] network module present` enthalten. Kopiere die Archipelago-Bibliothek noch einmal in den
Spielordner. Ein Klick auf Apply in ftlman kann die offizielle zurücklegen.

## „No slot by that name on this server"

Der Slot-Name muss genau dem im YAML entsprechen, Großbuchstaben eingeschlossen.

Das Feld kann keine Umlaute oder Zeichen wie `!` oder `@` tippen. Halte Slot-Name und Raum-Passwort bei Buchstaben,
Ziffern und Leerzeichen.

Gib den Port im Feld Port ein, nicht hinter der Adresse: `archipelago.gg` und `38281`, nicht
`archipelago.gg:38281`.

## „The server is not answering"

Prüfe Adresse und Port. Bei einem Raum auf archipelago.gg ändert sich der Port, wenn der Raum einschläft und wieder
aufwacht: Schau noch einmal auf die Seite des Raums.

## Ich habe das Raum-Passwort geändert, aber das alte geht noch

Ein Raum, der aus demselben Seed neu gestartet wird, behält sein altes Passwort. Gib `/option password <neues
Passwort>` in der Server-Konsole ein, um es zu ändern.

## Das Spiel will mein Profil löschen

Du bist einem anderen Seed beigetreten als beim letzten Mal. Siehe
[The seed has changed](Playing.de.md#the-seed-has-changed). Dein normales FTL-Profil wird nie angefasst, nur das von
Archipelago, und eine datierte Kopie bleibt daneben liegen.

## Ich habe gewonnen, aber nichts wurde gesendet

- Hast du die Run gestartet, während du mit diesem Seed verbunden warst? Eine Run, die vor dem Verbinden gestartet
  oder unter einem anderen Seed gespeichert wurde, zählt nicht. Die Mod sagt es beim ersten Sprung.
- Hat dir Archipelago dieses Schiff gegeben? FTL kann ein Schiff von selbst freischalten, und eine Run damit zählt
  nicht. Der Hangar markiert es mit NOT RECEIVED und die Mod sagt es zu Beginn der Run.
- Verlangt der Seed Siege auf Normal oder Schwer? Ein leichterer Sieg zählt nicht für das Ziel.
- Hast du mit diesem Layout schon gewonnen? Jeder Sieg braucht ein anderes Layout (Kestrel A und Kestrel B zählen
  als zwei).
- Braucht der Seed Archive? Das Ziel wartet, bis du genug davon hast.

## Ich habe einen AP STORE verlassen, ohne ein Paket zu kaufen

Es ist nicht verloren. Ein nicht gekauftes Paket bleibt im Shop und kommt in einem späteren AP STORE wieder. Mit
**Archipelago Shop per Ship** kommt es in einem AP STORE eines Schiffs wieder, zu dem es gehört.

## Wie viele Layouts gibt mir Layouts in the Seed?

Es ist die Gesamtzahl der Layouts, die du fliegen kannst, dein Start-Layout und der Kestrel Cruiser A
eingeschlossen. Mit 7 bekommst du diese beiden und 5 weitere, zufällig gezogen. Ein Typ B oder C kommt immer mit dem
Typ A seines Schiffs.

## Ich habe einen Typ B (oder C) bekommen, aber er bleibt gesperrt

FTL öffnet ein Schiff im Hangar über seinen Typ A, also wartet ein Typ B oder C auf den Schlüssel seines Schiffs:
Der Hangar und die Seite **Ships** des Dashboards markieren ihn mit NEEDS TYPE A, und eine Run damit zählt noch
nicht. Sobald der Schlüssel kommt, gehört das Layout dir. Der Schlüssel ist im Seed, irgendwo in der Multiworld:
Frag nach einem Hinweis, wenn es zu lange dauert. Mit **Layout Unlocks** auf `independent` braucht ein Typ B oder C
keinen Schlüssel.

## Zählt ein Progressive-Upgrade für alle Schiffe?

Ja, standardmäßig: Ein „Progressive Shields" verbessert die Schilde all deiner Schiffe. Mit **Progressive Upgrades
per Ship** gehört jedes Upgrade einem Schiff („Kestrel Cruiser: Progressive Shields") und zählt für alle seine
Layouts.

## Ich habe ein Progressive bekommen, aber das System bleibt gesperrt

Ein Progressive erhöht, wie weit ein System ausgebaut werden kann, seine Blaupause schaltet es frei. Das sind zwei
Gegenstände, du kannst also Stufen vor dem System selbst bekommen. Schalte **Progressive Unlocks the System** ein,
dann schaltet das erste Progressive auch das System frei.

## Steam hat FTL auf 1.6.14 zurückgesetzt (Windows)

Ein Steam-Update kann den Wechsel auf 1.6.9 rückgängig machen. Installiere Hyperspace mit ftlman neu, klick auf
Apply und kopiere die Archipelago-`Hyperspace.dll` noch einmal.

## Ich habe FTL von Epic Games (Windows)

ftlman kann die Epic-Version von FTL nicht auf 1.6.9 umstellen, die einzige Windows-Version, auf der Hyperspace
läuft. Richte FTL 1.6.9 selbst ein, nach [der Anleitung von Hyperspace](https://github.com/FTL-Hyperspace/FTL-Hyperspace),
und folge dann wie gewohnt der Windows-Anleitung.

## Welche Hyperspace-Datei brauche ich?

Unter Windows nur `Hyperspace.dll`. Die Dateien `Hyperspace.1.6.12.amd64.so` und `Hyperspace.1.6.13.amd64.so` des
Releases sind für Linux: 1.6.13 für die Steam-Version, 1.6.12 für GOG und Humble.

## Die Konsole geht auf einer AZERTY-Tastatur nicht auf

Hyperspace öffnet seine Konsole mit der Taste `\` und liest die Taste selbst, nicht das Zeichen. Auf einer
französischen Tastatur ist `\` AltGr+8, für das Spiel also die Taste `8`, und die Konsole geht nie auf. Gib der
Konsole unter **Options**, **Controls** eine andere Taste (Einfg geht gut). Sie wird als `console=` in
`settings.ini` gespeichert.

## Das Spiel hängt im Ladebildschirm

Ein bekanntes Hyperspace-Problem mit einem Profil, das angelegt, aber nie gespielt wurde. Lösche `ae_prof.sav` und
alle `hs_*_prof.sav` aus dem Speicherordner (nachdem du eine Kopie gemacht hast) und starte neu.

## Meine Freischaltungen verschwinden zwischen zwei Sitzungen

Steam Cloud ist noch an, oder die Mods wurden ohne Hyperspace angewendet.

## Mein Durchgang ist weg, nachdem FTL gewaltsam beendet wurde

FTL löscht den Spielstand des Durchgangs, wenn du auf Fortsetzen klickst, und schreibt ihn beim nächsten Sprung oder
bei Speichern und Beenden neu. Wird das Spiel vorher beendet (Absturz, Task-Manager, Stromausfall, auch während
Speichern und Beenden), ist der Durchgang verloren. So funktioniert FTL, die Mod kann daran nichts ändern, und bereits
gesendete Checks und Gegenstände bleiben auf dem Server.

## Fasst die Mod meinen normalen FTL-Spielstand an?

Nein. Die Mod spielt auf ihrem eigenen Profil, den `hs_ap_*`-Dateien im Speicherordner (`hs_ap_prof.sav`,
`hs_ap_continue.sav`). Es fängt leer an, weil Archipelago dir deine Schiffe und Freischaltungen gibt, und sie
schreibt nie in `ae_prof.sav` oder `continue.sav`. Der Spielstand der Multiworld, die du beendet hast, bleibt für das
nächste Mal liegen, und deine normalen Runs sind dort, wo du sie gelassen hast.

## Wie komme ich zurück zum normalen FTL?

Unter Windows öffne ftlman, stell das Menü **Hyperspace** auf **None**, nimm bei allen Mods den Haken weg und klick
auf **Apply**. ftlman baut die Original-Spieldaten neu und legt deine ursprüngliche `FTLGame.exe` zurück. Unter Linux
nimm **Spieldateien auf Fehler überprüfen** in Steam (Rechtsklick auf FTL, **Eigenschaften**, **Installierte
Dateien**). Deine normalen Spielstände wurden nie angefasst, siehe oben. Um wieder Archipelago zu spielen, folge der
Anleitung ab dem Hyperspace-Schritt: 1.23.1 wählen, die Mod anhaken, Apply, und die Archipelago-Bibliothek noch
einmal kopieren.

## Kann ich in meiner Sprache spielen?

Ja: Englisch, Französisch, Spanisch, Deutsch, Italienisch und Portugiesisch. Die Mod folgt der Sprache von FTL oder
der Option `mod_language` in deinem YAML. Namen von Gegenständen und Locations bleiben auf Englisch, weil alle
Spieler und Tracker sie teilen.

## Kann ich andere Mods dazu nutzen?

Oft ja, und der Archipelago-Spielstand ist getrennt, deine üblichen Spielstände sind also sicher. Denk daran, dass
alles, was eine andere Mod hinzufügt, nicht im Seed ist: Ihre Schiffe senden keine Checks und ihre Siege zählen nicht,
ihre Waffen und Drohnen sind in den Shops nicht gesperrt, und eine Mod mit neuen Crew-Rassen macht die Checks für das
erste Crewmitglied seltener (ein zufälliger Rekrut ist seltener die Rasse, die du brauchst). Eine Mod, die Ereignisse
oder Shops ändert, kann sich mit dem AP STORE beißen, und manche eigenen Sektoren gehen kaputt. Probier eine Mod zuerst
mit einem kurzen Seed, und wenn etwas explodiert, entferne diese Mod und starte eine neue Run: `FTL_HS.log` nennt
meistens den Schuldigen.
