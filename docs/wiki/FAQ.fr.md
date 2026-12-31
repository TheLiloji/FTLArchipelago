# FAQ et problèmes

[English](FAQ.md) · **Français** · [Deutsch](FAQ.de.md) · [Español](FAQ.es.md) · [Italiano](FAQ.it.md) ·
[Português](FAQ.pt.md)

## Où est le journal ?

`FTL_HS.log`, dans le dossier de FTL sous Windows et dans son dossier `data` sous Linux. Il est réécrit à chaque
lancement de FTL, donc copie-le juste après un problème. Les lignes du mod commencent par `[AP`.

Quand tu signales un problème, joins ce fichier et dis ce que tu faisais.

## Slipstream dit « Patching failed »

Le mod a besoin de [ftlman](https://github.com/afishhh/ftlman/releases/latest), il ne marche pas avec Slipstream
Mod Manager : il utilise des commandes de patch que seul ftlman connaît. Installe les mods avec ftlman comme dans le
guide d'installation pour [Windows](Setup-Windows.fr.md) ou [Linux](Setup-Linux.fr.md).

## Le panneau de connexion n'apparaît pas

Hyperspace n'est pas chargé, ou le mod n'a pas été appliqué. Vérifie que le coin en haut à droite du menu principal
affiche `HS-1.23.1`. Sinon, applique à nouveau les mods dans ftlman (Hyperspace en premier). Sous Linux, lance le jeu
depuis Steam, pas avec `FTL.amd64`.

## Le panneau est là mais la connexion ne marche jamais

Le plus souvent, le `Hyperspace.dll` (ou le `.so`) est l'officiel et pas celui d'Archipelago. Le journal te le dit :
il doit contenir `[AP-net] network module present`. Recopie la bibliothèque Archipelago dans le dossier du jeu. Un
clic sur Apply dans ftlman peut remettre l'officielle.

## « No slot by that name on this server »

Le nom du slot doit être exactement celui du YAML, majuscules comprises.

Le panneau ne sait pas taper les accents ni les symboles comme `!` ou `@`. Garde le nom du slot et le mot de passe
de la room en lettres, chiffres et espaces.

Tape le port dans le champ Port, pas après l'adresse : `archipelago.gg` et `38281`, pas `archipelago.gg:38281`.

## « The server is not answering »

Vérifie l'adresse et le port. Pour une room sur archipelago.gg, le port change quand la room s'endort puis se
réveille : regarde à nouveau la page de la room.

## J'ai changé le mot de passe de la room mais l'ancien marche encore

Une room relancée depuis la même seed garde son ancien mot de passe. Tape `/option password <nouveau mot de passe>`
dans la console du serveur pour le changer.

## Le jeu veut effacer mon profil

Tu as rejoint une seed différente de la dernière. Voir
[The seed has changed](Playing.fr.md#-the-seed-has-changed-). Ton profil FTL normal n'est jamais touché, seulement
celui d'Archipelago, et une copie datée est gardée à côté.

## J'ai gagné mais rien n'a été envoyé

- La run a-t-elle commencé pendant que tu étais connecté à cette seed ? Une run commencée avant la connexion, ou
  sauvegardée sous une autre seed, ne compte pas. Le mod le dit au premier saut.
- Archipelago t'a-t-il donné ce vaisseau ? FTL peut débloquer un vaisseau tout seul, et une run avec lui ne compte
  pas. Le hangar le marque NOT RECEIVED et le mod le dit au début de la run.
- La seed demande-t-elle des victoires en Normal ou Difficile ? Une victoire plus facile ne compte pas pour le but.
- As-tu déjà gagné avec ce layout ? Chaque victoire doit utiliser un layout différent (Kestrel A et Kestrel B
  comptent pour deux).
- La seed demande-t-elle des Archives ? Le but attend que tu en aies assez.

## J'ai quitté un AP STORE sans acheter un colis

Il n'est pas perdu. Un colis non acheté reste dans la boutique et revient à un AP STORE suivant. Avec
**Archipelago Shop per Ship**, il revient à un AP STORE d'un vaisseau auquel il appartient.

## Combien de layouts me donne Layouts in the Seed ?

C'est le nombre total de layouts que tu peux piloter, ton layout de départ et le Kestrel Cruiser A compris. Avec 7,
tu as ces deux-là plus 5 autres tirés au hasard. Un Type B ou C vient toujours avec le Type A de son vaisseau.

## J'ai reçu un Type B (ou C) mais il reste verrouillé

FTL ouvre un vaisseau au hangar par son Type A, donc un Type B ou C attend la clé de son vaisseau : le hangar et la
page **Ships** du tableau de bord le marquent NEEDS TYPE A, et une run avec lui ne compte pas encore. Dès que la clé
arrive, le layout est à toi. La clé est dans la seed, quelque part dans le multiworld : demande un indice si elle
tarde. Avec **Layout Unlocks** sur `independent`, un Type B ou C n'a besoin d'aucune clé.

## Un Progressive compte-t-il pour tous les vaisseaux ?

Oui, par défaut : un « Progressive Shields » monte les boucliers de tous tes vaisseaux. Avec **Progressive Upgrades
per Ship**, chaque amélioration appartient à un vaisseau (« Kestrel Cruiser: Progressive Shields ») et compte pour
tous ses layouts.

## J'ai reçu un Progressive mais le système reste verrouillé

Un Progressive monte le niveau qu'un système peut atteindre, son blueprint le débloque. Ce sont deux objets, donc tu
peux recevoir des niveaux avant le système lui-même. Active **Progressive Unlocks the System** et le premier
Progressive débloque aussi le système.

## Steam a remis FTL en 1.6.14 (Windows)

Une mise à jour Steam peut défaire le passage en 1.6.9. Réinstalle Hyperspace avec ftlman, fais Apply, et recopie
le `Hyperspace.dll` d'Archipelago.

## J'ai FTL sur Epic Games (Windows)

ftlman ne sait pas passer la version Epic de FTL en 1.6.9, la seule version Windows où Hyperspace tourne. Mets
FTL 1.6.9 en place toi-même en suivant [le guide d'installation de Hyperspace](https://github.com/FTL-Hyperspace/FTL-Hyperspace),
puis suis l'installation Windows comme d'habitude.

## De quel fichier Hyperspace ai-je besoin ?

Sous Windows, seulement `Hyperspace.dll`. Les fichiers `Hyperspace.1.6.12.amd64.so` et `Hyperspace.1.6.13.amd64.so`
de la release sont pour Linux : 1.6.13 pour la version Steam, 1.6.12 pour GOG et Humble.

## La console ne s'ouvre pas avec un clavier AZERTY

Hyperspace ouvre sa console avec la touche `\`, et lit la touche elle-même, pas le caractère. Sur un clavier
français, `\` est AltGr+8, c'est-à-dire la touche `8` pour le jeu, donc la console ne s'ouvre jamais. Donne une
autre touche à la console dans **Options**, **Controls** (Inser marche bien). Elle est gardée en `console=` dans
`settings.ini`.

## Le jeu reste bloqué sur l'écran de chargement

Un problème connu de Hyperspace avec un profil créé mais jamais joué. Supprime `ae_prof.sav` et les `hs_*_prof.sav`
du dossier de sauvegarde (après en avoir fait une copie) et recommence.

## Mes déblocages disparaissent d'une session à l'autre

Steam Cloud est encore actif, ou les mods ont été appliqués sans Hyperspace.

## Ma run a disparu après une fermeture forcée de FTL

FTL efface la sauvegarde de la run quand vous cliquez sur Continuer, puis la réécrit au saut suivant ou à
Sauvegarder et quitter. Si le jeu est tué avant (plantage, gestionnaire des tâches, coupure de courant, même pendant
Sauvegarder et quitter), la run est perdue. C'est le fonctionnement de FTL, le mod n'y peut rien, et les checks et
objets déjà envoyés restent sur le serveur.

## Le mod touche-t-il à ma sauvegarde FTL normale ?

Non. Le mod joue sur son propre profil, les fichiers `hs_ap_*` du dossier de sauvegarde (`hs_ap_prof.sav`,
`hs_ap_continue.sav`). Il commence vide, puisque c'est Archipelago qui te donne tes vaisseaux et tes déblocages, et
il n'écrit jamais dans `ae_prof.sav` ni dans `continue.sav`. La sauvegarde du multiworld que tu as arrêté reste là
pour la prochaine fois, et tes runs normales sont là où tu les as laissées.

## Comment revenir à FTL normal ?

Sous Windows, ouvre ftlman, mets le menu **Hyperspace** sur **None**, décoche tous les mods et clique sur **Apply**.
ftlman reconstruit les données du jeu d'origine et remet ton `FTLGame.exe` d'origine. Sous Linux, utilise
**Vérifier l'intégrité des fichiers du jeu** dans Steam (clic droit sur FTL, **Propriétés**, **Fichiers
installés**). Tes sauvegardes normales n'ont jamais été touchées, voir plus haut. Pour rejouer à Archipelago, reprends
le guide d'installation à l'étape Hyperspace : choisis 1.23.1, coche le mod, Apply, et recopie la bibliothèque
Archipelago.

## Puis-je jouer dans ma langue ?

Oui : anglais, français, espagnol, allemand, italien et portugais. Le mod suit la langue de FTL, ou l'option
`mod_language` de ton YAML. Les noms des objets et des locations restent en anglais, parce que tous les joueurs et
les trackers les partagent.

## Puis-je utiliser d'autres mods avec ?

Souvent oui, et la sauvegarde Archipelago est à part, donc tes sauvegardes habituelles ne risquent rien. Garde en tête
que ce qu'ajoute un autre mod n'est pas dans la seed : ses vaisseaux n'envoient aucun check et leurs victoires ne
comptent pas, ses armes et drones ne sont pas verrouillés en boutique, et un mod qui ajoute des races d'équipage rend
les checks de premier équipier plus rares (une recrue au hasard est moins souvent la race qu'il te faut). Un mod qui
change les événements ou les boutiques peut entrer en conflit avec l'AP STORE, et certains secteurs personnalisés
cassent. Essaie un mod sur une petite seed d'abord, et si quelque chose explose, retire ce mod et commence une
nouvelle run : `FTL_HS.log` nomme en général le coupable.
