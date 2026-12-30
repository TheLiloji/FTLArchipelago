# Giocare con Multiverse

[English](Multiverse.md) · [Français](Multiverse.fr.md) · [Deutsch](Multiverse.de.md) · [Español](Multiverse.es.md) ·
**Italiano** · [Português](Multiverse.pt.md)

La mod funziona anche con **FTL: Multiverse 5.5.1**. Le sue navi sostituiscono quelle del gioco base, e anche i
suoi settori hanno beacon ARCHIPELAGO. È lo stesso `ftl.apworld`: un giocatore Multiverse e uno del gioco base
possono stare nello stesso multiworld.

## Installazione

Segui la guida di installazione ([Windows](Setup-Windows.it.md), [Linux](Setup-Linux.it.md)) con una sola
modifica: in ftlman, spunta le mod in quest'ordine, poi clicca su **Apply**.

1. Multiverse **Assets** (5.5)
2. Multiverse **Data** (5.5.1)
3. **ArchipelagoFTL**

Usa la versione Multiverse della mod: la release il cui nome finisce con `-mv`, come `v0.5.0-mv.1`. Hyperspace
resta alla 1.23.1, come nella guida.

> [!IMPORTANT]
> Prima di **Apply**, controlla che il menu **Hyperspace** di ftlman indichi **1.23.1**, non «None». Multiverse parte
> anche senza, ma mancano testi e immagini. Poi copia di nuovo la `Hyperspace.dll` (Windows) o il `.so` (Linux) della
> release: Apply li sostituisce ogni volta.

Multiverse e il gioco base condividono il profilo di FTL. Se giochi a entrambi, o a più seed, salva la cartella
`FasterThanLight` prima di cambiare (vedi «Proteggere i salvataggi» nella guida).

## Il tuo YAML

Attiva **Multiverse**. Nell'Options Creator è il primo gruppo.

- Inizi sempre con il **MV Kestrel Cruiser**: Starting Ship viene ignorato.
- **Layouts in the Seed** pesca tra le 55 navi di Multiverse e le loro configurazioni. Tutte le altre navi
  arrivano come oggetti Archipelago, come nel gioco base.
- **Victory Layouts** usa i nomi di Multiverse, come «Union Cruiser B». Una nave con lo stesso nome di una del
  gioco base si scrive con «(MV)», come «Kestrel Cruiser (MV)».
- **Shop Weapons** e **Shop Drones** arrivano fino a 37 e 14: tante delle 120 armi e dei 25 droni di Multiverse
  vengono estratte a caso e distribuite da Archipelago, le altre restano in vendita nei negozi. **Shop Augments**
  può prendere tutti i 22 potenziamenti di Multiverse.
- **Multiverse Achievement Checks** aggiunge 26 obiettivi di Multiverse (Accomplishments e Special Events) come
  check. Contengono solo riempitivi o trappole, perché alcuni sono lunghi o rari.
- **Multiverse Ending Checks** (disattivato di default): ogni finale manda un check. Il Flagship e il vero finale
  sono check normali, Nexus, HER, The One Who Rhymes, Chaos e il furto reale contengono solo riempitivi.
- **Multiverse Ship Quest Checks** (disattivato di default): finire la missione che sblocca una nave di Multiverse
  manda un check per quella nave. Solo riempitivi, la nave arriva sempre da Archipelago.

Le partite Multiverse sono più lunghe di quelle del gioco base: conta più tempo di quello indicato dai preset.

## Cosa cambia nel gioco

- I finali di Multiverse contano come vittorie, non solo la nave ammiraglia.
- Le varianti di una razza in Multiverse (Zoltan Monk, Separatist Engi, Lanius Welder...) contano per il check di
  quella razza, come anche i membri unici di quella razza, come Turzil l'Engi. Le razze proprie di Multiverse
  hanno anche il loro check (Crystal, Orchid, Shell, Leech, Phantom, Spider, Lizard, Pony). Quelle rare (Cognitive, Siren,
  Obelisk) contengono solo riempitivo: lì non ti aspetta niente di necessario. Il check del Pony è normale di
  default; con `pony_check: filler` contiene anche lui solo riempitivo.
- L'obiettivo, il pannello (TAB) e il negozio Archipelago funzionano allo stesso modo. La pagina Navi del pannello mostra sotto ogni nave la razza della maggior parte del suo equipaggio.
- Ogni personaggio di Multiverse che si unisce al tuo equipaggio (Turzil, Tully...) dà un indizio gratis, una volta per seed.
