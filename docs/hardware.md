# Hardware e sistema de fábrica do KP-GX01

Levantado em 05/12/2026 lendo o cartão de fábrica.

## Base
- SoC Allwinner A33 (sun8iw5), 4x Cortex-A7, 32 bits (armhf). O chip vem marcado como "RK3326", mas não é.
- PMIC AXP223, 512 MB de RAM, flash SPI de 4 MB com o bootloader.
- Kernel 3.4.39 (uImage + uInitrd). Userland: Batocera adaptado (placa `r36j`), glibc 2.39, init SysV.
- Slots: **TF1-OS** do lado dos botões de volume; **TF2-GAME** do lado do Power. O cartão de fábrica (sistema + ROMs) vai no TF2-GAME.

## Vídeo
- Tela 640x480. `/dev/fb0`: 32 bpp ARGB, virtual 640x960 (buffer duplo).
- `FBIO_WAITFORVSYNC` volta na hora, sem esperar: o MinUI usa um temporizador de 60 Hz.
- Sem DRM (por isso a plataforma `r36s` do MyMinUI não serve).
- Brilho: `/sys/class/backlight/sunxi-backlight` (máx. 255).

## Energia
- `/sys/class/power_supply/battery`, `ac`, `usb`.
- `retro-powerkey`: ao soltar o Power manda `power-client suspend`; toque longo pede o menu de energia à EmulationStation. O MeuKPGX01 para esse serviço enquanto o MinUI roda.
- Suspensão real: `echo mem > /sys/power/state` funciona e o Power acorda o console (testado com mais de 10 min). Não há desligamento automático durante a suspensão (decisão do usuário).
- `power-service`: apaga a tela após 180 s e suspende após 300 s (`system.power_service.*`).

## Entrada
| dispositivo | função |
|---|---|
| axp22-supplyer | Power (código 116) |
| gpio-keys-polled | volume |
| sunxi-joypad | controle (criado pelo daemon `/usr/bin/sunxi-joypad`) |

Códigos do sunxi-joypad: A=304 B=305 X=307 Y=308 L1=310 R1=311 L2=312 R2=313 Select=314 Start=315 L3=317 R3=318 FN=704; D-pad cima=544 baixo=545 esquerda=546 direita=547. Analógicos: ABS 0/1 (esquerdo) e 3/4 (direito), faixa −900..900.

O kernel é 32 bits e manda eventos de 16 bytes; compiladores novos usam `time_t` de 64 bits, então o código lê os eventos com campos fixos de 32 bits.

## Serviços mantidos
`retro-hotkeys` (volume e Select+volume = brilho), `sunxi-joypad`, `retro-battery`, `power-service`, brilho e áudio.

## Interface
- `S31emulationstation` só sobe a ES se `system.es.atstartup` ≠ 0.
- `/userdata/system/custom.sh` é executado no boot pelo `S99userservices`: é por ele que o MinUI sobe.
- Áudio: ALSA. Núcleos libretro em `/usr/lib/libretro`.
- O sistema não tem o comando `mountpoint`.

## Partições (como aparecem no PC)
| nome | conteúdo |
|---|---|
| Volumn | logo de boot, imagens de bateria |
| FEFD-2B20 | uImage, uInitrd |
| BATOCERA | batocera-boot.conf |
| disk | sistema (rootfs) |
| SHARE | /userdata/system (configurações; só grava como root) |
| DE72-ED20 | ROMs (/userdata/roms) |
