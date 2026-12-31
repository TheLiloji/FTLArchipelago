# Preguntas frecuentes y problemas

[English](FAQ.md) · [Français](FAQ.fr.md) · [Deutsch](FAQ.de.md) · **Español** · [Italiano](FAQ.it.md) ·
[Português](FAQ.pt.md)

## ¿Dónde está el registro?

`FTL_HS.log`, en la carpeta de FTL en Windows y en su carpeta `data` en Linux. Se escribe de nuevo cada vez que FTL
arranca, así que cópialo justo después de un problema. Las líneas del mod empiezan por `[AP`.

Cuando informes de un problema, adjunta ese archivo y di qué estabas haciendo.

## Slipstream dice "Patching failed"

El mod necesita [ftlman](https://github.com/afishhh/ftlman/releases/latest), no funciona con Slipstream Mod Manager:
usa comandos de parche que solo conoce ftlman. Instala los mods con ftlman como en la guía de instalación para
[Windows](Setup-Windows.es.md) o [Linux](Setup-Linux.es.md).

## Falta el panel de conexión

Hyperspace no está cargado, o el mod no se aplicó. Comprueba que la esquina superior derecha del menú principal
muestra `HS-1.23.1`. Si no, aplica de nuevo los mods en ftlman (Hyperspace primero). En Linux, inicia el juego desde
Steam, no con `FTL.amd64`.

## El panel está pero la conexión nunca funciona

Lo más probable es que `Hyperspace.dll` (o el `.so`) sea el oficial y no el de Archipelago. El registro te lo dice:
debería contener `[AP-net] network module present`. Copia otra vez la biblioteca de Archipelago en la carpeta del
juego. Pulsar Apply en ftlman puede volver a poner la oficial.

## "No slot by that name on this server"

El nombre del slot debe coincidir exactamente con el del YAML, mayúsculas incluidas.

El panel no puede escribir acentos ni símbolos como `!` o `@`. Deja el nombre del slot y la contraseña de la sala en
letras, cifras y espacios.

Escribe el puerto en el campo Port, no después de la dirección: `archipelago.gg` y `38281`, no
`archipelago.gg:38281`.

## "The server is not answering"

Comprueba la dirección y el puerto. En una sala de archipelago.gg el puerto cambia cuando la sala se duerme y se
despierta: mira otra vez la página de la sala.

## Cambié la contraseña de la sala pero la antigua sigue funcionando

Una sala relanzada desde la misma seed conserva su contraseña antigua. Escribe `/option password <nueva contraseña>`
en la consola del servidor para cambiarla.

## El juego quiere borrar mi perfil

Te has unido a una seed distinta de la última. Mira
[The seed has changed](Playing.es.md#the-seed-has-changed). Tu perfil normal de FTL nunca se toca, solo el de
Archipelago, y se guarda una copia con fecha al lado.

## Gané pero no se envió nada

- ¿Empezaste la partida mientras estabas conectado a esta seed? Una partida empezada antes de conectarte, o guardada
  con otra seed, no cuenta. El mod lo dice en el primer salto.
- ¿Te dio Archipelago esa nave? FTL puede desbloquear una nave por su cuenta, y una partida con ella no cuenta. El
  hangar la marca como NOT RECEIVED y el mod lo dice al empezar la partida.
- ¿Pide la seed victorias en Normal o Difícil? Una victoria más fácil no cuenta para el objetivo.
- ¿Ya ganaste con ese diseño? Cada victoria debe usar un diseño distinto (Kestrel A y Kestrel B cuentan como dos).
- ¿Necesita la seed Archivos? El objetivo espera a que tengas suficientes.

## Salí de un AP STORE sin comprar un paquete

No se pierde. Un paquete que no compraste se queda en la tienda y vuelve en un AP STORE posterior. Con
**Archipelago Shop per Ship**, vuelve en un AP STORE de una nave a la que pertenece.

## ¿Cuántos diseños me da Layouts in the Seed?

Es el número total de diseños que puedes pilotar, contando tu diseño inicial y el Kestrel Cruiser A. Con 7, tienes
esos dos más otros 5 al azar. Un Tipo B o C siempre viene con el Tipo A de su nave.

## Recibí un Tipo B (o C) pero sigue bloqueado

FTL abre una nave en el hangar por su Tipo A, así que un Tipo B o C espera la llave de su nave: el hangar y la página
**Ships** del panel lo marcan NEEDS TYPE A, y una partida con él todavía no cuenta. En cuanto llega la llave, el
diseño es tuyo. La llave está en la seed, en algún lugar del multiworld: pide una pista si tarda demasiado. Con
**Layout Unlocks** en `independent`, un Tipo B o C no necesita llave.

## ¿Una mejora Progressive cuenta para todas las naves?

Sí, por defecto: un "Progressive Shields" sube los escudos de todas tus naves. Con **Progressive Upgrades per Ship**,
cada mejora pertenece a una nave ("Kestrel Cruiser: Progressive Shields") y cuenta para todos sus diseños.

## Recibí un Progressive pero el sistema sigue bloqueado

Un Progressive sube hasta dónde se puede mejorar un sistema, su plano lo desbloquea. Son dos objetos, así que puedes
tener niveles antes que el propio sistema. Activa **Progressive Unlocks the System** y el primer Progressive también
desbloquea el sistema.

## Steam volvió a poner FTL en 1.6.14 (Windows)

Una actualización de Steam puede deshacer el cambio a 1.6.9. Instala de nuevo Hyperspace con ftlman, pulsa Apply y
copia otra vez el `Hyperspace.dll` de Archipelago.

## Tengo FTL de Epic Games (Windows)

ftlman no puede pasar la versión de Epic de FTL a 1.6.9, la única versión de Windows en la que funciona Hyperspace.
Pon FTL 1.6.9 tú mismo siguiendo [la guía de instalación de Hyperspace](https://github.com/FTL-Hyperspace/FTL-Hyperspace),
y luego sigue la instalación de Windows como siempre.

## ¿Qué archivo de Hyperspace necesito?

En Windows, solo `Hyperspace.dll`. Los archivos `Hyperspace.1.6.12.amd64.so` y `Hyperspace.1.6.13.amd64.so` de la
release son para Linux: 1.6.13 para la versión de Steam, 1.6.12 para GOG y Humble.

## La consola no se abre con un teclado AZERTY

Hyperspace abre su consola con la tecla `\`, y lee la tecla, no el carácter. En un teclado francés `\` es AltGr+8,
que para el juego es la tecla `8`, así que la consola nunca se abre. Dale otra tecla a la consola en **Options**,
**Controls** (Insert va bien). Se guarda como `console=` en `settings.ini`.

## El juego se queda en la pantalla de carga

Un problema conocido de Hyperspace con un perfil creado pero nunca jugado. Borra `ae_prof.sav` y todos los
`hs_*_prof.sav` de la carpeta de guardado (después de hacer una copia) y empieza otra vez.

## Mis desbloqueos desaparecen entre sesiones

Steam Cloud sigue activado, o los mods se aplicaron sin Hyperspace.

## Mi partida desapareció después de cerrar FTL a la fuerza

FTL borra el guardado de la partida cuando haces clic en Continuar y lo vuelve a escribir en el siguiente salto o al
Guardar y salir. Si el juego se cierra a la fuerza antes (cuelgue, administrador de tareas, corte de luz, incluso
durante Guardar y salir), la partida se pierde. Así funciona FTL, el mod no puede cambiarlo, y los checks y objetos ya
enviados siguen en el servidor.

## ¿El mod toca mi partida normal de FTL?

No. El mod juega en su propio perfil, los archivos `hs_ap_*` de la carpeta de guardado (`hs_ap_prof.sav`,
`hs_ap_continue.sav`). Empieza vacío, porque Archipelago te da tus naves y desbloqueos, y nunca escribe en
`ae_prof.sav` ni en `continue.sav`. El guardado del multiworld que dejaste se queda para la próxima vez, y tus
partidas normales están donde las dejaste.

## ¿Cómo vuelvo a FTL normal?

En Windows, abre ftlman, pon el menú **Hyperspace** en **None**, desmarca todos los mods y pulsa **Apply**. ftlman
reconstruye los datos originales del juego y vuelve a poner tu `FTLGame.exe` original. En Linux, usa **Verificar la
integridad de los archivos del juego** en Steam (clic derecho en FTL, **Propiedades**, **Archivos instalados**). Tus
partidas normales nunca se tocaron, mira arriba. Para volver a jugar a Archipelago, sigue la guía de instalación desde
el paso de Hyperspace: elige 1.23.1, marca el mod, Apply, y copia otra vez la biblioteca de Archipelago.

## ¿Puedo jugar en mi idioma?

Sí: inglés, francés, español, alemán, italiano y portugués. El mod sigue el idioma de FTL, o la opción
`mod_language` de tu YAML. Los nombres de objetos y locations se quedan en inglés, porque todos los jugadores y
trackers los comparten.

## ¿Puedo usar otros mods con él?

A menudo sí, y el guardado de Archipelago va aparte, así que tus guardados de siempre están a salvo. Ten en cuenta que
lo que añade otro mod no está en la seed: sus naves no envían checks y sus victorias no cuentan, sus armas y drones no
se bloquean en las tiendas, y un mod que añade razas de tripulación hace más raros los checks de primer tripulante (un
recluta al azar es menos a menudo la raza que necesitas). Un mod que cambia eventos o tiendas puede chocar con el AP
STORE, y algunos sectores personalizados se rompen. Prueba un mod primero con una seed corta, y si algo explota, quita
ese mod y empieza una partida nueva: `FTL_HS.log` suele nombrar al culpable.
