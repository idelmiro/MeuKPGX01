#!/usr/bin/env python3
"""8-bit boot sounds for MeuKPGX01 (square waves, 8-bit unsigned PCM WAV).

Usage: gerar-sons.py            (from the repository root)
Writes into pacote/boot/meukpgx01/:
  nota-NNN.wav   one note per boot step (NNN = bar percent); played in order
                 they form the boot melody, so the last note heard tells how
                 far the boot got
  pronto.wav     MinUI is up
  erro-roms.wav  the ROMs card (with MinUI) was not found
  erro-minui.wav MinUI keeps failing, the console is going to power off
and docs/melodia-boot.wav, the whole sequence as heard on a normal boot.
"""
import os, struct, math

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, 'pacote/boot/meukpgx01')
RATE = 22050


def hz(note):  # 'C5', 'A#3'
    names = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B']
    n, o = note[:-1], int(note[-1])
    return 440.0 * 2 ** ((names.index(n) + 12 * (o + 1) - 69) / 12)


def tone(note, ms, duty=0.5, vol=0.5, decay=4.0, vib=0.0):
    out = []
    n = int(RATE * ms / 1000)
    f = hz(note)
    ph = 0.0
    for i in range(n):
        t = i / RATE
        ff = f * (1 + vib * math.sin(2 * math.pi * 6 * t))
        ph = (ph + ff / RATE) % 1.0
        env = math.exp(-decay * t) * min(1.0, i / 40) * min(1.0, (n - i) / 80)
        out.append((1 if ph < duty else -1) * vol * env)
    return out


def rest(ms):
    return [0.0] * int(RATE * ms / 1000)


def wav(path, samples):
    data = bytes(max(0, min(255, int(128 + s * 127))) for s in samples)
    hdr = b'RIFF' + struct.pack('<I', 36 + len(data)) + b'WAVE'
    fmt = b'fmt ' + struct.pack('<IHHIIHH', 16, 1, 1, RATE, RATE, 1, 8)
    open(path, 'wb').write(hdr + fmt + b'data' + struct.pack('<I', len(data)) + data)


STEPS = [(10, 'C5'), (25, 'E5'), (40, 'G5'), (50, 'A5'), (60, 'C6'), (70, 'D6'), (80, 'E6'), (90, 'G6')]


def main():
    os.makedirs(OUT, exist_ok=True)
    notes = {}
    for pct, n in STEPS:
        notes[pct] = tone(n, 110, duty=0.5, vol=0.45, decay=6)
        wav(os.path.join(OUT, 'nota-%03d.wav' % pct), notes[pct])
    pronto = (tone('C6', 70, 0.25, 0.4, 3) + tone('E6', 70, 0.25, 0.4, 3) + tone('G6', 70, 0.25, 0.4, 3)
              + rest(20) + tone('C7', 420, 0.5, 0.45, 3, vib=0.006))
    wav(os.path.join(OUT, 'pronto.wav'), pronto)
    erro_roms = (tone('E4', 160, 0.125, 0.5, 1) + rest(60) + tone('C4', 160, 0.125, 0.5, 1)
                 + rest(60) + tone('A3', 400, 0.125, 0.5, 1.5))
    wav(os.path.join(OUT, 'erro-roms.wav'), erro_roms)
    erro_minui = (tone('G4', 120, 0.125, 0.5, 1) + rest(40) + tone('G4', 120, 0.125, 0.5, 1)
                  + rest(40) + tone('D#4', 500, 0.125, 0.5, 1.2, vib=0.01))
    wav(os.path.join(OUT, 'erro-minui.wav'), erro_minui)
    # preview: the boot as heard (notes spread over the boot, then "pronto")
    seq = []
    for pct, _ in STEPS:
        seq += notes[pct] + rest(250)
    seq += rest(300) + pronto + rest(800) + erro_roms + rest(800) + erro_minui
    os.makedirs(os.path.join(ROOT, 'docs'), exist_ok=True)
    wav(os.path.join(ROOT, 'docs/melodia-boot.wav'), seq)


if __name__ == '__main__':
    main()
