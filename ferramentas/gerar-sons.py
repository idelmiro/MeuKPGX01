#!/usr/bin/env python3
"""8-bit boot sounds for MeuKPGX01, in three acts like the PlayStation boot
(soft low synth -> reversed "swoosh" -> bright bells), made from NES-style
voices: square, 4-bit triangle and LFSR noise. 8-bit unsigned PCM WAV.

Usage: gerar-sons.py            (from the repository root)
Writes into pacote/boot/meukpgx01/:
  nota-NNN.wav    act 1: one low note per boot step (NNN = bar percent), long
                  and fading, cut by the next step; the last note heard tells
                  how far the boot got
  swoosh.wav      act 2: only when the ROMs card with MinUI was found
                  (like the PlayStation swoosh, only with a good disc)
  pronto.wav      act 3: bells, MinUI is up
  erro-roms.wav   no ROMs card: a dissonant, falling low cluster
  erro-minui.wav  MinUI keeps failing: detuned bells sinking
and docs/melodia-boot.wav: the whole boot as heard, then the two errors.
"""
import os, struct, math

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, 'pacote/boot/meukpgx01')
RATE = 22050


def hz(note):
    names = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B']
    n, o = note[:-1], int(note[-1])
    return 440.0 * 2 ** ((names.index(n) + 12 * (o + 1) - 69) / 12)


def silence(ms):
    return [0.0] * int(RATE * ms / 1000)


def voice(kind, note, ms, vol=0.4, attack=5, decay=3.0, vib=0.0, bend=0.0, duty=0.5):
    """kind: square | triangle (4-bit steps, like the NES) ; bend: octaves over the note"""
    n = int(RATE * ms / 1000)
    f0 = hz(note) if isinstance(note, str) else note
    out, ph = [], 0.0
    for i in range(n):
        t = i / RATE
        f = f0 * 2 ** (bend * i / n) * (1 + vib * math.sin(2 * math.pi * 5.5 * t))
        ph = (ph + f / RATE) % 1.0
        if kind == 'square':
            s = 1.0 if ph < duty else -1.0
        else:
            tri = 4 * ph - 1 if ph < 0.5 else 3 - 4 * ph
            s = round(tri * 7.5) / 7.5
        env = min(1.0, t * 1000 / attack) * math.exp(-decay * t) * min(1.0, (n - i) / 120)
        out.append(s * vol * env)
    return out


def noise_swoosh(ms, vol=0.35):
    """NES-style LFSR noise, played 'reversed': swells, gets brighter, cuts."""
    n = int(RATE * ms / 1000)
    out, reg, hold, val = [], 1, 0, 0.0
    for i in range(n):
        x = i / n
        period = max(1, int(24 - 22 * x))            # faster clock = brighter
        if hold <= 0:
            bit = (reg ^ (reg >> 1)) & 1
            reg = (reg >> 1) | (bit << 14)
            val = 1.0 if reg & 1 else -1.0
            hold = period
        hold -= 1
        env = (x ** 2.2) * min(1.0, (n - i) / 60)
        out.append(val * vol * env)
    return out


def mix(*tracks):
    n = max(len(t) for t in tracks)
    return [sum(t[i] for t in tracks if i < len(t)) for i in range(n)]


def at(ms, samples):
    return silence(ms) + samples


def echo(samples, delay_ms=110, fb=0.45, times=3):
    out = list(samples) + silence(delay_ms * times)
    d = int(RATE * delay_ms / 1000)
    for k in range(1, times + 1):
        g = fb ** k
        for i, s in enumerate(samples):
            out[i + d * k] += s * g
    return out


def wav(path, samples):
    peak = max(1e-9, max(abs(s) for s in samples))
    k = 0.95 / peak if peak > 0.95 else 1.0
    data = bytes(max(0, min(255, int(128 + s * k * 127))) for s in samples)
    hdr = b'RIFF' + struct.pack('<I', 36 + len(data)) + b'WAVE'
    fmt = b'fmt ' + struct.pack('<IHHIIHH', 16, 1, 1, RATE, RATE, 1, 8)
    open(path, 'wb').write(hdr + fmt + b'data' + struct.pack('<I', len(data)) + data)


# act 1: soft low synth, one note per bar step (a slow rising C major line)
STEPS = [(10, 'C3'), (25, 'G3'), (40, 'C4'), (50, 'E4'), (60, 'G4'), (70, 'A4'), (80, 'B4'), (90, 'C5')]


def main():
    os.makedirs(OUT, exist_ok=True)
    notes = {}
    # long, slowly fading notes: each one keeps sounding until the next boot
    # step cuts it (boot-custom.sh), so there is no silent gap between steps;
    # the first one is the longest (udev and the card take a few seconds)
    def long_note(n, ms):
        return mix(voice('triangle', n, ms, 0.55, attack=30, decay=0.55, vib=0.003),
                   voice('square', n, ms, 0.07, attack=30, decay=1.2, duty=0.25))
    for pct, n in STEPS:
        if pct == 10:   # opening: a short pickup note leading into a long C
            notes[pct] = (mix(voice('triangle', 'G2', 220, 0.5, attack=15, decay=2),
                              voice('square', 'G2', 220, 0.06, attack=15, decay=3, duty=0.25))
                          + long_note(n, 6000))
        else:
            notes[pct] = long_note(n, 3500)
        wav(os.path.join(OUT, 'nota-%03d.wav' % pct), notes[pct])

    swoosh = noise_swoosh(700)
    wav(os.path.join(OUT, 'swoosh.wav'), swoosh)

    bells = []
    for t, n in ((0, 'C6'), (90, 'G6'), (180, 'C7'), (270, 'E7')):
        bells.append(at(t, voice('square', n, 520, 0.22, attack=2, decay=7, duty=0.125)))
    bells.append(at(270, voice('triangle', 'C4', 700, 0.4, attack=10, decay=2.5)))
    pronto = echo(mix(*bells))
    wav(os.path.join(OUT, 'pronto.wav'), pronto)

    # errors: dissonant (tritone / minor second) and falling, slightly detuned
    erro_roms = mix(voice('triangle', 'C3', 1300, 0.55, attack=40, decay=1.2, bend=-0.35),
                    voice('square', 'F#3', 1300, 0.12, attack=60, decay=1.5, bend=-0.4, duty=0.125, vib=0.012),
                    at(250, voice('square', 'C#4', 1000, 0.08, attack=80, decay=2, bend=-0.5, duty=0.125)))
    wav(os.path.join(OUT, 'erro-roms.wav'), erro_roms)
    sad = []
    for t, n in ((0, 'E7'), (110, 'C7'), (220, 'G#6'), (330, 'E6')):
        sad.append(at(t, voice('square', n, 600, 0.2, attack=2, decay=4, duty=0.125, bend=-0.08, vib=0.015)))
    sad.append(at(330, voice('triangle', 'F#3', 1100, 0.45, attack=30, decay=1.5, bend=-0.3)))
    erro_minui = echo(mix(*sad), 140, 0.4, 2)
    wav(os.path.join(OUT, 'erro-minui.wav'), erro_minui)

    # preview: a normal boot, then the two errors
    seq = []
    gaps = {10: 3500, 25: 3000, 40: 600, 50: 400, 60: 900, 70: 500, 80: 300, 90: 700}  # ms, measured boot
    for pct, _ in STEPS:
        cut = int(RATE * gaps[pct] / 1000)
        part = notes[pct][:cut]
        fade = min(len(part), 300)
        for i in range(fade):
            part[len(part) - fade + i] *= 1 - i / fade
        seq += part
    seq += swoosh + pronto + silence(1200) + erro_roms + silence(1000) + erro_minui
    os.makedirs(os.path.join(ROOT, 'docs'), exist_ok=True)
    wav(os.path.join(ROOT, 'docs/melodia-boot.wav'), seq)


if __name__ == '__main__':
    main()
