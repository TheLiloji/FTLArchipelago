# Perguntas frequentes e problemas

[English](FAQ.md) · [Français](FAQ.fr.md) · [Deutsch](FAQ.de.md) · [Español](FAQ.es.md) · [Italiano](FAQ.it.md) ·
**Português**

## Onde está o registo?

`FTL_HS.log`, na pasta do FTL no Windows e na sua pasta `data` no Linux. É escrito de novo cada vez que o FTL
arranca, por isso copia-o logo a seguir a um problema. As linhas do mod começam por `[AP`.

Quando reportares um problema, junta esse ficheiro e diz o que estavas a fazer.

## O Slipstream diz "Patching failed"

O mod precisa do [ftlman](https://github.com/afishhh/ftlman/releases/latest), não funciona com o Slipstream Mod
Manager: usa comandos de patch que só o ftlman conhece. Instala os mods com o ftlman como no guia de instalação para
[Windows](Setup-Windows.pt.md) ou [Linux](Setup-Linux.pt.md).

## O painel de ligação não aparece

O Hyperspace não está carregado, ou o mod não foi aplicado. Verifica se o canto superior direito do menu principal
mostra `HS-1.23.1`. Se não, aplica outra vez os mods no ftlman (Hyperspace primeiro). No Linux, inicia o jogo pela
Steam, não com `FTL.amd64`.

## O painel está lá mas a ligação nunca funciona

O mais provável é o `Hyperspace.dll` (ou o `.so`) ser o oficial e não o do Archipelago. O registo diz-te: deve conter
`[AP-net] network module present`. Copia outra vez a biblioteca do Archipelago para a pasta do jogo. Um clique em
Apply no ftlman pode repor a oficial.

## "No slot by that name on this server"

O nome do slot tem de ser exatamente o do YAML, maiúsculas incluídas.

O painel não consegue escrever acentos nem símbolos como `!` ou `@`. Mantém o nome do slot e a palavra-passe da sala
em letras, algarismos e espaços.

Escreve a porta no campo Port, não depois do endereço: `archipelago.gg` e `38281`, não `archipelago.gg:38281`.

## "The server is not answering"

Verifica o endereço e a porta. Numa sala do archipelago.gg a porta muda quando a sala adormece e volta a acordar: vê
outra vez a página da sala.

## Mudei a palavra-passe da sala mas a antiga ainda funciona

Uma sala relançada a partir da mesma seed guarda a palavra-passe antiga. Escreve `/option password <nova
palavra-passe>` na consola do servidor para a mudar.

## O jogo quer apagar o meu perfil

Entraste numa seed diferente da última. Vê
[The seed has changed](Playing.pt.md#the-seed-has-changed). O teu perfil normal do FTL nunca é tocado, só o do
Archipelago, e fica uma cópia com data ao lado.

## Ganhei mas nada foi enviado

- Começaste a run enquanto estavas ligado a esta seed? Uma run começada antes de te ligares, ou guardada noutra seed,
  não conta. O mod diz isso no primeiro salto.
- O Archipelago deu-te essa nave? O FTL pode desbloquear uma nave sozinho, e uma run com ela não conta. O hangar
  marca-a NOT RECEIVED e o mod diz isso no início da run.
- A seed pede vitórias em Normal ou Difícil? Uma vitória mais fácil não conta para o objetivo.
- Já ganhaste com esse layout? Cada vitória tem de usar um layout diferente (Kestrel A e Kestrel B contam como dois).
- A seed precisa de Arquivos? O objetivo espera até teres os suficientes.

## Saí de uma AP STORE sem comprar um pacote

Não se perde. Um pacote que não compraste fica na loja e volta numa AP STORE seguinte. Com
**Archipelago Shop per Ship**, volta numa AP STORE de uma nave a que pertence.

## Quantos layouts me dá Layouts in the Seed?

É o número total de layouts que podes pilotar, contando o teu layout inicial e o Kestrel Cruiser A. Com 7, tens esses
dois mais 5 tirados à sorte. Um Tipo B ou C vem sempre com o Tipo A da sua nave.

## Recebi um Tipo B (ou C) mas continua bloqueado

O FTL abre uma nave no hangar pelo seu Tipo A, por isso um Tipo B ou C espera pela chave da sua nave: o hangar e a
página **Ships** do painel marcam-no NEEDS TYPE A, e uma run com ele ainda não conta. Assim que a chave chega, o
layout é teu. A chave está na seed, algures no multiworld: pede uma pista se demorar demasiado. Com **Layout
Unlocks** em `independent`, um Tipo B ou C não precisa de chave.

## Uma melhoria Progressive conta para todas as naves?

Sim, por defeito: um "Progressive Shields" sobe os escudos de todas as tuas naves. Com **Progressive Upgrades per
Ship**, cada melhoria pertence a uma nave ("Kestrel Cruiser: Progressive Shields") e conta para todos os seus
layouts.

## Recebi um Progressive mas o sistema continua bloqueado

Um Progressive sobe até onde um sistema pode ser melhorado, a sua planta desbloqueia-o. São dois objetos, por isso
podes ter níveis antes do próprio sistema. Ativa **Progressive Unlocks the System** e o primeiro Progressive também
desbloqueia o sistema.

## A Steam voltou a pôr o FTL na 1.6.14 (Windows)

Uma atualização da Steam pode desfazer a passagem para a 1.6.9. Instala outra vez o Hyperspace com o ftlman, faz
Apply e copia outra vez o `Hyperspace.dll` do Archipelago.

## Tenho o FTL da Epic Games (Windows)

O ftlman não consegue passar a versão Epic do FTL para a 1.6.9, a única versão Windows onde o Hyperspace funciona.
Põe o FTL 1.6.9 tu mesmo seguindo [o guia de instalação do Hyperspace](https://github.com/FTL-Hyperspace/FTL-Hyperspace),
e depois segue a instalação Windows como de costume.

## De que ficheiro do Hyperspace preciso?

No Windows, só do `Hyperspace.dll`. Os ficheiros `Hyperspace.1.6.12.amd64.so` e `Hyperspace.1.6.13.amd64.so` da
release são para Linux: 1.6.13 para a versão Steam, 1.6.12 para GOG e Humble.

## A consola não abre com um teclado AZERTY

O Hyperspace abre a consola com a tecla `\`, e lê a tecla, não o carácter. Num teclado francês `\` é AltGr+8, que
para o jogo é a tecla `8`, por isso a consola nunca abre. Dá outra tecla à consola em **Options**, **Controls**
(Insert funciona bem). Fica guardada como `console=` em `settings.ini`.

## O jogo fica preso no ecrã de carregamento

Um problema conhecido do Hyperspace com um perfil criado mas nunca jogado. Apaga `ae_prof.sav` e todos os
`hs_*_prof.sav` da pasta de gravações (depois de fazeres uma cópia) e começa de novo.

## Os meus desbloqueios desaparecem entre sessões

O Steam Cloud ainda está ligado, ou os mods foram aplicados sem o Hyperspace.

## A minha partida desapareceu depois de fechar o FTL à força

O FTL apaga a gravação da partida quando clicas em Continuar e volta a escrevê-la no salto seguinte ou em Gravar e
sair. Se o jogo for fechado à força antes disso (falha, Gestor de tarefas, corte de energia, mesmo durante Gravar e
sair), a partida perde-se. É assim que o FTL funciona, o mod não o pode mudar, e os checks e itens já enviados ficam
no servidor.

## O mod mexe na minha gravação normal do FTL?

Não. O mod joga no seu próprio perfil, os ficheiros `hs_ap_*` da pasta de gravações (`hs_ap_prof.sav`,
`hs_ap_continue.sav`). Começa vazio, porque é o Archipelago que te dá as naves e os desbloqueios, e nunca escreve em
`ae_prof.sav` nem em `continue.sav`. A gravação do multiworld que paraste fica lá para a próxima vez, e as tuas runs
normais estão onde as deixaste.

## Como volto ao FTL normal?

No Windows, abre o ftlman, põe o menu **Hyperspace** em **None**, desmarca todos os mods e clica em **Apply**. O
ftlman reconstrói os dados originais do jogo e repõe o teu `FTLGame.exe` original. No Linux, usa **Verificar a
integridade dos ficheiros do jogo** na Steam (clique direito no FTL, **Propriedades**, **Ficheiros instalados**). As
tuas gravações normais nunca foram tocadas, vê acima. Para voltar a jogar Archipelago, segue o guia de instalação a
partir do passo do Hyperspace: escolhe 1.23.1, marca o mod, Apply, e copia outra vez a biblioteca do Archipelago.

## Posso jogar na minha língua?

Sim: inglês, francês, espanhol, alemão, italiano e português. O mod segue a língua do FTL, ou a opção
`mod_language` do teu YAML. Os nomes dos objetos e das locations ficam em inglês, porque todos os jogadores e
trackers os partilham.

## Posso usar outros mods com ele?

Muitas vezes sim, e a gravação do Archipelago é à parte, por isso as tuas gravações de sempre estão seguras. Lembra-te
de que o que outro mod acrescenta não está na seed: as naves dele não enviam checks e as vitórias delas não contam, as
armas e drones dele não ficam bloqueados nas lojas, e um mod que acrescenta raças de tripulação torna mais raros os
checks de primeiro tripulante (um recruta ao acaso é menos vezes a raça de que precisas). Um mod que muda eventos ou
lojas pode chocar com a AP STORE, e alguns setores personalizados partem-se. Experimenta um mod primeiro numa seed
curta, e se algo explodir tira esse mod e começa uma run nova: o `FTL_HS.log` costuma dizer quem é o culpado.
