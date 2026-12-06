Primeira versão do **MeuKPGX01** para o console portátil **KNUP KP-GX01** (Allwinner A33): um sistema enxuto, no estilo MinUI, que liga direto na lista de jogos.

### Como instalar
1. Baixe `MeuKPGX01-v1.0.img.xz`.
2. Grave num cartão microSD de 4 GB ou mais:
   - **Linux:** `sudo ferramentas/gravar-cartao.sh MeuKPGX01-v1.0.img.xz /dev/sdX` (aumenta a partição de jogos até o fim do cartão);
   - **Windows/Mac:** balenaEtcher ou Raspberry Pi Imager. Na primeira vez que liga, o console aumenta sozinho a partição de jogos até o fim do cartão (pode reiniciar uma vez).
3. Copie seus jogos para as pastas `roms/gb`, `roms/gba`, `roms/snes`, `roms/psx` etc. da partição grande do cartão, e as BIOS (se tiver) para `roms/minui/Bios`.

### O que tem
- Liga em uns 14 segundos, com tela de abertura própria e barra de progresso.
- Game Boy, Game Boy Color, Game Boy Advance, NES, Super Nintendo, Mega Drive, Master System, Game Gear, Neo Geo Pocket (Color), Neo Geo, Arcade (FBNeo) e PlayStation.
- Salvar e carregar estados, favoritos, continuar de onde parou, descanso pelo botão de ligar.
- Volume e brilho pelos botões (Select + volume = brilho), com barra na tela.
- Interface em português ou inglês (Ferramentas → Idioma - Language).
- Tela de informações do console (FN no menu principal).
- Cerca de 5 GB a mais para jogos que o sistema de fábrica, no mesmo cartão.

### Arquivos
- `MeuKPGX01-v1.0.img.xz`: imagem completa para gravar no cartão.
- `MeuKPGX01-v1.0-cartao.zip`: só o MinUI e os scripts (para atualizar um cartão ou gerar a imagem a partir do seu próprio backup).
- `MeuKPGX01-v1.0.img.xz.sha256`: soma para conferir o download da imagem.

Não acompanha jogos nem BIOS. Projeto pessoal, sem ligação com a KNUP.
