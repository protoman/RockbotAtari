#!/usr/bin/env python3
"""Just enough 2600 to test this game headless: 6502 (py65), TIA picture,
RIOT timer/ports, F4 banking, a Genesis pad line and a SaveKey.

Not a general emulator: no collision registers, no audio, no delays beyond
one CPU cycle on TIA writes. Verify anything delicate in Stella.
"""
import colorsys
import re
from pathlib import Path

from py65.devices.mpu6502 import MPU

ROOT = Path(__file__).resolve().parent.parent
LINE = 76


def ntsc(c):
    hue, lum = c >> 4, (c >> 1) & 7
    y = 0.05 + lum * 0.13
    if hue == 0:
        v = int(255 * min(1, y))
        return (v, v, v)
    angle = [0, 50, 32, 12, 355, 325, 290, 255, 232, 215, 195, 165, 130, 100, 75, 40][hue]
    r, g, b = colorsys.hls_to_rgb(angle / 360, min(0.85, y + 0.08), 0.7)
    return (int(r * 255), int(g * 255), int(b * 255))


class SaveKey:
    """24LC256 on SDA (SWCHA bit 2) / SCL (bit 3)."""

    def __init__(self, present=True):
        self.present = present
        self.mem = bytearray(b"\xff" * 32768)
        self.scl = self.sda = 1
        self.pull = False           # chip holding SDA low
        self.mode = None
        self.bits = self.byte = 0
        self.addr = 0
        self.writes = 0

    def lines(self, swacnt):
        sda = 0 if swacnt & 4 else 1
        scl = 0 if swacnt & 8 else 1
        if self.present:
            self.step(scl, sda)

    def step(self, scl, sda):
        if self.scl and scl and sda != self.sda:
            if not sda:                         # START
                self.mode, self.bits, self.byte = "ctrl", 0, 0
            else:                               # STOP
                self.mode = None
            self.pull = False
        elif scl and not self.scl and self.mode:        # rising: sample
            if self.mode == "read":
                self.bits += 1
                if self.bits == 9 and sda:      # master NACK
                    self.mode = None
            else:
                if self.bits < 8:
                    self.byte = self.byte << 1 | sda
                self.bits += 1
        elif not scl and self.scl and self.mode:        # falling: drive
            if self.mode == "read":
                if self.bits == 9:
                    self.addr = (self.addr + 1) & 0x7FFF
                    self.bits = 0
                self.pull = self.bits < 8 and not self.mem[self.addr] >> (7 - self.bits) & 1
            elif self.bits == 8:
                self.pull = True                # ACK
            elif self.bits == 9:
                self.pull = False
                b, self.byte, self.bits = self.byte, 0, 0
                if self.mode == "ctrl":
                    if b & 0xFE != 0xA0:
                        self.mode = None
                    elif b & 1:
                        self.mode = "read"
                        self.pull = not self.mem[self.addr] >> 7 & 1
                    else:
                        self.mode = "ah"
                elif self.mode == "ah":
                    self.addr, self.mode = (b & 0x7F) << 8, "al"
                elif self.mode == "al":
                    self.addr, self.mode = self.addr | b, "data"
                else:
                    self.mem[self.addr] = b
                    self.writes += 1
                    self.addr = (self.addr + 1) & 0x7FFF
        self.scl, self.sda = scl, sda

    def read_sda(self, swacnt):
        return 0 if (swacnt & 4 or self.pull) else 1


class Bus:
    def __init__(self, emu):
        self.e = emu

    def __getitem__(self, a):
        if isinstance(a, slice):
            return [self[i] for i in range(*a.indices(0x10000))]
        return self.e.read(a)

    def __setitem__(self, a, v):
        self.e.write(a, v)


class Emu:
    def __init__(self, rom=ROOT / "bin/rockbot.bin", savekey=True, genesis=False):
        self.rom = Path(rom).read_bytes()
        assert len(self.rom) == 32768
        self.sym = {}
        for line in (ROOT / "bin/rockbot.sym").read_text().splitlines():
            m = re.match(r"(\S+)\s+([0-9a-f]{4})\b", line)
            if m:
                self.sym[m[1]] = int(m[2], 16)
        self.bank = 7
        self.ram = bytearray(128)
        self.tia = [0] * 64
        self.key = SaveKey(savekey)
        self.genesis = genesis
        self.held = set()
        self.swacnt = 0
        self.timer = (0, 0)
        self.fresh = False
        self.work = {}
        self.pos = [0, 0, 0, 0, 0]
        self.grp_new = [0, 0]
        self.grp_old = [0, 0]
        self.clock = 0              # colour clocks rendered so far
        self.comb_line = -1
        self.pending = []
        self.lines = {}             # absolute scanline -> [160 colours]
        self.frame_start = 0
        self.frames = []            # (total lines, [visible rows])
        self.visible = []
        self.vsync = False
        self.log = None
        self.mpu = MPU(memory=Bus(self))
        self.mpu.pc = self.read(0xFFFC) | self.read(0xFFFD) << 8

    # ------------------------------------------------------------- bus
    def read(self, a):
        a &= 0x1FFF
        if a & 0x1000:
            if 0x1FF4 <= a <= 0x1FFB:
                self.bank = a - 0x1FF4
            return self.rom[self.bank * 4096 + (a & 0xFFF)]
        if a & 0x80:
            if a & 0x200:
                return self.io_read(a & 0x1F)
            return self.ram[a & 0x7F]
        return self.tia_read(a & 0x0F)

    def write(self, a, v):
        a &= 0x1FFF
        if a & 0x1000:
            if 0x1FF4 <= a <= 0x1FFB:
                self.bank = a - 0x1FF4
        elif a & 0x80:
            if a & 0x200:
                r = a & 0x1F
                if r == 0x16:
                    self.timer = (v, self.mpu.processorCycles + 3)
                    self.fresh = True
                elif r == 1:
                    self.swacnt = v
                    self.key.lines(v)
            else:
                self.ram[a & 0x7F] = v
        else:
            self.pending.append((a & 0x3F, v))

    def io_read(self, r):
        h = self.held
        if r == 0:          # SWCHA
            v = 0xFF
            for name, bit in (("right", 0x80), ("left", 0x40), ("down", 0x20), ("up", 0x10)):
                if name in h:
                    v &= ~bit
            if not self.key.read_sda(self.swacnt):
                v &= ~0x04
            return v
        if r == 2:          # SWCHB
            v = 0xFF & ~0x80            # right difficulty B
            if not getattr(self, "hard", False):
                v &= ~0x40              # left difficulty B (A reads 1)
            if "reset" in h:
                v &= ~1
            if "select" in h:
                v &= ~2
            return v
        if r == 4:          # INTIM
            value, start = self.timer
            t = self.mpu.processorCycles - start
            if self.fresh:  # cycles the code used before it started waiting
                self.fresh = False
                self.work[value] = max(self.work.get(value, 0), t)
            if t < value * 64:
                return max(0, (value * 64 - 1 - t) // 64)
            return (256 - (t - value * 64)) & 0xFF
        return 0

    def tia_read(self, r):
        if r == 0x09:       # INPT1: Genesis C, floating (low) without that pad
            return 0x80 if self.genesis and "c" not in self.held else 0
        if r == 0x0C:       # INPT4
            return 0 if "fire" in self.held else 0x80
        if r == 0x0D:
            return 0 if "fire2" in self.held else 0x80
        return 0

    # ------------------------------------------------------------- TIA
    def render(self, until):
        t = self.tia
        while self.clock < until:
            line, h = divmod(self.clock, 228)
            end = min(until, (line + 1) * 228)
            if line not in self.lines:
                self.lines[line] = bytearray(160)
            row = self.lines[line]
            x0, x1 = max(0, h - 68), max(0, end - line * 228 - 68)
            self.clock = end
            if x1 <= x0 or t[0x01] & 2:
                continue
            ctrl = t[0x0A]
            pf = []
            for half in range(2):
                for j in range(20):
                    k = 19 - j if half and ctrl & 1 else j
                    if k < 4:
                        pf.append(t[0x0D] >> (4 + k) & 1)
                    elif k < 12:
                        pf.append(t[0x0E] >> (11 - k) & 1)
                    else:
                        pf.append(t[0x0F] >> (k - 12) & 1)
            players = []
            for p in range(2):
                gfx = self.grp_old[p] if t[0x25 + p] & 1 else self.grp_new[p]
                if t[0x0B + p] & 8:
                    gfx = int(f"{gfx:08b}"[::-1], 2)
                mode = t[0x04 + p] & 7
                offs = [(0,), (0, 16), (0, 32), (0, 16, 32), (0, 64), (0,), (0, 32, 64), (0,)][mode]
                size = {5: 2, 7: 4}.get(mode, 1)
                players.append((gfx, offs, size))
            for x in range(x0, x1):
                if line == self.comb_line and x < 8:
                    continue
                c = t[0x09]
                bl = t[0x1F] & 2 and 0 <= (x - self.pos[4]) % 160 < 1 << (ctrl >> 4 & 3)
                if pf[x // 4]:
                    c = t[0x06 + x // 80] if ctrl & 2 else t[0x08]
                elif bl:
                    c = t[0x08]
                for p in (1, 0):
                    gfx, offs, size = players[p]
                    mis = t[0x1D + p] & 2 and (x - self.pos[2 + p]) % 160 < 1 << (t[0x04 + p] >> 4 & 3)
                    spr = False
                    if gfx:
                        for o in offs:
                            d = (x - self.pos[p] - o) % 160
                            if d < 8 * size and gfx >> (7 - d // size) & 1:
                                spr = True
                    if mis or spr:
                        c = t[0x06 + p]
                row[x] = c

    def tia_write(self, r, v, cycle):
        at = (cycle + 1) * 3
        self.render(at)
        if self.log is not None:
            self.log.append((cycle // LINE, cycle % LINE, r, v))
        h = (cycle * 3 + 3) % 228
        if r == 0x00:
            on = bool(v & 2)
            if on and not self.vsync:
                total = cycle // LINE - self.frame_start
                rows = [bytes(self.lines.get(n, bytes(160))) for n in self.visible]
                self.frames.append((total, rows))
                self.frame_start = cycle // LINE
                self.visible = []
                for n in [n for n in self.lines if n < cycle // LINE - 1]:
                    del self.lines[n]
            self.vsync = on
        elif r == 0x01:
            line = cycle // LINE
            if self.tia[1] & 2 and not v & 2:
                self.vis_from = line + (1 if cycle % LINE > 10 else 0)
            elif not self.tia[1] & 2 and v & 2 and hasattr(self, "vis_from"):
                self.visible = list(range(self.vis_from, line + (1 if cycle % LINE > 22 else 0)))
        if r in (0x10, 0x11, 0x12, 0x13, 0x14):
            player = r < 0x12
            x = h - 68 + (5 if player else 4) if h >= 68 else (3 if player else 2)
            self.pos[r - 0x10] = x % 160
        elif r == 0x2A:
            for i, reg in enumerate((0x20, 0x21, 0x22, 0x23, 0x24)):
                m = self.tia[reg] >> 4
                self.pos[i] = (self.pos[i] - (m - 16 if m > 7 else m)) % 160
            if h < 68:
                self.comb_line = cycle // LINE
        elif r == 0x2B:
            for reg in range(0x20, 0x25):
                self.tia[reg] = 0
        elif r == 0x1B:
            self.grp_new[0] = v
            self.grp_old[1] = self.grp_new[1]
        elif r == 0x1C:
            self.grp_new[1] = v
            self.grp_old[0] = self.grp_new[0]
        self.tia[r] = v

    # ------------------------------------------------------------- run
    def step(self):
        m = self.mpu
        m.step()
        if self.pending:
            cycle = m.processorCycles - 1
            for r, v in self.pending:
                if r == 0x02:       # WSYNC
                    m.processorCycles += -m.processorCycles % LINE
                else:
                    self.tia_write(r, v, cycle)
            self.pending.clear()

    def frame(self, *held):
        """Run until the next VSYNC with these inputs held."""
        self.held = set(held)
        n = len(self.frames)
        for _ in range(200000):
            self.step()
            if len(self.frames) > n:
                return self.frames[-1]
        raise RuntimeError(f"no VSYNC, pc=${self.mpu.pc:04x} bank {self.bank}")

    def run(self, n, *held):
        for _ in range(n):
            self.frame(*held)

    def tap(self, *held):
        self.frame(*held)
        self.frame()

    def __getitem__(self, name):
        return self.ram[self.sym[name] - 0x80]

    def __setitem__(self, name, v):
        self.ram[self.sym[name] - 0x80] = v

    def image(self, path, frames=1):
        """Save the last frame (or a blend of the last n, to see flicker)."""
        from PIL import Image
        shots = [f[1] for f in self.frames[-frames:]]
        h = max(len(s) for s in shots)
        img = Image.new("RGB", (160, h))
        for y in range(h):
            for x in range(160):
                best = 0
                for s in shots:
                    if y < len(s) and s[y][x]:
                        best = s[y][x]
                img.putpixel((x, y), ntsc(best))
        img.resize((640, h * 2), Image.NEAREST).save(path)
