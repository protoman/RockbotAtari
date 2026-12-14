#!/usr/bin/env python3
"""The game's music, all original, 150 BPM: the title theme (an electronic rock
loop) and the fanfare of the weapon screen (plays once).

usage: music.py <out.inc> <stage bass.inc>

Edit the bars below. One bar is 16 steps (sixteenth notes):
  A4  start a note      .  hold        -  silence
  k   kick drum         s  snare       h  hi-hat
Voice 0 carries bass, kick and snare, voice 1 the lead (hats in the intro).
The notes are written in A minor; the build picks the transposition and
octaves the TIA plays closest to in tune.
"""
import math
import sys


def groove(root, octave_up):
    """A driving bar: kick, bass, snare, bass with an octave jump."""
    r, o = root, octave_up
    return f"k . {r} {r} s . {o} {r} k {r} k {r} s . {o} {r}"


AM = groove("A2", "A3")
F = groove("F2", "F3")
G = groove("G2", "G3")
C = groove("C2", "C3")
E = groove("E2", "E3")
FILL = "k . E2 E2 s . E2 E2 k . s . s s s s"

HATS = "h . h . h . h h h . h . h . h h"
RIFF_AM = "A4 . - A4 . - C5 . D5 . C5 . A4 . G4 ."
RIFF_AM2 = "A4 . - A4 . - C5 . E5 . . . D5 . C5 ."
RIFF_F = "F4 . - F4 . - A4 . C5 . A4 . F4 . A4 ."
RIFF_G = "G4 . - G4 . - B4 . D5 . . . B4 . G4 ."

HOOK_1 = "E5 . . . . . D5 . C5 . . . A4 . . ."
HOOK_2 = "D5 . . . . . C5 . B4 . . . G4 . . ."
HOOK_3 = "C5 . B4 . C5 . D5 . E5 . . . G5 . . ."
HOOK_4 = "E5 . . . . . . . D5 . B4 . G#4 . . ."

# (voice 0, voice 1) bar by bar; each section is four bars
SECTIONS = [
    ([AM, AM, AM, FILL], [HATS, HATS, HATS, "-" + " ." * 15]),
    ([AM, AM, F, G], [RIFF_AM, RIFF_AM2, RIFF_F, RIFF_G]),
    ([AM, AM, F, G], [RIFF_AM, RIFF_AM2, RIFF_F, RIFF_G]),
    ([F, G, AM, AM], [HOOK_1, HOOK_2, HOOK_1, HOOK_3]),
    ([F, G, E, FILL], [HOOK_1, HOOK_2, HOOK_4, "- " + ". " * 14 + "."]),
]

# the fanfare: a rising call, an answer and a final hit, then silence
REST = "- " + ". " * 14 + "."
FANFARE = [
    ([
        "k . C3 C3 s . C3 C3 k . E3 . s . G3 .",
        "k . F3 F3 s . F3 F3 k . G3 . s s s s",
        "k . C3 . . . . . . . . . - . . .",
        REST,
    ], [
        "G4 . G4 G4 C5 . . . E5 . . . G5 . . .",
        "F5 . F5 F5 A5 . . . G5 . . . D5 . G5 .",
        "C6 . . . . . . . . . . . - . . .",
        REST,
    ]),
]

# the congratulations screen: a bright major tune that loops (bank 2 is nearly
# full: one section, three new bars)
END_A = "C5 . E5 . G5 . . . E5 . G5 . C6 . . ."
END_B = "B5 . . . G5 . . . D5 . G5 . B5 . . ."
END_C = "A5 . . . C6 . A5 . F5 . A5 . C6 . . ."
ENDING = [([C, G, F, C], [END_A, END_B, END_C, END_A])]

CLOCK = 31440.0                             # NTSC TIA audio clock
DIVIDER = {1: 15, 4: 2, 6: 31, 12: 6}       # AUDC -> clock divider
DRUMS = {"k": (15, 6, 0x90), "s": (8, 8, 0x70), "h": (8, 0, 0x30)}  # AUDC, AUDF, envelope
ENVELOPE = {"bass": 0x73, "lead": 0x67}     # volume << 4 | decay mask
TONES = {"bass": (6, 1), "lead": (12, 4)}
OCTAVES = {"bass": (-12, 0), "lead": (-12, 0)}
NAMES = {"C": 0, "C#": 1, "D": 2, "D#": 3, "E": 4, "F": 5,
         "F#": 6, "G": 7, "G#": 8, "A": 9, "A#": 10, "B": 11}


def midi(name):
    return NAMES[name[:-1]] + 12 * (int(name[-1]) + 1)


def tia(note, shape):
    """Closest (cents error, AUDF) for a note with one waveform."""
    want = 440 * 2 ** ((note - 69) / 12)
    return min((abs(1200 * math.log2(CLOCK / DIVIDER[shape] / (f + 1) / want)), f)
               for f in range(32))


def tokens(bars):
    out = []
    for bar in bars:
        t = bar.split()
        assert len(t) == 16, bar
        out += t
    return out


def tune(sections):
    """One key for both voices; one octave and waveform per voice."""
    voices = [(tokens(a), tokens(b)) for a, b in sections]
    written = {kind: [midi(t) for pair in voices for t in pair[v] if t[0].isupper()]
               for v, kind in enumerate(("bass", "lead"))}
    best = None
    for key in range(-5, 7):
        total, pick = 0, {}
        for kind, notes in written.items():
            err, octave, shape = min(
                (sum(min(tia(n + o + key, s)[0], 100) ** 2 for n in notes), o, s)
                for o in OCTAVES[kind] for s in TONES[kind])
            total += err
            pick[kind] = (octave + key, shape)
        if best is None or total < best[0]:
            best = (total, key, pick)
    total, key, pick = best
    rms = math.sqrt(total / sum(map(len, written.values())))
    print(f"music: transpose {key}, tuning error {rms:.0f} cents rms")
    return voices, pick


# the stages: bass only, one loop each of 32 steps of 8 frames (4 seconds)
GAME = [
    # Infoway, 2-8
    "C3 - C3 C3 - E3 - G3 C3 - C3 C3 - D3 - E3  C3 - C3 C3 - E3 - G3 A2 - A2 A2 - B2 - D3",
    "E2 E2 - E2 G2 - E2 - E2 E2 - E2 A2 - G2 -  E2 E2 - E2 G2 - E2 - D2 - D2 D3 - D2 - -",
    "D2 - D3 - D2 - D3 - C2 - C3 - C2 - C3 -  A#2 - A#3 - A#2 - A#3 - C3 - C3 - D3 - C3 -",
    "A2 - - A2 - - C3 - D3 - - D3 - - C3 -  A2 - - A2 - - G2 - E2 - - G2 - - - -",
    "C3 - G2 - E2 - G2 - C3 - G2 - E3 - D3 -  A2 - E2 - C2 - E2 - G2 - D2 - G2 - B2 -",
    "E2 F2 E2 - E2 F2 E2 - G2 G#2 G2 - E2 - - -  E2 F2 E2 - A2 - G2 - F2 - E2 - D#2 - E2 -",
    "G2 - G2 G2 - G2 A#2 - C3 - C3 C3 - A#2 G2 -  F2 - F2 F2 - F2 G2 - D#2 - D#2 F2 - D2 - -",
    "A2 C3 E3 C3 A2 C3 E3 C3 G2 B2 D3 B2 G2 B2 D3 B2  F2 A2 C3 A2 F2 A2 C3 A2 E2 G#2 B2 G#2 E2 - B2 -",
    # 9: Chaos City, the intro
    "A2 - A2 A3 - A2 G2 - A2 - A2 A3 - C3 - G2  F2 - F2 F3 - F2 F2 - G2 - G2 G3 - E2 G2 -",
    # castle 1-5
    "A2 - - - A2 - - - A#2 - - - A2 - - -  A2 - - - A2 - - - G2 - - - G#2 - - -",
    "D2 D2 - - D2 D2 - - D2 D2 - - F2 - E2 -  D2 D2 - - D2 D2 - - C2 C2 - - C#2 - - -",
    "E2 - E3 E2 - E3 E2 - F2 - F3 F2 - F3 F2 -  E2 - E3 E2 - E3 E2 - D#2 - D#3 D#2 - D#3 D#2 -",
    "C2 - C2 G2 - C2 - F#2 C2 - C2 G2 - F#2 - -  C2 - C2 G#2 - C2 - G2 C2 - C2 F#2 - F2 - -",
    "A2 A2 A3 A2 G#2 G#2 G#3 G#2 G2 G2 G3 G2 F#2 F#2 F#3 F#2  F2 F2 F3 F2 E2 E2 E3 E2 A2 - A2 - E3 - - -",
]


def game_bass():
    """Per stage: a waveform and a table of AUDF values, bit 7 set for a rest.
    Each stage takes the transposition the TIA plays closest to in tune."""
    waves, values, errors = [], [], []
    for line in GAME:
        steps = line.split()
        assert len(steps) == 32, line
        notes = [midi(t) for t in steps if t != "-"]
        err, key, octave, shape = min(
            (sum(min(tia(n + o + k, s)[0], 100) ** 2 for n in notes), k, o, s)
            for k in range(-5, 7) for o in OCTAVES["bass"] for s in TONES["bass"])
        errors.append(math.sqrt(err / len(notes)))
        waves.append(shape)
        values.append([0x80 if t == "-" else tia(midi(t) + key + octave, shape)[1]
                       for t in steps])
    print("music: stage bass, tuning error " + " ".join(f"{e:.0f}" for e in errors) + " cents")

    def rows(vs):
        return "".join("    .byte " + ",".join(f"${v:02x}" for v in vs[i:i + 16]) + "\n"
                       for i in range(0, len(vs), 16))

    # eight tunes fill what one index register can reach; the rest follow
    return ("; Generated by tools/music.py - do not edit.\n"
            "BassWave:\n" + rows(waves)
            + "GameBass:\n" + rows(sum(values[:8], []))
            + "CastleBass:\n" + rows(sum(values[8:], [])))


def main():
    open(sys.argv[2], "w").write(game_bass())
    table = []                              # (AUDC, AUDF, envelope)

    def code(entry):
        if entry not in table:
            table.append(entry)
        return table.index(entry) + 2       # 0 = hold, 1 = silence

    blocks, order = [], []
    for sections in (SECTIONS, FANFARE, ENDING):    # each song picks its own key
        voices, pick = tune(sections)
        for pair in voices:
            used = []
            for voice, kind in enumerate(("bass", "lead")):
                out = []
                for t in pair[voice]:
                    if t == ".":
                        out.append(0)
                    elif t == "-":
                        out.append(1)
                    elif t in DRUMS:
                        out.append(code(DRUMS[t]))
                    else:
                        shift, shape = pick[kind]
                        out.append(code((shape, tia(midi(t) + shift, shape)[1],
                                         ENVELOPE[kind])))
                if out not in blocks:
                    blocks.append(out)
                used.append(blocks.index(out))
            order.append(used)

    def lines(values):
        return "".join("    .byte " + ",".join(f"${v:02x}" for v in values[i:i + 16]) + "\n"
                       for i in range(0, len(values), 16))

    txt = ("; Generated by tools/music.py - do not edit.\n"
           f"MUS_FANFARE = {len(SECTIONS)}         ; also where the title loop ends\n"
           f"MUS_ENDING = {len(SECTIONS) + len(FANFARE)}         ; the looping end tune starts here\n"
           f"MUS_SECTIONS = {len(order)}\n")
    for i, name in ((0, "NoteC"), (1, "NoteF"), (2, "NoteE")):
        txt += f"{name}:\n" + lines([t[i] for t in table])
    for voice in (0, 1):
        for half, op in (("Lo", "<"), ("Hi", ">")):
            txt += f"Mus{voice}{half}:\n    .byte " + \
                   ",".join(f"{op}MusBlock{p[voice]}" for p in order) + "\n"
    for i, block in enumerate(blocks):
        txt += f"MusBlock{i}:\n" + lines(block)
    open(sys.argv[1], "w").write(txt)


if __name__ == "__main__":
    main()
