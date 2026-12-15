#!/usr/bin/env python3
"""Generate the ROM data: playfield rows, room records, sprites and text.

usage: gen.py <levels.txt> <out dir>
"""
import sys
from pathlib import Path

COLS, ROWS = 20, 11
HALVES = ROWS * 2
ROOM_SIZE = 45
MAX_ROWS = 128
ENEMY_TYPES = {"1": 1, "2": 2, "3": 3, "4": 4, "5": 5, "6": 11, "7": 12, "8": 13}
ARMORED = {"a": 1, "b": 2, "c": 3, "d": 4, "e": 5, "f": 11, "g": 12, "h": 13}
BOSS = 6
# The weakness chain (as in the PC game): Ape, Dynamite, Mage, Seahorse, Daisie,
# Techno, Mummy, Spike, and round again. Levels in that order; each stage's
# armored enemies and boss are weak to the weapon of the one before it.
CHAIN = [1, 6, 5, 3, 2, 0, 4, 7]
WEAK = {CHAIN[i]: CHAIN[i - 1] + 1 for i in range(8)}          # level -> weapon id
ARMOR_WEAPON = dict(WEAK)
for k in range(5):                                             # castle: the chain goes on
    ARMOR_WEAPON[9 + k] = CHAIN[(7 + k) % 8] + 1
FIRST_CASTLE = 9            # levels 10-14 are the castle

# ---------------------------------------------------------------- level text


def parse(path):
    levels, room = [], None
    for ln, line in enumerate(Path(path).read_text().splitlines(), 1):
        line = line.rstrip()
        if not line or line.startswith(";"):
            continue
        if line.startswith("level"):
            levels.append([])
        elif line in ("room", "boss"):
            room = {"boss": line == "boss", "rows": [], "line": ln}
            levels[-1].append(room)
        else:
            if len(line) != COLS:
                sys.exit(f"{path}:{ln}: row must have {COLS} columns")
            room["rows"].append(line)
    for i, lv in enumerate(levels):
        for j, r in enumerate(lv):
            if len(r["rows"]) != ROWS:
                sys.exit(f"level {i+1} room {j+1}: needs {ROWS} rows")
            if r["boss"] != (j == len(lv) - 1):
                sys.exit(f"level {i+1}: the boss room must be the last one")
    return levels


# ---------------------------------------------------------------- half rows


def half_row(cells, top, ladder_col, opened, phase=0):
    """One 8-line strip: (40 playfield pixels, wall, floor, spike, ladder)."""
    pix, wall, floor, spike, ladder = [], [], [], [], 0
    for c, ch in enumerate(cells):
        if ch in "DM" and opened:
            ch = "."
        w = f = s = 0
        p = (0, 0)
        if ch in "#M":
            p, w, f = (1, 1), 1, 1
        elif ch in "=T":
            if top:
                p, f = (1, 1), 1
        elif ch in "xo":                # disappearing block, drawn dashed
            if top and ch == "xo"[phase]:
                # dashed, but flush with the surface you can stand on: the run
                # starts with a dash at its left edge and ends with one at its right
                left = c > 0 and cells[c - 1] == ch
                right = c + 1 < len(cells) and cells[c + 1] == ch
                p = (1, 1) if left == right else ((0, 1) if left else (1, 0))
                f = 1
        elif ch == "^":
            p = (1, 0) if top else (1, 1)
            s = 1
        elif ch == "D":
            p, w, f = ((1, 1) if top else (0, 1)), 1, 1
        if ch in "HT":
            ladder = 1
        pix += p
        wall.append(w)
        floor.append(f)
        spike.append(s)
    return (tuple(pix), tuple(wall), tuple(floor), tuple(spike), ladder)


def pf_bytes(pix20):
    """20 playfield pixels (left to right) -> PF0, PF1, PF2."""
    pf0 = sum(pix20[i] << (4 + i) for i in range(4))
    pf1 = sum(pix20[4 + i] << (7 - i) for i in range(8))
    pf2 = sum(pix20[12 + i] << i for i in range(8))
    return pf0, pf1, pf2


def col_bytes(bits):
    out = [0, 0, 0]
    for c, b in enumerate(bits):
        if b:
            out[c >> 3] |= 0x80 >> (c & 7)
    return out


class Rows:
    def __init__(self):
        blank = (tuple([0] * 40), (0,) * 20, (0,) * 20, (0,) * 20, 0)
        self.list = [blank]          # id 0 = kernel terminator, never reused
        self.index = {}

    def get(self, row):
        if row not in self.index:
            self.index[row] = len(self.list)
            self.list.append(row)
        return self.index[row]


# ---------------------------------------------------------------- rooms


def reachable(rows, targets):
    """Coarse jump/fall/climb search over standing cells (design aid)."""
    def ch(c, r):
        if not (0 <= c < COLS and 0 <= r < ROWS):
            return "#"
        return rows[r][c]

    def solid(c, r):
        return ch(c, r) == "#"

    def stand(c, r):
        if solid(c, r) or ch(c, r) == "^":
            return False
        return ch(c, r + 1) in "#=THDxo" or ch(c, r) in "HT"

    start = next((c, r) for r in range(ROWS) for c in range(COLS)
                 if rows[r][c] == "P")
    seen, todo = {start}, [start]
    while todo:
        c, r = todo.pop()
        nxt = []
        if ch(c, r) in "HT" or ch(c, r + 1) in "HT":
            nxt += [(c, r - 1), (c, r + 1)]
        for up in (0, 1, 2):                      # rows risen before drifting
            if any(solid(c, r - k) for k in range(1, up + 1)):
                break
            for d in (-1, 1):
                for dist in range(1, 5):
                    x = c + d * dist
                    if solid(x, r - up):
                        break
                    y = r - up
                    while y < ROWS and not stand(x, y) and ch(x, y) != "^" \
                            and not solid(x, y):
                        y += 1
                    if y < ROWS and stand(x, y):
                        nxt.append((x, y))
        for p in nxt:
            if p not in seen and (stand(*p) or ch(*p) in "HT."):
                if stand(*p) or ch(c, r) in "HT":
                    seen.add(p)
                    todo.append(p)
    # hittable: the player stands on the target's row, or up to 2 rows below it
    # (a jump-shot reaches that high)
    stood = {r for _, r in seen}
    return [t for t in targets if not stood & {t[1], t[1] + 1, t[1] + 2}]


def door_row(grid, boss, where):
    """Map row of the door's upper half. Boss rooms have none."""
    cells = [(c, r) for r, line in enumerate(grid) for c, ch in enumerate(line) if ch == "D"]
    if boss:                    # no door; a shutter (M) uses the same swap
        if cells:
            sys.exit(f"{where}: a boss room has no door")
        rows = sorted({r for r, line in enumerate(grid) if "M" in line})
        if rows and (len(rows) != 2 or rows[1] != rows[0] + 1):
            sys.exit(f"{where}: the shutter is two rows high")
        return rows[0] if rows else 8
    r = cells[0][1] if cells else 0
    if cells != [(COLS - 1, r), (COLS - 1, r + 1)] or not 1 <= r <= ROWS - 3:
        sys.exit(f"{where}: the door is two D, one above the other, in column {COLS}")
    if grid[r + 2][COLS - 2] not in "#=T":
        sys.exit(f"{where}: the door needs a platform or wall below its left side")
    if "#" in (grid[r][COLS - 2], grid[r + 1][COLS - 2]):
        sys.exit(f"{where}: a wall blocks the left side of the door")
    if any(grid[y][COLS - 1] not in "#D" for y in range(ROWS - 1)):
        sys.exit(f"{where}: column {COLS} must be wall apart from the door")
    return r


def blocks(grid, rows, boss, door, ladder_col, where):
    """(half row, id in phase 0, id in phase 1) for up to two rows of blocks."""
    where_rows = [r for r, line in enumerate(grid) if "x" in line or "o" in line]
    if len(where_rows) > 2 or (boss and where_rows):
        sys.exit(f"{where}: blocks go in at most two rows of a normal room")
    out = []
    for r in where_rows:
        if 2 * door <= 2 * r < 2 * door + 4:
            sys.exit(f"{where}: no blocks level with the door")
        out += [2 * r] + [rows.get(half_row(grid[r], True, ladder_col, False, p)) for p in (0, 1)]
    return out + [255, 0, 0] * (2 - len(where_rows))


def build_room(room, rows, level, number):
    grid = room["rows"]
    where = f"level {level+1} room {number+1}"
    ladders = {c for r in grid for c, ch in enumerate(r) if ch in "HT"}
    if len(ladders) > 1:
        sys.exit(f"{where}: only one ladder column per room")
    ladder_col = ladders.pop() if ladders else None

    if ladder_col is not None:                  # nothing that stays put may guard a ladder
        for r, line in enumerate(grid):
            for c, ch in enumerate(line):
                if ch in "1a5e" and abs(c - ladder_col) < 3:
                    sys.exit(f"{where}: the {ch} in column {c+1} is too close to the ladder "
                             f"(column {ladder_col+1}): keep static enemies 3 columns away")
    for line in grid:                           # a charger needs room to be seen coming
        for c, ch in enumerate(line):
            if ch in "8h" and c > COLS - 6:
                sys.exit(f"{where}: the {ch} in column {c+1} is too close to the door: "
                         f"keep chargers 4 columns away")
    start, enemies = None, []
    for r, line in enumerate(grid):
        for c, ch in enumerate(line):
            if ch == "P":
                start = (c * 8, r * 8)
            elif ch in ENEMY_TYPES:
                enemies.append((ENEMY_TYPES[ch], c, r))
            elif ch in ARMORED:
                if level in (1, 8):
                    sys.exit(f"{where}: Deep Jungle (first of the chain) and the intro stage cannot have armored enemies")
                enemies.append((ARMORED[ch] | ARMOR_WEAPON[level] << 4, c, r))
            elif ch == "B":
                enemies.append((BOSS, c, r))
    if start is None:
        sys.exit(f"{where}: no P")
    if len(enemies) > 3:
        sys.exit(f"{where}: more than 3 enemies")
    if room["boss"] and [e[0] for e in enemies] != [BOSS]:
        sys.exit(f"{where}: a boss room holds exactly one B")

    if not room["boss"]:
        missing = reachable(grid, [(19, door_row(grid, False, where) + 1)] + [(c, r) for t, c, r in enemies if t & 15 != 3])  # bees come down
        if missing:
            print(f"WARNING {where}: maybe unreachable rows: {missing}")

    door = door_row(grid, room["boss"], where)
    ids, opened = [], []
    for h in range(HALVES):
        line, top = grid[h // 2], h % 2 == 0
        ids.append(rows.get(half_row(line, top, ladder_col, False)))
        if 2 * door <= h < 2 * door + 4:
            opened.append(rows.get(half_row(line, top, ladder_col, True)))

    rec = [0 if ladder_col is None else ladder_col * 8, start[0], start[1]]
    for i in range(3):
        if i < len(enemies):
            t, c, r = enemies[i]
            rec += [t, c * 8, r * 8]
        else:
            rec += [0, 0, 0]
    rec += ids + opened + [2 * door] + blocks(grid, rows, room["boss"], door, ladder_col, where)
    assert len(rec) == ROOM_SIZE
    return rec


# ---------------------------------------------------------------- sprites

SPRITES = {
    "PlStand": "..XXXX.. .XXXXXX. .X.XX.X. ..XXXX.. XXXXXXXX X.XXXX.X ..X..X.. .XX..XX.",
    "PlRun":   "..XXXX.. .XXXXXX. .XX.X.X. ..XXXX.. .XXXXXXX X.XXXX.. ..XX.XX. .XX...XX",
    "PlRun2":  "..XXXX.. .XXXXXX. .XX.X.X. ..XXXX.. ..XXXX.. ..XXXXX. ...XX... ...XXX..",
    "PlJump":  "..XXXX.. .XXXXXXX .X.XX.XX X.XXXX.. XXXXXXX. ..XXXXX. .XX...XX XX......",
    "PlClimb": "..XXXX.X .XXXXXXX .XXXXXXX XXXXXX.. X.XXXX.. ..XXXX.. ..X..XX. ..XX....",
    "EnHelm":  "........ ........ ..XXXX.. .XXXXXX. XXXXXXXX XXXXXXXX XXXXXXXX .XX..XX.",
    "EnHelmO": "..XXXX.. .XXXXXX. XXXXXXXX ........ .XX..XX. .X.XX.X. ..XXXX.. .XX..XX.",
    "EnWalk":  "..XXXX.. .X.XX.X. .XXXXXX. ..X..X.. .XXXXXX. XXXXXXXX ..X..X.. .XX..XX.",
    "EnBee":   "XX....XX XXX..XXX .XXXXXX. ..X..X.. ..XXXX.. ..X..X.. ..XXXX.. ...XX...",
    "EnJump":  "...XX... ..XXXX.. .X.XX.X. XXXXXXXX XXXXXXXX .X....X. X......X XX....XX",
    "EnTur":   "........ ..XXXX.. .XXXXXX. XXX..XXX .XXXXXX. ..XXXX.. .XXXXXX. XXXXXXXX",
    # bosses, drawn double width: Technobot, Ape, Daisie, Seahorse, Mummy, Mage,
    # Dynamite, Spike
    "Boss1":   "..XXXX.. .XXXXXX. XX.XX.XX XXXXXXXX .X.XX.X. XXXXXXXX .X....X. XX....XX",
    "Boss2":   "..XXXX.. XXX..XXX X.XXXX.X XXXXXXXX XXX..XXX XX.XX.XX XX....XX XXX..XXX",
    "Boss3":   ".X.XX.X. XXXXXXXX XX.XX.XX .XXXXXX. XXX..XXX ...XX... .XXXXXX. XX.XX.XX",
    "Boss4":   "..XXX... .XX.XX.. XXXXXX.. ...XXXX. ..XXXXXX .XXXXX.. .XX..... ..XXXX..",
    "Boss5":   "..XXXX.. .X....X. .XXXXXX. XXX.XXXX ..XXXX.. XXXX.XXX .XX..X.. XXX..XXX",
    "Boss6":   "...XX... ..XXXX.. .XXXXXX. XXXXXXXX ..X..X.. .XXXXXX. XXXXXXXX XXXXXXXX",
    "Boss7":   "....X.X. .....X.. ..XXXX.. .X.XX.X. XXXXXXXX X.XXXX.X ..X..X.. .XX..XX.",
    "Boss8":   "X..XX..X .X.XX.X. ..XXXX.. XXX..XXX XXXXXXXX ..XXXX.. .XX..XX. X.X..X.X",
    # Chaos City, the intro stage: Milonga
    "BossIntro": "..XXXX.. .X.XX.X. XXXXXXXX X.XXXX.X X.X..X.X ..XXXX.. ..X..X.. .XX..XX.",
    # castle weak points: Super Spinner, Gas Terror, Heavy Tank, Wasper, Dr. Destrin
    "Boss9":   "...XXX.. X..XXXX. XX.X..X. XXX..XXX XXX..XXX .X..X.XX .XXXX..X ..XXX...",
    "Boss10":  "..XXXX.. .X....X. X.XXXX.X X.X..X.X X.X..X.X X.XXXX.X .X....X. ..XXXX..",
    "Boss11":  "XXXXXXXX X......X ..XXXX.. XXX..XXX XXX..XXX ..XXXX.. X......X XXXXXXXX",
    "Boss12":  "XX....XX XXXX.XXX ..XXXXX. XXXXXXX. XXXXXXX. ..XXXXX. XXXX.XXX XX....XX",
    "EnBlade": "...XX... .X.XX.X. ..XXXX.. XXX..XXX XXX..XXX ..XXXX.. .X.XX.X. ...XX...",
    "EnBat":   "X......X XX.XX.XX XXXXXXXX XXXXXXXX .X.XX.X. ...XX... ........ ........",
    "EnCharge": ".......X ......XX .XXXXXXX XXXXXXXX XXXXXXXX XXXXXXXX .XX..XX. .XX..XX.",
    "Pickup":  "........ ........ ..XXXX.. .X.XX.X. .XXXXXX. .X.XX.X. ..XXXX.. ........",
    "Boom":    "........ ..X..X.. ...XX... .XXXXXX. .XXXXXX. ...XX... ..X..X.. ........",
    "Boom2":   "X..XX..X .X....X. ........ X..XX..X X..XX..X ........ .X....X. X..XX..X",
    "Boss13":  "..XXXX.. .XXXXXX. XXXXXXXX XX.XX.XX XXXXXXXX .XX..XX. .XXXXXX. .X.XX.X.",
}


def sprite_bytes(art):
    rows = art.split()
    assert len(rows) == 8 and all(len(r) == 8 for r in rows), art
    return [int(r.replace("X", "1").replace(".", "0"), 2) for r in reversed(rows)]


# ---------------------------------------------------------------- 3x5 font

FONT = {
    " ": "... ... ... ... ...", "A": ".X. X.X XXX X.X X.X", "B": "XX. X.X XX. X.X XX.",
    "C": ".XX X.. X.. X.. .XX", "D": "XX. X.X X.X X.X XX.", "E": "XXX X.. XX. X.. XXX",
    "F": "XXX X.. XX. X.. X..", "G": ".XX X.. X.X X.X .XX", "H": "X.X X.X XXX X.X X.X",
    "I": "XXX .X. .X. .X. XXX", "J": "..X ..X ..X X.X .X.", "K": "X.X X.X XX. X.X X.X",
    "L": "X.. X.. X.. X.. XXX", "M": "X.X XXX XXX X.X X.X", "N": "XX. X.X X.X X.X X.X",
    "O": ".X. X.X X.X X.X .X.", "P": "XX. X.X XX. X.. X..", "Q": ".X. X.X X.X XXX .XX",
    "R": "XX. X.X XX. X.X X.X", "S": ".XX X.. .X. ..X XX.", "T": "XXX .X. .X. .X. .X.",
    "U": "X.X X.X X.X X.X XXX", "V": "X.X X.X X.X X.X .X.", "W": "X.X X.X XXX XXX X.X",
    "X": "X.X X.X .X. X.X X.X", "Y": "X.X X.X .X. .X. .X.", "Z": "XXX ..X .X. X.. XXX",
    "0": "XXX X.X X.X X.X XXX", "1": ".X. XX. .X. .X. XXX", "2": "XX. ..X .X. X.. XXX",
    "3": "XX. ..X .X. ..X XX.", "4": "X.X X.X XXX ..X ..X", "5": "XXX X.. XX. ..X XX.",
    "6": ".XX X.. XXX X.X XXX", "7": "XXX ..X .X. .X. .X.", "8": "XXX X.X XXX X.X XXX",
    "9": "XXX X.X XXX ..X XX.", "(": ".X. X.. X.. X.. .X.", ")": ".X. ..X ..X ..X .X.",
    "-": "... ... XXX ... ...", "!": ".X. .X. .X. ... .X.",
}

TEXTS = [
    ("TxCopy", "(C) IURI"), ("TxName", "FIEDORUK"),
    *[(f"TxStage{i}", f"- STAGE {i} -") for i in range(1, 9)],
    *[(f"TxStage{i + 8}", f"- CASTLE {i} -") for i in range(1, 6)],
    ("TxArea9", "LAVA PIT"), ("TxArea10", "SPACE BASE"), ("TxArea11", "POWER GRID"),
    ("TxArea12", "FACTORY"), ("TxArea13", "FROZEN LAIR"),
    ("TxDone", "STAGE DONE"), ("TxPush", "PRESS FIRE"),
    ("TxArea1", "CHAOS CITY"), ("TxArea2", "DEEP JUNGLE"), ("TxArea3", "FLOWER FIELD"),
    ("TxArea4", "ATLANTIDA"), ("TxArea5", "SUN REALM"), ("TxArea6", "TRICK CASTLE"),
    ("TxArea7", "DARK MINE"), ("TxArea8", "CRYSTAL MAZE"),
    ("TxGot", "YOU GOT"),
    ("TxWpn1", "TIMED BOMB"), ("TxWpn2", "APE QUAKE"), ("TxWpn3", "PETALS"),
    ("TxWpn4", "SONAR WAVE"), ("TxWpn5", "DESERT STORM"), ("TxWpn6", "MAGIC STAR"),
    ("TxWpn7", "DYNAMITE"), ("TxWpn8", "SPIKED CHAIN"),
    ("TxEnd", "CONGRATS!"), ("TxThanks", "THE END"),
]

LOGO = "ROCKBOT"


def text_bytes(s):
    """48 pixels (12 cells of 4), stored as 6 columns of 5 rows, bottom up."""
    assert len(s) <= 12, s
    left = (48 - (len(s) * 4 - 1)) // 2
    bitmap = [[0] * 48 for _ in range(5)]
    for i, ch in enumerate(s):
        for y, line in enumerate(FONT[ch].split()):
            for x, p in enumerate(line):
                if p == "X":
                    bitmap[y][left + i * 4 + x] = 1
    out = []
    for col in range(6):
        for y in range(4, -1, -1):
            out.append(sum(bitmap[y][col * 8 + b] << (7 - b) for b in range(8)))
    return out


def logo_rows():
    pix = [[0] * 40 for _ in range(5)]
    x = (40 - (len(LOGO) * 5 - 1)) // 2
    big = {
        "R": "XXX. X..X XXX. X.X. X..X", "O": ".XX. X..X X..X X..X .XX.",
        "C": ".XXX X... X... X... .XXX", "K": "X..X X.X. XX.. X.X. X..X",
        "B": "XXX. X..X XXX. X..X XXX.", "T": "XXXX .XX. .XX. .XX. .XX.",
    }
    for ch in LOGO:
        for y, line in enumerate(big[ch].split()):
            for i, p in enumerate(line):
                pix[y][x + i] = int(p == "X")
        x += 5
    return [list(pf_bytes(r[:20])) + list(pf_bytes(r[20:])) for r in pix]


def hero_inc(path):
    """The 16x16 robot of the title screens, as two 8 pixel halves, bottom up."""
    art = path.read_text().split()
    if len(art) != 16 or any(len(r) != 16 or set(r) - set("#.") for r in art):
        sys.exit(f"{path}: 16 rows of 16 characters, # or .")
    txt = ""
    for name, x in (("HeroGfxL", 0), ("HeroGfxR", 8)):
        vals = [int(r[x:x + 8].replace("#", "1").replace(".", "0"), 2) for r in art]
        txt += f"{name}:\n" + byte_lines(vals[::-1])
    return txt


# ---------------------------------------------------------------- output


def byte_lines(values, per=12):
    return "".join("    .byte " + ",".join(f"${v:02x}" for v in values[i:i + per]) + "\n"
                   for i in range(0, len(values), per))


# ---------------------------------------------------------------- the ending walk
# NTSC hue -> nearest PAL hue (same table as src/colors.inc)
PAL_HUES = [0x0, 0x2, 0x2, 0x4, 0x6, 0x8, 0xA, 0xC, 0xD, 0xB, 0x9, 0x7, 0x5, 0x5, 0x3, 0x4]

# 20 playfield pixels, repeated across the screen, scrolled by the program
WALK_ROWS = [
    ".#.........#....#...",      # 0 stars
    "...#.....#......#...",      # 1 stars
    "...##.......####....",      # 2 cloud top
    "..######...#######..",      # 3 cloud middle
    ".##########.########.",     # 4 cloud base (20 pixels, see below)
    "..##....##....##....",      # 5 waves
    ".....##........##...",      # 6 lamp bulbs
    ".....#.........#....",      # 7 lamp posts
    "....###.......###...",      # 8 lamp feet
    "####################",      # 9 rail
    "##..##..##..##..##..",      # 10 truss
    ".##..##..##..##..##.",      # 11 truss, shifted
]
WALK_ROWS[4] = ".##########.######.."

# per phase: top, horizon, sea, wall, deck, truss, cloud, star (None: unseen), bulb, post
WALK_PHASES = [
    (0x86, 0x9C, 0x94, 0xB6, 0x04, 0x44, 0x0E, None, 0x0C, 0x04),   # day
    (0x88, 0x1E, 0x86, 0xB6, 0x04, 0x44, 0x1C, None, 0x0C, 0x04),   # afternoon
    (0x78, 0x2E, 0x74, 0xB4, 0x04, 0x44, 0x2E, None, 0x1C, 0x04),   # golden
    (0x4A, 0x2E, 0x64, 0xB4, 0x04, 0x44, 0x3E, None, 0x1E, 0x02),   # sunset
    (0x66, 0x4A, 0x62, 0xB2, 0x02, 0x42, 0x4A, 0x06, 0x1E, 0x02),   # dusk
    (0x84, 0x66, 0x62, 0xB2, 0x02, 0x42, 0x64, 0x0C, 0x1E, 0x02),   # evening
    (0x80, 0x84, 0x82, 0xB0, 0x00, 0x40, 0x84, 0x0E, 0x1E, 0x02),   # night
    (0x80, 0x82, 0x80, 0xB0, 0x00, 0x40, 0x82, 0x0E, 0x2E, 0x02),   # deep night
]


def walk_palette(phase):
    """Background and playfield colour of each of the 24 bands of 8 lines."""
    top, hor, sea, wall, deck, truss, cloud, star, bulb, post = phase

    def lum(c, d):
        return (c & 0xF0) | max(0, min(14, (c & 15) + d)) & 14

    sky = []
    for i in range(11):
        t = i / 10
        hue = (top if t < 0.5 else hor) >> 4
        sky.append(hue << 4 | round((top & 15) * (1 - t) + (hor & 15) * t) & 14)
    bk = sky + [sea, lum(sea, 2), lum(sea, -2)] + [wall] * 4 + [deck] * 5 + [lum(sea, -2)]
    pc = list(bk)
    for b in (1, 3):
        pc[b] = star if star is not None else bk[b]
    for b in (5, 6, 7):
        pc[b] = cloud
    pc[12] = lum(sea, 6)
    pc[14] = bulb
    pc[15] = pc[16] = pc[17] = post
    for b in range(18, 23):
        pc[b] = truss
    pc[23] = lum(sea, 6)
    return bk, pc


def walk_inc():
    def rows(patterns):
        out = []
        for p in patterns:
            assert len(p) == 20, p
            v = [c == "#" for c in p]
            out += [sum(v[i] << (4 + i) for i in range(4)),
                    sum(v[4 + i] << (7 - i) for i in range(8)),
                    sum(v[12 + i] << i for i in range(8))]
        return out

    txt = "; Generated by tools/gen.py - do not edit.\nWalkRows:\n" + byte_lines(rows(WALK_ROWS), 9)
    for name, col in (("WalkBK", 0), ("WalkPC", 1)):
        txt += f"{name}:\n"
        for variant, convert in (("    IFCONST PAL\n", lambda c: PAL_HUES[c >> 4] << 4 | c & 15),
                                 ("    ELSE\n", lambda c: c)):
            txt += variant
            for phase in WALK_PHASES:
                txt += byte_lines([convert(c) for c in walk_palette(phase)[col]], 12)
            txt += "    ENDIF\n" if variant.startswith("    ELSE") else ""
    # the hero, top four rows then bottom four, for each step of the walk
    frames = [sprite_bytes(SPRITES[n])[::-1] for n in ("PlRun", "PlStand", "PlRun2", "PlStand")]
    txt += "    IF (* & $FF) > 216\n    ds 256 - (* & $FF)\n    ENDIF\nWalkGfx:\n    .byte 0,0,0,0\n"
    for f in frames:
        txt += byte_lines(f, 4)
    return txt


def marks_inc(stages):
    """The title screen's stage marks: two playfield pixels each."""
    where, every = [], [0] * 6
    for i in range(stages):
        if i == 8:                      # the intro stage has no mark: two pixels that draw nothing
            where += [(0, 0), (0, 0)]
            continue
        slot = i - (i > 8)
        for p in (3 * slot + 1, 3 * slot + 2):
            half, q = divmod(p, 20)
            if q < 4:
                reg, mask = 0, 0x10 << q
            elif q < 12:
                reg, mask = 1, 0x80 >> (q - 4)
            else:
                reg, mask = 2, 1 << (q - 12)
            where.append((half * 3 + reg, mask))
            every[half * 3 + reg] |= mask
    return ("PipByte:\n" + byte_lines([w[0] for w in where])
            + "PipMask:\n" + byte_lines([w[1] for w in where])
            + "PipAll:\n" + byte_lines(every))


# ---------------------------------------------------------------- the stage select grid
GRID = [1, 2, 3, 4, 9, 5, 6, 7, 0]        # level of each slot, row by row (as on the PC); 9 = the castle
LOCK = "..XXXX.. .X....X. .X....X. XXXXXXXX XXXXXXXX XXX..XXX XXX..XXX XXXXXXXX"
SEL_BLOCKS = ([(0, 0, v) for v in range(4)]
              + [(1, lock, v) for lock in (0, 1) for v in range(4)]
              + [(2, 0, v) for v in range(4)])
SEL_TEXTS = [("SxSelect", "SELECT STAGE"), ("SxOver", "GAME OVER"),
             ("SxLocked", "LOCKED"), ("SxBeat", "BEAT ALL 8"), ("SxDone", "STAGE DONE"),
             ("SxA1", "INFOWAY"), ("SxA9", "CHAOS CITY"), ("SxW9", "NO WEAPON"), ("SxA2", "DEEP JUNGLE"), ("SxA3", "FLOWER FIELD"),
             ("SxA4", "ATLANTIDA"), ("SxA5", "SUN REALM"), ("SxA6", "TRICK CASTLE"),
             ("SxA7", "DARK MINE"), ("SxA8", "CRYSTAL MAZE"),
             *[(f"SxC{i}", f"- CASTLE {i} -") for i in range(1, 6)],
             ("SxW1", "TIMED BOMB"), ("SxW2", "APE QUAKE"), ("SxW3", "PETALS"),
             ("SxW4", "SONAR WAVE"), ("SxW5", "DESERT STORM"), ("SxW6", "MAGIC STAR"),
             ("SxW7", "DYNAMITE"), ("SxW8", "SPIKED CHAIN"),
             ("SxCA1", "LAVA PIT"), ("SxCA2", "SPACE BASE"), ("SxCA3", "POWER GRID"),
             ("SxCA4", "FACTORY"), ("SxCA5", "FROZEN LAIR")]


def select_inc():
    """Rows of the 3x3 portrait grid as 40 playfield pixels: three slots of 10
    (frame, 8 pixel picture, frame) with 3 between them. One block of 10 rows
    per grid row and cursor place; the castle in the middle has a lock variant."""
    def art_rows(level, lock):
        a = LOCK if lock else SPRITES[f"Boss{13 if level == 9 else level + 1}"]
        return [[int(ch == "X") for ch in r] for r in a.split()]

    cols = [[] for _ in range(6)]
    for r, lock, v in SEL_BLOCKS:
        slots = []
        for c in range(3):
            framed = v == c + 1
            art = art_rows(GRID[r * 3 + c], lock and GRID[r * 3 + c] == 9)
            cell = [[int(framed)] * 10]
            cell += [[int(framed)] + [p ^ int(framed) for p in row] + [int(framed)] for row in art]
            cell += [[int(framed)] * 10]
            slots.append(cell)
        for y in range(10):
            line = [0] * 2 + slots[0][y] + [0] * 3 + slots[1][y] + [0] * 3 + slots[2][y] + [0] * 2
            assert len(line) == 40
            for k, v8 in enumerate(list(pf_bytes(line[:20])) + list(pf_bytes(line[20:]))):
                cols[k].append(v8)
    # a table is 160 bytes in a 256 byte page (no page cross in the kernel): the rest of
    # each page holds texts, which must not cross a page either
    pending = list(SEL_TEXTS)

    def texts(n, used):
        out = ""
        while pending and used + 30 <= 256 and n:
            name, s = pending.pop(0)
            out += f"{name}:\n" + byte_lines(text_bytes(s), 15)
            used += 30
            n -= 1
        return out
    txt = ""
    names = ["SelPF0L", "SelPF1L", "SelPF2L", "SelPF0R", "SelPF1R", "SelPF2R"]
    for k, (name, data) in enumerate(zip(names, cols)):
        txt += f"    align 256\n{name}:\n" + byte_lines(data)
        if k < 5:
            txt += texts(3, 160)
    txt += "SelX:\n" + byte_lines([10 * i for i in range(len(SEL_BLOCKS))])
    txt += "SelGrid:\n" + byte_lines(GRID)
    txt += texts(2, 160 + len(SEL_BLOCKS) + 9)
    k = 0
    while pending:
        txt += "    align 256\n" + texts(8, 0)
    return txt


PW_TEXTS = [("PwTitle", "PASSWORD"), ("PwOk", "OK"), ("PwFire", "FIRE  MARK"),
            ("PwBack", "CANCEL")]


def pass_inc():
    """The password screen: cells of 8x5 pixels (off, on, and both with a frame
    for the cursor) and its texts."""
    cells = [
        [0, 0, 0x18, 0, 0],                         # off: a dot
        [0x3C] * 5,                                 # on: a block
        [0x7E, 0x42, 0x5A, 0x42, 0x7E],             # off with the cursor
        [0x7E, 0x7E, 0x7E, 0x7E, 0x7E],             # on with the cursor
    ]
    txt = "    align 256\n"
    for name, rows in zip(["PwOff", "PwOn", "PwOffC", "PwOnC"], cells):
        txt += f"{name}:\n" + byte_lines(rows)
    txt += "    align 256\n"
    for name, s in PW_TEXTS:
        txt += f"{name}:\n" + byte_lines(text_bytes(s), 15)
    return txt


def main():
    levels_path, out = sys.argv[1], Path(sys.argv[2])
    out.mkdir(parents=True, exist_ok=True)
    levels = parse(levels_path)
    rows = Rows()
    recs = [[build_room(r, rows, i, j) for j, r in enumerate(lv)]
            for i, lv in enumerate(levels)]
    n = len(rows.list)
    if n > MAX_ROWS:
        sys.exit(f"{n} different half rows, the kernel tables hold {MAX_ROWS}")

    # kernel tables: each one stays inside its page (no page-cross cycle)
    names = ["RowPF0L", "RowPF1L", "RowPF2L", "RowPF0R", "RowPF1R", "RowPF2R"]
    cols = [[] for _ in names]
    for pix, *_ in rows.list:
        for k, v in enumerate(list(pf_bytes(pix[:20])) + list(pf_bytes(pix[20:]))):
            cols[k].append(v)
    txt = ""
    for name, data in list(zip(names, cols)) + [("RowBL", [r[4] * 2 for r in rows.list])]:
        txt += f"    align 128\n{name}:\n" + byte_lines(data)
    (out / "rows_kernel.inc").write_text(txt)

    txt = f"ROW_COUNT = {n}\n"
    for kind, k in (("Wall", 1), ("Floor", 2), ("Spike", 3)):
        packed = [col_bytes(r[k]) for r in rows.list]
        for i in range(3):
            txt += f"{kind}{i}:\n" + byte_lines([p[i] for p in packed])
    txt += "LadderRows:\n" + byte_lines([r[4] for r in rows.list])
    (out / "rows_logic.inc").write_text(txt)
    # bank 3 needs its own copy of the wall and floor masks
    copy = txt[txt.index("Wall0:"):txt.index("Spike0:")]
    (out / "rows_actors.inc").write_text(copy.replace("Wall", "AWall").replace("Floor", "AFloor"))

    # room records: all of them in bank 7
    txt = ""
    for i in range(len(levels)):
        for j, rec in enumerate(recs[i]):
            txt += f"Room_{i+1}_{j+1}:\n" + byte_lines(rec)
    index = [f"Room_{i+1}_{j+1}" for i in range(len(levels)) for j in range(len(recs[i]))]
    assert len(index) < 256
    for name, op in (("RoomLo7", "<"), ("RoomHi7", ">")):    # short lines: dasm chokes on long ones
        txt += f"{name}:\n"
        for k in range(0, len(index), 8):
            txt += "    .byte " + ",".join(op + s for s in index[k:k + 8]) + "\n"
    (out / "rooms7.inc").write_text(txt)

    first, total = [], 0
    for i, lv in enumerate(levels):
        first.append(total)
        total += len(lv)
    txt = f"LEVEL_COUNT = {len(levels)}\nFIRST_CASTLE = {FIRST_CASTLE}\n"
    txt += f"ROOM_SIZE = {ROOM_SIZE}\n"
    txt += "LevelFirstRoom:\n" + byte_lines(first)
    txt += "LevelBossRoom:\n" + byte_lines([len(lv) - 1 for lv in levels])
    txt += "    MAC BOSSROOMS\n    .byte " + ",".join(str(len(lv) - 1) for lv in levels) + "\n    ENDM\n"
    (out / "levels.inc").write_text(txt)

    txt = "".join(f"Spr{name}:\n" + byte_lines(sprite_bytes(a)) for name, a in SPRITES.items())
    (out / "sprites.inc").write_text(txt)

    txt = ""
    for k, (name, s) in enumerate(TEXTS):
        if k % 8 == 0:
            txt += "    align 256\n"
        txt += f"{name}:\n" + byte_lines(text_bytes(s), 15)
    logo = logo_rows()
    for i, reg in enumerate(["LogoPF0L", "LogoPF1L", "LogoPF2L",
                             "LogoPF0R", "LogoPF1R", "LogoPF2R"]):
        txt += f"{reg}:\n" + byte_lines([logo[y][i] for y in range(4, -1, -1)])
    (out / "text.inc").write_text(txt)
    (out / "select.inc").write_text(select_inc())
    (out / "pass.inc").write_text(pass_inc())
    (out / "walk.inc").write_text(walk_inc())
    (out / "marks.inc").write_text(marks_inc(len(levels)))
    (out / "hero.inc").write_text(hero_inc(Path(levels_path).parent.parent / "art/hero.txt"))

    print(f"gen: {len(levels)} levels, {sum(map(len, recs))} rooms, {n} half rows")


if __name__ == "__main__":
    main()
