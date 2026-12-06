# MeuKPGX01

Sistema simples, no estilo MinUI, para o console portátil **KNUP KP-GX01**: ele liga direto na lista de jogos, sem menus enfeitados.

Apesar de anunciado como clone do R36S (Rockchip RK3326), o KP-GX01 usa um **Allwinner A33** (ARM de 32 bits). Por isso os sistemas feitos para o R36S (ArkOS, ROCKNIX, AmberELEC etc.) não funcionam nele.

## Como funciona

O MeuKPGX01 mantém o sistema de fábrica do console (kernel, drivers, serviços de botões/bateria e os emuladores libretro) e troca só a interface: no lugar da EmulationStation entra o **MinUI**, adaptado a partir do [MyMinUI](https://github.com/Turro75/MyMinUI) (plataforma `rg35xx`).

Sistemas configurados: Game Boy, Game Boy Color, Game Boy Advance, NES, Super Nintendo, Mega Drive, Master System, Game Gear, Neo Geo Pocket (Color), Neo Geo e Arcade (FBNeo) e PlayStation. As ROMs ficam nas pastas `roms/gb`, `roms/gbc`, `roms/gba`, `roms/nes`, `roms/snes`, `roms/megadrive`, `roms/mastersystem`, `roms/gamegear`, `roms/ngp`, `roms/ngpc`, `roms/neogeo`, `roms/fbneo` (outros fliperamas) e `roms/psx`.

## Imagem pronta (recomendado)

Na [página de versões](https://github.com/idelmiro/MeuKPGX01/releases) está a imagem `MeuKPGX01-vX.Y.img.xz`, pronta para gravar num cartão microSD de 4 GB ou mais.

- **Linux:** `sudo ferramentas/gravar-cartao.sh MeuKPGX01-vX.Y.img.xz /dev/sdX`. Ele grava e já aumenta a partição de jogos até o fim do cartão.
- **Windows/Mac:** grave com o [balenaEtcher](https://etcher.balena.io/) ou o Raspberry Pi Imager. Na primeira vez que o console liga, ele aumenta sozinho a partição de jogos até o fim do cartão (pode reiniciar uma vez; leva alguns segundos).

Depois de gravar, coloque os jogos nas pastas `roms/...` da partição grande do cartão (veja a lista acima) e, se tiver, as BIOS em `roms/minui/Bios` (`PS/` para PlayStation, `GBA/` para Game Boy Advance, `FBN/` e `FBN/fbneo/` para o `neogeo.zip`). A imagem não traz jogos nem BIOS.

A imagem é feita a partir do sistema que vem de fábrica no console (kernel, drivers e a base do Batocera Linux), enxugado: saem a EmulationStation e seus temas, o RetroArch (o MinUI carrega os cores sozinho), os emuladores avulsos (MAME, PPSSPP, ScummVM, Java…), o vídeo e as músicas de abertura, traduções e fontes chinesas/japonesas/coreanas. As partições do sistema também diminuem: a de jogos começa por volta de 1 GB no cartão (no de fábrica eram uns 6 GB).

## Gerar a imagem a partir do seu cartão

Também dá para gerar a imagem a partir do backup do **seu** cartão de fábrica, num PC com Linux:

```sh
# 1. arquivos do MeuKPGX01: cartao.zip da página de versões (ou ./build.sh)
unzip cartao.zip -d cartao
# 2. gera a imagem a partir do backup do cartão (o backup não é alterado)
sudo ferramentas/gerar-imagem.sh KnupConsole.img cartao
# 3. grava num cartão microSD (TUDO nele será apagado)
sudo ferramentas/gravar-cartao.sh MeuKPGX01-AAAAMMDD.img.xz /dev/sdX
```

Assim, as BIOS que estiverem no cartão de fábrica (PS1, GBA, Neo Geo) já vão para `minui/Bios`. Com `--publica` (`gerar-imagem.sh --publica ...`) sai a imagem para distribuir: sem BIOS e sem dados do console (histórico, logs, chaves, ID da máquina, swap). `ferramentas/separar-roms.sh` copia uma seleção de jogos de arcade do backup, e `ferramentas/medir-sistema.sh` mostra o que ocupa espaço em cada partição.

## Instalação sobre o sistema de fábrica

1. Faça um backup do cartão (por exemplo, com o GNOME Disks).
2. Gere os arquivos com `./build.sh` (ou use uma versão pronta, quando houver).
3. Copie o conteúdo de `build/cartao/` para a pasta `roms` da partição de ROMs do cartão.
4. No console, abra **Ports → MinUI (teste)** para experimentar.
5. Para ligar sempre no MinUI: **Ports → MinUI - ligar direto no boot**.

## Tela de boot

Ao ligar aparece o nome do sistema e, quando o Linux começa, uma barra de progresso que anda conforme o boot avança. Ao desligar aparece "Desligando...". Telas em `docs/tela-boot.png` e `docs/tela-desligando.png`.

Para atualizar um cartão que já tem o MeuKPGX01 sem apagar os jogos: `sudo ferramentas/atualizar-cartao.sh cartao /dev/sdX`.

## Controles

| Botão | Função |
|---|---|
| FN ou Select+Start | menu do jogo (salvar, carregar, sair) |
| Power (toque) | descanso (tela apagada) |
| Power (segurar ~1 s) | desligar (salva o jogo antes) |
| Vol+ / Vol− | volume |
| Select + Vol± | brilho |

Em **Ferramentas** (Tools): Testar controles, Relógio, Desligar o console, **Idioma - Language** (troca a interface entre português e inglês), Voltar ao EmulationStation e Desativar MinUI no boot (essas duas só na instalação sobre o sistema de fábrica).

A interface vem em português. As opções que vêm de dentro de cada emulador (core) continuam em inglês.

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
- [Batocera Linux](https://batocera.org/), base do sistema de fábrica do console.
- Fonte da tela de boot: [Nunito](https://fonts.google.com/specimen/Nunito) (licença OFL).

O MeuKPGX01 é um projeto pessoal, sem ligação com a KNUP. Não acompanha jogos nem BIOS: use só cópias de jogos que você tem.
