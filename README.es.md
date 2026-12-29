<p align="center"><img src="docs/images/banner.png" alt="FTL Archipelago" width="620"></p>

<h1 align="center">FTL Archipelago</h1>

<p align="center">
<b>FTL: Faster Than Light</b> en un multiworld de <a href="https://archipelago.gg">Archipelago</a>.<br>
Tus naves, sistemas y armas están escondidos en las partidas de tus amigos. Los suyos están escondidos en la tuya.
</p>

<h3 align="center">Para el juego base y para FTL: Multiverse <sup>beta</sup></h3>

<p align="center">
<a href="README.md">English</a> · <a href="README.fr.md">Français</a> · <a href="README.de.md">Deutsch</a> ·
<b>Español</b> · <a href="README.it.md">Italiano</a> · <a href="README.pt.md">Português</a>
</p>

<p align="center">
<a href="https://github.com/TheLiloji/FTLArchipelago/releases/latest"><b>Descargar</b></a> ·
<a href="https://github.com/TheLiloji/FTLArchipelago/releases/tag/v0.6.0-mv.1"><b>Descargar para Multiverse</b></a><br>
Instalación: <a href="docs/wiki/Setup-Windows.es.md">Windows</a> · <a href="docs/wiki/Setup-Linux.es.md">Linux</a><br>
Guías: <a href="docs/wiki/Playing.es.md">Jugar</a> · <a href="docs/wiki/Options.es.md">Opciones</a> · <a href="docs/wiki/FAQ.es.md">FAQ</a> · <a href="https://discord.gg/BVQnQu843Q">Discord</a>
</p>

<p align="center">¿Necesitas ayuda? Pregunta en el <a href="https://discord.gg/BVQnQu843Q"><b>Discord</b></a>, o abre un
<a href="https://github.com/TheLiloji/FTLArchipelago/issues">issue</a> con tu <code>FTL_HS.log</code>.</p>

> Soy francés. Esta página se escribió en francés y luego se tradujo al español con IA.

| FTL: Faster Than Light | FTL: Multiverse <sup>beta</sup> |
|---|---|
| ![Menú principal](docs/images/main-menu.jpg) | ![Menú principal de Multiverse](docs/images/mv-main-menu.jpg) |
| 10 naves, 28 diseños, todo el juego base | las 55 naves de Multiverse, el sombrero mágico, los finales y las misiones como checks. [Más](#ftl-multiverse-beta) |

## Cómo se juega

Empiezas con una nave y casi nada. Las otras naves, los sistemas, las armas, los drones, los aumentos y la
tripulación están repartidos por el multiworld. Cada partida envía checks a tus amigos: llegar a un sector, ganar
un combate, reclutar una raza, un logro, la nave insignia. Lo que encuentran para ti llega solo, y perder una
partida solo te cuesta la partida.

| | |
|---|---|
| ![Naves bloqueadas en el hangar](docs/images/hangar.jpg) | ![El menú de inicio de partida](docs/images/start-menu.jpg) |
| ![La tienda de Archipelago](docs/images/shop.jpg) | ![AP STORE y balizas de Archipelago en el mapa](docs/images/map.jpg) |

## Novedades de la 0.6

- **Cada seed tiene su propia partida guardada**, y un botón Saves para cambiar entre ellas.
- **Los combates, los eventos y tu reactor** pueden enviar checks.
- **Cuatro trampas nuevas** (un peligro en la baliza, una batería antinave, una sobrecarga de la nave insignia,
  pérdida de oxígeno) y **dos eventos nuevos**.
- **Sector Skip, Sector Locks, Flagship Sabotage** y más opciones para cambiar el ritmo de una partida.
- **El panel conoce la lógica**: una línea azul marca lo que ya puedes hacer.
- Un **preset para jugar solo**, y **Multiverse** ahora es un juego aparte.

Todos los detalles en las [notas de la versión](https://github.com/TheLiloji/FTLArchipelago/releases/tag/v0.6.0).

## Todo en una tecla: el panel

Pulsa **TAB**, en una partida o en el hangar. El juego se pausa y tienes toda tu partida en el multiworld de un
vistazo:

- **Tu objetivo** y cómo vas.
- **Cada check, nave por nave y sector por sector.** Una línea azul marca los que ya puedes hacer con lo que
  tienes, así siempre sabes adónde ir.
- **Cada item recibido**, quién lo envió y qué había en cada lote.
- **Tus pistas**: lo que los demás encontraron para ti, y dónde esperan tus items en sus mundos.
- **Los logros** con sus iconos del juego, **las victorias** con la imagen de cada nave, **las razas** reclutadas.
- **Tus enlaces**: Death Link, Trap Link y el combustible de la reserva compartida de Energy Link.

| | |
|---|---|
| ![Resumen del panel](docs/images/dashboard-links.jpg) | ![Los checks nave por nave](docs/images/dashboard-checks.png) |
| ![Tus naves](docs/images/dashboard-ships.png) | ![Los logros en la página de checks](docs/images/dashboard-achievements.jpg) |

## Lo que te vas a encontrar

Cada sector tiene una **AP STORE** que vende paquetes para los otros jugadores, además de tratos y pactos de
sangre: chatarra ahora, una trampa o un tripulante muerto después. Otras balizas esconden eventos de Archipelago:
piratas que retienen un paquete, un Slug que vende pistas de verdad, un Engi que apuesta a que puede forzar tu
reactor, un traficante de armas poco común.

![Pactos de sangre en la tienda de Archipelago](docs/images/blood-pacts.jpg)

| | |
|---|---|
| ![La apuesta del Engi](docs/images/event-overclock.jpg) | ![El traficante de armas](docs/images/event-arms-dealer.jpg) |

Con **Sector Skip**, un sector que ya conoces empieza en una baliza de salida: salta enseguida para ganar chatarra
y una elección más al inicio de la partida.

![Sector Skip: la primera baliza es una salida](docs/images/sector-skip.jpg)

## En cifras

| | |
|---|---|
| Naves | 10, con 28 diseños |
| Checks | unos 75 para una primera partida, 150 por defecto, varios cientos con todo activado |
| Opciones | más de 70, y 5 presets de 3 horas a 20 o más |
| En el juego | 11 trampas, 7 eventos de Archipelago, una AP STORE en cada sector |
| Idiomas | 6 |
| Con Multiverse | 55 naves, 18 razas, un sombrero mágico con 65 destinos |

¿Quieres caos? Pon esto en tu YAML y juega con amigos:

```yaml
  trap_chance: 30
  trap_link: true
  death_link: true
```

Más ideas y todas las opciones en la [página de opciones](docs/wiki/Options.es.md).

## Para empezar

1. Descarga `ArchipelagoFTL.ftl` y la biblioteca Hyperspace de la
   [release](https://github.com/TheLiloji/FTLArchipelago/releases) y sigue la página de instalación para
   [Windows](docs/wiki/Setup-Windows.es.md) o [Linux](docs/wiki/Setup-Linux.es.md).
2. Haz tu YAML, o usa un [preset](presets). El anfitrión necesita `ftl.apworld` y Archipelago 0.6.7.
3. Abre FTL, rellena el panel de abajo a la izquierda y conéctate. ¿Sin servidor? Prueba el **modo demo**.

Otros mods: la partida guardada es aparte, así que tus partidas normales no corren peligro, pero lo que añade otro mod
(naves, equipo, sectores, razas) no está en la seed. Pruébalos antes con una seed corta.

## FTL: Multiverse <sup>beta</sup>

Archipelago también funciona sobre **FTL: Multiverse 5.5**, como un juego aparte, **FTL Multiverse**
(`ftl_mv.apworld` y `FTLArchipelago-MV.ftl`, en las releases que terminan en `-mv`). Está todo el mod base, más
todas las naves de Multiverse, el sombrero mágico para ir al sector que elijas, los finales y las misiones de nave
como checks, y la AP STORE también en los sectores secretos. A una nave que empieza sin Oxígeno se le regala.

| | |
|---|---|
| ![AP STORE y balizas de Archipelago en un mapa de Multiverse](docs/images/mv-sector-map.jpg) | ![Los destinos del sombrero mágico](docs/images/mv-magic-hat-secret.jpg) |
| ![Las dieciocho razas de Multiverse en el panel](docs/images/dashboard-first-crew-mv.png) | ![Naves de Multiverse en el panel](docs/images/mv-ships.jpg) |

Instala Hyperspace, los dos zips de Multiverse (Assets y luego Data), y después `FTLArchipelago-MV.ftl` el último
en ftlman, y pon `ftl_mv.apworld` en `custom_worlds`. Más en la
[página de Multiverse](https://github.com/TheLiloji/FTLArchipelago/blob/mv-next/docs/wiki/Multiverse.es.md).

## Uso de la IA

FTL Archipelago se hizo con ayuda de IA para:

- **la biblioteca Hyperspace** (`Hyperspace.dll` y los archivos `.so`), que añade la capa de red para que FTL
  hable con el servidor de Archipelago
- **parte de las pruebas**, automáticas y partidas jugadas en Linux y Windows antes de cada beta
- **las traducciones**: todo se escribe primero en francés y luego se traduce con IA. El inglés lo revisa la
  comunidad, el alemán Yunus y el español Trapper444. El italiano y el portugués siguen siendo solo IA, las
  correcciones son bienvenidas.

Asumo toda la responsabilidad del proyecto y de su código: entiendo cómo funciona todo, incluidas las partes en las
que ayudó la IA, y yo mismo lo mantengo, lo depuro y le doy soporte.

## Gracias

**Dónde empezó todo.** Antes de que existiera este mod, **File_Missing** y **eto** ya estaban llevando FTL a
Archipelago con [FTL Multiverse Archipelago](https://github.com/Filemissing/FTLMultiverseArchipelago).
File_Missing empezó ese proyecto y el Discord de FTL Archipelago, y eto investigó la API de Hyperspace. El
[FTL Manual](https://github.com/Et0san/Manual) de eto fue el punto de partida de los items y las locations de este
mod. Recibieron este mod con los brazos abiertos. Gracias a los dos.

**Traducciones y arte.** **Trapper444** por el español, el logo y el sombrero mágico de Multiverse, basado en su
ArchiHat. **Yunus** por el alemán.

**Pruebas.** **Tom Regor**, por todas sus pruebas y logs, los syncs que organiza, e ideas como la trampa O2 Drain
y el marcador de lógica. **Trapper444** y **Rhythm**, por las pruebas de Multiverse y los informes sobre la lógica
y el equilibrio. **ottomaatti**, que hizo jugar al mod a unas diez personas en una LAN y me mandó un informe detallado.

**Primeros testers.** **Cigogne** y **SynthKat67**, que sufrieron los primeros fallos desde los primeros días
(tiendas vacías, renombrar a un tripulante activaba el Death Link), y **Astron**, presente desde el principio con
muchas pruebas y comentarios.

**Informes de errores.** **threeandthree** (TLS en Steam Linux), **Mulac** (tienda bloqueada), **Richard99**
(diario), **Nowi** (Death Link), **Mrs. Maple** (GOG en Linux), **Jam** (armas enemigas demasiado fuertes),
**Wyndrose**, **fletchy** y **Mongolico** (cierres y logs).

**En el Discord de Archipelago.** **roobyroo**, por la cálida bienvenida y la ayuda con las normas.

**Ideas y ayuda.** **studkid**, por las charlas de diseño (lógica, nombres de la tienda, partidas guardadas) y por
ayudar a los jugadores con la instalación. **TheLegendaryDuck** por la idea de la trampa de batería antinave, que se convirtió en una trampa real del mod,
**Kholdstare** por las ideas de desbloqueo por sector, y **Nefrasky** por el crew link (un Death Link enviado
al jugador cuyo nombre lleva un tripulante).

Y a todos los del Discord que juegan, se unen a los syncs de prueba, reportan bugs y votan ideas: este mod no
sería lo que es sin ustedes.

## Créditos

El primer diseño de los items y las locations viene del [FTL Manual de Et0san](https://github.com/Et0san/Manual)
(MIT). Construido sobre [FTL: Hyperspace](https://github.com/FTL-Hyperspace/FTL-Hyperspace) (CC-BY-SA 4.0). Ver
`apworld/ftl/LICENSE.md` y `mod/ArchipelagoFTL/CREDITS.md`.

Compilar desde el código fuente y lanzar las pruebas: [docs/BUILDING.md](docs/BUILDING.md).
