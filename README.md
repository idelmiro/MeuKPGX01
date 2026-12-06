# MeuKPGX01

Sistema simples, no estilo MinUI, para o console portátil **KNUP KP-GX01**: ele liga direto na lista de jogos, sem menus enfeitados.

Apesar de anunciado como clone do R36S (Rockchip RK3326), o KP-GX01 usa um **Allwinner A33** (ARM de 32 bits). Por isso os sistemas feitos para o R36S (ArkOS, ROCKNIX, AmberELEC etc.) não funcionam nele.

## Como funciona

O MeuKPGX01 mantém o sistema de fábrica do console (kernel, drivers, serviços de botões/bateria e os emuladores libretro) e troca só a interface: no lugar da EmulationStation entra o **MinUI**, adaptado a partir do [MyMinUI](https://github.com/Turro75/MyMinUI) (plataforma `rg35xx`).

Sistemas configurados: Game Boy, Game Boy Color, Game Boy Advance, NES, Super Nintendo, Mega Drive, Master System, Game Gear, Neo Geo Pocket (Color), Arcade (FBNeo) e PlayStation. As ROMs ficam nas pastas `roms/gb`, `roms/gbc`, `roms/gba`, `roms/nes`, `roms/snes`, `roms/megadrive`, `roms/mastersystem`, `roms/gamegear`, `roms/ngp`, `roms/ngpc`, `roms/fbneo` e `roms/psx`.

## Imagem própria (recomendado)

O MeuKPGX01 gera uma imagem enxuta a partir do backup do **seu** cartão de fábrica (o sistema de fábrica não é distribuído aqui). Num PC com Linux:

```sh
# 1. arquivos do MeuKPGX01: cartao.zip da página de versões (ou ./build.sh)
unzip cartao.zip -d cartao
# 2. gera a imagem a partir do backup do cartão (o backup não é alterado)
sudo ferramentas/gerar-imagem.sh KnupConsole.img cartao
# 3. grava num cartão microSD (TUDO nele será apagado)
sudo ferramentas/gravar-cartao.sh MeuKPGX01-AAAAMMDD.img.xz /dev/sdX
```

A imagem tira a EmulationStation e os emuladores que não são usados e liga direto no MinUI. O `gravar-cartao.sh` aumenta a partição de ROMs para o cartão inteiro.

## Instalação sobre o sistema de fábrica

1. Faça um backup do cartão (por exemplo, com o GNOME Disks).
2. Gere os arquivos com `./build.sh` (ou use uma versão pronta, quando houver).
3. Copie o conteúdo de `build/cartao/` para a pasta `roms` da partição de ROMs do cartão.
4. No console, abra **Ports → MinUI (teste)** para experimentar.
5. Para ligar sempre no MinUI: **Ports → MinUI - ligar direto no boot**.

## Tela e som de boot

Ao ligar aparece o nome do console e uma barra de progresso. O som segue a ideia da abertura do PlayStation, em três atos e em 8 bits (onda quadrada, triângulo e ruído, como no NES):

1. uma nota grave e suave a cada etapa do boot; a última nota ouvida mostra até onde o boot chegou;
2. um "swoosh" que só toca quando o cartão de ROMs com o MinUI foi encontrado;
3. sinos brilhantes quando a lista de jogos aparece.

Sons de erro, dissonantes de propósito: um acorde grave que afunda (cartão de ROMs não encontrado) e sinos desafinados descendo (o MinUI falhou 3 vezes e o console vai desligar).

Prévia em `docs/melodia-boot.wav`. Para atualizar um cartão que já tem o MeuKPGX01 sem apagar os jogos: `sudo ferramentas/atualizar-cartao.sh cartao /dev/sdX`.

## Controles

| Botão | Função |
|---|---|
| FN ou Select+Start | menu do jogo (salvar, carregar, sair) |
| Power (toque) | descanso (tela apagada) |
| Power (segurar ~1 s) | desligar (salva o jogo antes) |
| Vol+ / Vol− | volume |
| Select + Vol± | brilho |

Em **Tools**: Input (teste de botões), Clock, Desligar o console, Voltar ao EmulationStation, Desativar MinUI no boot.

## Voltar ao sistema original

- MinUI → **Tools → Desativar MinUI no boot**; ou
- pelo PC, crie um arquivo vazio `roms/minui/usar-emulationstation`.

## Compilar

Precisa de Linux com `gcc-arm-linux-gnueabihf`, `make` e `git`:

```sh
./build.sh
```

A pasta `sysroot/` traz os cabeçalhos e as bibliotecas SDL2 do próprio console, para o programa compilado bater com o que roda nele.

## Estrutura

- `src/kpgx01/` — plataforma do KP-GX01 (vídeo, botões, energia).
- `src/all/` — MinUI, minarch (emulação), Input e Clock, vindos do MyMinUI (commit `72ed4f3`), com pequenos ajustes.
- `pacote/` — scripts e configurações que vão para o cartão.
- `docs/` — mapa técnico do hardware e anotações do projeto.

## Créditos

- [MinUI](https://github.com/shauninman/MinUI), de Shaun Inman.
- [MyMinUI](https://github.com/Turro75/MyMinUI), de Turro75.
