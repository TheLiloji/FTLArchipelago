# FAQ e problemi

[English](FAQ.md) · [Français](FAQ.fr.md) · [Deutsch](FAQ.de.md) · [Español](FAQ.es.md) · **Italiano** ·
[Português](FAQ.pt.md)

## Dov'è il log?

`FTL_HS.log`, nella cartella di FTL su Windows e nella sua cartella `data` su Linux. Viene riscritto a ogni avvio di
FTL, quindi copialo subito dopo un problema. Le righe della mod iniziano con `[AP`.

Quando segnali un problema, allega quel file e di' cosa stavi facendo.

## Slipstream dice "Patching failed"

La mod ha bisogno di [ftlman](https://github.com/afishhh/ftlman/releases/latest), non funziona con Slipstream Mod
Manager: usa comandi di patch che conosce solo ftlman. Installa le mod con ftlman come nella guida di installazione
per [Windows](Setup-Windows.it.md) o [Linux](Setup-Linux.it.md).

## Manca il pannello di connessione

Hyperspace non è caricato, o la mod non è stata applicata. Controlla che l'angolo in alto a destra del menu
principale mostri `HS-1.23.1`. Altrimenti applica di nuovo le mod in ftlman (prima Hyperspace). Su Linux avvia il
gioco da Steam, non con `FTL.amd64`.

## Il pannello c'è ma la connessione non funziona mai

Molto probabilmente `Hyperspace.dll` (o il `.so`) è quello ufficiale e non quello di Archipelago. Il log te lo dice:
dovrebbe contenere `[AP-net] network module present`. Copia di nuovo la libreria di Archipelago nella cartella del
gioco. Un clic su Apply in ftlman può rimettere quella ufficiale.

## "No slot by that name on this server"

Il nome dello slot deve corrispondere esattamente a quello dello YAML, maiuscole comprese.

Il pannello non sa scrivere accenti né simboli come `!` o `@`. Tieni il nome dello slot e la password della room a
lettere, cifre e spazi.

Scrivi la porta nel campo Port, non dopo l'indirizzo: `archipelago.gg` e `38281`, non `archipelago.gg:38281`.

## "The server is not answering"

Controlla indirizzo e porta. Per una room su archipelago.gg la porta cambia quando la room si addormenta e si
risveglia: guarda di nuovo la pagina della room.

## Ho cambiato la password della room ma quella vecchia funziona ancora

Una room riavviata dallo stesso seed tiene la vecchia password. Scrivi `/option password <nuova password>` nella
console del server per cambiarla.

## Il gioco vuole cancellare il mio profilo

Sei entrato in un seed diverso dall'ultimo. Vedi
[The seed has changed](Playing.it.md#the-seed-has-changed). Il tuo profilo normale di FTL non viene mai toccato, solo
quello di Archipelago, e accanto resta una copia con la data.

## Ho vinto ma non è stato inviato niente

- Hai iniziato la run mentre eri connesso a questo seed? Una run iniziata prima di connetterti, o salvata con un
  altro seed, non conta. La mod lo dice al primo salto.
- Archipelago ti ha dato quella nave? FTL può sbloccare una nave da solo, e una run con quella non conta. L'hangar
  la segna NOT RECEIVED e la mod lo dice all'inizio della run.
- Il seed chiede vittorie a Normale o Difficile? Una vittoria più facile non conta per l'obiettivo.
- Hai già vinto con quel layout? Ogni vittoria deve usare un layout diverso (Kestrel A e Kestrel B contano come due).
- Il seed richiede degli Archivi? L'obiettivo aspetta che tu ne abbia abbastanza.

## Sono uscito da un AP STORE senza comprare un pacco

Non è perso. Un pacco non comprato resta nel negozio e torna in un AP STORE successivo. Con
**Archipelago Shop per Ship**, torna in un AP STORE di una nave a cui appartiene.

## Quanti layout mi dà Layouts in the Seed?

È il numero totale di layout che puoi pilotare, compresi il tuo layout di partenza e il Kestrel Cruiser A. Con 7 hai
quei due più altri 5 estratti a caso. Un Tipo B o C arriva sempre con il Tipo A della sua nave.

## Ho ricevuto un Tipo B (o C) ma resta bloccato

FTL apre una nave nell'hangar dal suo Tipo A, quindi un Tipo B o C aspetta la chiave della sua nave: l'hangar e la
pagina **Ships** del cruscotto lo segnano NEEDS TYPE A, e una run con quel layout non conta ancora. Appena arriva la
chiave, il layout è tuo. La chiave è nel seed, da qualche parte nel multiworld: chiedi un indizio se tarda troppo.
Con **Layout Unlocks** su `independent`, un Tipo B o C non ha bisogno di chiavi.

## Un potenziamento Progressive vale per tutte le navi?

Sì, di base: un "Progressive Shields" alza gli scudi di tutte le tue navi. Con **Progressive Upgrades per Ship**,
ogni potenziamento appartiene a una nave ("Kestrel Cruiser: Progressive Shields") e vale per tutti i suoi layout.

## Ho ricevuto un Progressive ma il sistema resta bloccato

Un Progressive alza fin dove si può potenziare un sistema, il suo progetto lo sblocca. Sono due oggetti, quindi puoi
avere dei livelli prima del sistema stesso. Attiva **Progressive Unlocks the System** e il primo Progressive sblocca
anche il sistema.

## Steam ha rimesso FTL alla 1.6.14 (Windows)

Un aggiornamento di Steam può annullare il passaggio alla 1.6.9. Installa di nuovo Hyperspace con ftlman, fai Apply e
copia di nuovo l'`Hyperspace.dll` di Archipelago.

## Ho FTL da Epic Games (Windows)

ftlman non sa portare la versione Epic di FTL alla 1.6.9, l'unica versione Windows su cui gira Hyperspace. Metti tu
FTL 1.6.9 seguendo [la guida di installazione di Hyperspace](https://github.com/FTL-Hyperspace/FTL-Hyperspace), poi
segui l'installazione Windows come al solito.

## Quale file di Hyperspace mi serve?

Su Windows, solo `Hyperspace.dll`. I file `Hyperspace.1.6.12.amd64.so` e `Hyperspace.1.6.13.amd64.so` della release
sono per Linux: 1.6.13 per la versione Steam, 1.6.12 per GOG e Humble.

## La console non si apre con una tastiera AZERTY

Hyperspace apre la console con il tasto `\`, e legge il tasto, non il carattere. Su una tastiera francese `\` è
AltGr+8, cioè il tasto `8` per il gioco, quindi la console non si apre mai. Dai un altro tasto alla console in
**Options**, **Controls** (Ins va bene). Viene salvato come `console=` in `settings.ini`.

## Il gioco resta bloccato sulla schermata di caricamento

Un problema noto di Hyperspace con un profilo creato ma mai giocato. Cancella `ae_prof.sav` e tutti gli
`hs_*_prof.sav` dalla cartella dei salvataggi (dopo averne fatto una copia) e ricomincia.

## I miei sblocchi spariscono tra una sessione e l'altra

Steam Cloud è ancora attivo, o le mod sono state applicate senza Hyperspace.

## La mia partita è sparita dopo una chiusura forzata di FTL

FTL cancella il salvataggio della partita quando clicchi su Continua e lo riscrive al salto successivo o con Salva ed
esci. Se il gioco viene chiuso a forza prima (crash, Gestione attività, blackout, anche durante Salva ed esci), la
partita è persa. È il funzionamento di FTL, la mod non può cambiarlo, e i check e gli oggetti già inviati restano sul
server.

## La mod tocca il mio salvataggio normale di FTL?

No. La mod gioca sul proprio profilo, i file `hs_ap_*` della cartella dei salvataggi (`hs_ap_prof.sav`,
`hs_ap_continue.sav`). Parte vuoto, perché è Archipelago a darti navi e sblocchi, e non scrive mai in
`ae_prof.sav` né in `continue.sav`. Il salvataggio del multiworld che hai interrotto resta lì per la prossima volta,
e le tue run normali sono dove le hai lasciate.

## Come torno a FTL normale?

Su Windows, apri ftlman, metti il menu **Hyperspace** su **None**, togli la spunta a tutte le mod e clicca **Apply**.
ftlman ricostruisce i dati originali del gioco e rimette il tuo `FTLGame.exe` originale. Su Linux, usa **Verifica
l'integrità dei file di gioco** in Steam (clic destro su FTL, **Proprietà**, **File installati**). I tuoi salvataggi
normali non sono mai stati toccati, vedi sopra. Per giocare di nuovo ad Archipelago, segui la guida di installazione
dal passo di Hyperspace: scegli 1.23.1, spunta la mod, Apply, e copia di nuovo la libreria di Archipelago.

## Posso giocare nella mia lingua?

Sì: inglese, francese, spagnolo, tedesco, italiano e portoghese. La mod segue la lingua di FTL, o l'opzione
`mod_language` del tuo YAML. I nomi di oggetti e location restano in inglese, perché tutti i giocatori e i tracker
li condividono.

## Posso usare altre mod insieme?

Spesso sì, e il salvataggio di Archipelago è separato, quindi i tuoi salvataggi di sempre sono al sicuro. Tieni
presente che ciò che aggiunge un'altra mod non è nel seed: le sue navi non inviano check e le loro vittorie non
contano, le sue armi e i suoi droni non sono bloccati nei negozi, e una mod che aggiunge razze di equipaggio rende più
rari i check del primo membro d'equipaggio (una recluta a caso è meno spesso la razza che ti serve). Una mod che cambia
eventi o negozi può scontrarsi con l'AP STORE, e alcuni settori personalizzati si rompono. Prova prima una mod su un
seed corto, e se qualcosa esplode togli quella mod e inizia una nuova run: `FTL_HS.log` di solito nomina il
colpevole.
