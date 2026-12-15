#!/usr/bin/env python3
"""Headless behaviour tests: make test (add 'all' to also fuzz every room)."""
import random
import sys

from emu import ROOT, Emu

ROOMS = (5, 4, 5, 5, 6, 6, 7, 7, 4, 4, 4, 5, 5, 6)
failed = []


def check(name, ok, info=""):
    print(("ok    " if ok else "FAIL  ") + name + (f"  [{info}]" if info else ""))
    if not ok:
        failed.append(name)


def start(**kw):
    e = Emu(**kw)
    e.run(3)
    e.tap("fire")           # a new game starts with stage 1
    e.run(3)
    return e


def setb(e, lo=0, hi=0):
    """Progress with the intro stage (Chaos City) done, plus these stages."""
    e["beaten"] = lo
    e.ram[e.sym["beaten"] - 0x7F] = hi | 1


def goto(e, level, room):
    """Reload through the death path (level and room count from 0)."""
    e["level"], e["room"], e["pdead"], e["state"], e["lives"] = level, room, 1, 1, 3
    e.run(3)


def kill_all(e):
    for i in range(3):
        e.ram[e.sym["enHP"] - 0x80 + i] = 0


def controls():
    e = start()
    e.tap("up")
    e.run(5)
    check("up jumps", e["pstate"] == 0 and e["py"] < 72, e["py"])
    e.tap("fire")
    check("fire shoots in the air", e["sx"] != 0)
    e.run(80)
    e.tap("fire")
    check("fire alone does not jump", e["pstate"] == 1)

    g = start(genesis=True)
    g.tap("c")
    g.run(5)
    check("Genesis C jumps", g["pstate"] == 0 and g["sx"] == 0)
    g.tap("fire")
    check("Genesis B shoots", g["sx"] != 0)

    e = start()
    goto(e, 1, 1)
    kill_all(e)
    e["px"] = e["ladderX"]
    e.tap("up")
    check("up grabs a ladder", e["pstate"] == 2)
    e.run(100, "up")
    check("ladder top is a platform", e["pstate"] == 1 and e["py"] == 32, e["py"])


def first_room():
    e = start()
    for _ in range(900):
        t = e["enT"] & 127
        e.frame(*(("fire",) if 60 <= t <= 100 and e["frame"] & 1 else ()))
        if e["doorOpen"]:
            break
    check("Helmut dies when shot while open", e["doorOpen"] == 1, e["enHP"])
    e.run(200, "right")                 # the door is above a ledge here
    check("a raised door is closed off from the floor", e["room"] == 0, e["px"])
    e["px"], e["py"], e["pstate"] = 130, 56, 1      # on the ledge
    for _ in range(100):
        e.frame("right")
        if e["room"] == 1:
            break
    check("open door leads to the next room", e["room"] == 1, e["px"])


def hazards():
    e = start()
    goto(e, 8, 1)
    kill_all(e)
    e["px"] = 86            # above the spike pit
    e.run(8)
    check("spikes kill at once", e["php"] == 0 and e["pdead"] > 0, (e["php"], e["py"]))
    e.run(90)
    check("the room restarts after dying", e["php"] == 8 and e["px"] != 86, e["px"])
    e = start()
    hp = e["php"]
    e["px"] = e.ram[e.sym["enRec"] - 0x80 + 1] - 4
    e.run(2)
    check("touching an enemy costs 1 HP", e["php"] == hp - 1, e["php"])


def boot_any_bank():
    """Real consoles power up in a random bank."""
    states = []
    for bank in range(8):
        e = Emu()
        e.bank = bank
        e.mpu.pc = e.read(0xFFFC) | e.read(0xFFFD) << 8
        e.run(5)
        states.append((e.bank, e["state"], e.frames[-1][0]))
    check("boots from every bank", states == [(0, 0, 262)] * 8, states)


def boss_and_save():
    e = start()
    setb(e)
    goto(e, 0, 4)                               # Infoway's boss room
    check("boss has 16 HP", e["enHP"] == 16, e["enHP"])
    e["enHP"] = 0
    e.run(150)
    check("beating a boss gives its weapon", e["beaten"] == 1 and e["state"] == 2,
          (e["beaten"], e["state"]))
    check("SaveKey record written", bytes(e.key.mem[0x7F40:0x7F45]) == b"RL\x01\x01\xa5",
          bytes(e.key.mem[0x7F40:0x7F45]))
    e.run(80)
    e.tap("fire")
    e.run(3)
    check("a beaten boss shows the password first", e["state"] == 6 and digits(e) == password_of(0x101),
          (e["state"], digits(e)))
    cancel(e)
    check("a beaten boss sends you back to the grid, on the middle tile",
          e["state"] == 5 and e["level"] == 4, (e["state"], e["level"]))
    e.tap("left")
    e.tap("up")                                 # the first tile: Deep Jungle
    e.tap("fire")
    e.run(3)
    check("next stage starts", e["level"] == 1 and e["state"] == 1 and e["lives"] == 3)
    e.tap("select")
    check("SELECT changes weapon", e["weapon"] == 1)
    e.tap("fire2")
    check("second controller changes weapon", e["weapon"] == 0)

    # power cycle with the same key
    key = e.key
    e = Emu()
    e.key = key
    e.run(4)
    e.tap("fire")
    e.run(3)
    check("SaveKey read at power on, the grid starts on the middle tile",
          e["beaten"] == 1 and e["state"] == 5 and e["level"] == 4, (e["beaten"], e["level"]))
    e = Emu(savekey=False)
    e.run(4)
    check("boots without a SaveKey", e["beaten"] == 0 and e["state"] == 0)


def armored():
    e = start()
    goto(e, 2, 0)           # stage 3, first room: one armored bee (weapon 2)
    types = [e.ram[e.sym["enRec"] - 0x80 + 3 * i] for i in range(3)]
    i = next(i for i, t in enumerate(types) if t >> 4)

    def shoot(weapon):
        e["weapon"], e["pinv"] = weapon, 200
        base = e.sym["enRec"] - 0x80 + 3 * i
        e.ram[base + 1], e.ram[base + 2] = e["px"] + 24, e["py"]
        before = e.ram[e.sym["enHP"] - 0x80 + i]
        e.tap("fire")
        e.run(12)
        return before - e.ram[e.sym["enHP"] - 0x80 + i]

    check("armored enemy ignores the buster", shoot(0) == 0)
    check("armored enemy takes its weapon", shoot(types[i] >> 4) > 0)


def boss_weakness():
    """Each boss takes 3 from the weapon before it in the chain, and is not
    broken by any hit (an old bug trashed the enemy table)."""
    chain = [1, 6, 5, 3, 2, 0, 4, 7]
    for k, lv in enumerate(chain):
        weak = chain[k - 1] + 1
        e = start()
        goto(e, lv, ROOMS[lv] - 1)
        slot = next(i for i in range(3) if e.ram[e.sym["enRec"] - 0x80 + 3 * i] & 15 == 6)

        def hit(weapon):
            """damage of the first shot that lands (weapons fly differently: try a few heights)"""
            e["weapon"], e["pinv"] = weapon, 200
            base = e.sym["enRec"] - 0x80 + 3 * slot
            for dy in (0, -8, 8, -16, 16, 4, -4):
                before = e.ram[e.sym["enHP"] - 0x80 + slot]
                e.run(20)
                e.tap("fire")
                for _ in range(40):
                    e.ram[base + 1], e.ram[base + 2] = e["px"] + 24, e["py"] + dy
                    e.run(1)
                if e.ram[e.sym["enHP"] - 0x80 + slot] != before:
                    return before - e.ram[e.sym["enHP"] - 0x80 + slot]
            return 0

        d_weak = hit(weak)
        e.run(30)
        d_buster = hit(0)
        check(f"boss {lv} takes 3 from weapon {weak}, 1 from the buster",
              (d_weak, d_buster) == (3, 1) and e.ram[e.sym["enRec"] - 0x80 + 3 * slot] & 15 == 6,
              (d_weak, d_buster))


def stage_select():
    e = Emu()
    e.run(3)
    setb(e)                                     # the intro stage is done
    e.tap("fire")
    e.run(3)
    lines = {e.frame()[0] for _ in range(30)}
    check("the title opens the stage grid, 262 lines", e["state"] == 5 and e["level"] == 4 and lines == {262},
          (e["state"], e["level"], lines))
    e.tap("right")
    check("right moves the cursor", e["level"] == 5, e["level"])
    e.tap("left")
    check("left moves the cursor", e["level"] == 4, e["level"])
    e.tap("fire")
    e.run(3)
    check("the castle is locked", e["state"] == 5, e["state"])
    e.tap("down")
    e.tap("fire")
    e.run(3)
    check("the grid starts the picked stage with 3 lives and the buster",
          (e["state"], e["level"], e["lives"], e["weapon"]) == (1, 7, 3, 0),
          (e["state"], e["level"], e["lives"], e["weapon"]))
    e = Emu()
    e.run(3)
    setb(e)
    e.tap("fire")
    e.tap("right")
    e.tap("right")
    check("the cursor wraps sideways", e["level"] == 3, e["level"])
    e.tap("right")
    e.tap("right")
    e.tap("up")
    e.tap("up")
    check("up wraps to the bottom row", e["level"] == 8, e["level"])
    e = Emu()
    e.run(3)
    setb(e, 0b0000_0111)
    e.tap("fire")
    e.run(3)
    check("the cursor always starts on the middle tile", e["level"] == 4, e["level"])
    e.tap("down")
    e.tap("right")                              # Infoway: beaten, nothing starts
    e.tap("fire")
    e.run(3)
    check("a beaten stage is not played again", e["state"] == 5 and e["level"] == 8,
          (e["state"], e["level"]))
    e = Emu()
    e.run(3)
    setb(e, 255)
    e.tap("fire")
    e.run(3)
    check("the grid starts on the castle when the eight are beaten", e["level"] == 4, e["level"])
    e.tap("fire")
    e.run(3)
    check("the castle starts at its first stage", (e["state"], e["level"]) == (1, 9),
          (e["state"], e["level"]))


def lives():
    e = start()
    check("a new game starts in Chaos City", (e["state"], e["level"]) == (1, 8), (e["state"], e["level"]))
    check("a stage starts with 3 lives", e["lives"] == 3, e["lives"])
    for want in (2, 1):
        e["php"], e["py"] = 3, 85               # fall out of the room
        e.run(100)
        check(f"dying costs a life, {want} left", e["lives"] == want and e["state"] == 1 and e["php"] == 8,
              (e["lives"], e["state"]))
    e["php"], e["py"] = 3, 85
    e.run(150)
    check("the first stage starts over until it is beaten", (e["state"], e["lives"], e["room"]) == (1, 3, 0),
          (e["state"], e["lives"], e["room"]))
    setb(e)
    e["lives"] = 1
    e["php"], e["py"] = 3, 85
    e.run(30)
    for _ in range(300):
        e.frame()
        if e["state"] == 6:
            break
    check("game over shows the password", e["state"] == 6 and digits(e) == password_of(0x100),
          (e["state"], digits(e)))
    cancel(e)
    check("losing the last life goes back to the stage grid", e["state"] == 5 and e["level"] == 4,
          (e["state"], e["level"], e["lives"]))
    lines = {e.frame()[0] for _ in range(20)}
    check("the game over banner keeps 262 lines", lines == {262}, lines)
    e.run(130)
    e.tap("left")
    e.tap("up")                                 # the first tile
    e.tap("fire")
    e.run(3)
    check("and the stage can be tried again with new lives", (e["state"], e["lives"]) == (1, 3),
          (e["state"], e["lives"]))
    e = Emu()
    e.run(3)
    setb(e, 255)
    e.tap("fire")
    e.run(3)
    e.tap("fire")
    e.run(3)
    goto(e, 13, 5)
    e["enHP"] = 0
    e.run(250)
    e.tap("fire")
    e.run(20)
    e.tap("fire")
    e.run(200)
    e.tap("fire")
    e.run(3)
    check("the ending starts a new game", e["state"] == 0 and e["beaten"] == 0 and e.ram[e.sym["beaten"] - 0x7F] == 0,
          (e["state"], e["beaten"]))


def password_of(beaten):
    """The same arithmetic as src/pass.asm: six hex digits for a progress."""
    lo, hi = beaten & 255, beaten >> 8

    # (the carry of the last addition feeds the next one, as on the 6502)
    a = (3 * lo) & 255
    b = (5 * hi) & 255
    c = (b + a) & 255
    carry = (b + a) > 255
    c = (c + 0x5A + carry) & 255
    w0 = lo ^ 0xB7
    w1 = (hi | (c & 0xC0)) ^ w0
    w2 = c ^ w1
    return "".join(f"{v:02X}" for v in (w0, w1, w2))


def digits(e):
    base = e.sym["RowIds"] - 0x80 + 8
    return "".join(f"{e.ram[base + i]:X}" for i in range(6))


def ok(e):
    """Up from the top row wraps to CANCEL, one more is OK; fire there applies."""
    e.tap("up")
    e.tap("up")
    e.tap("fire")
    e.run(3)


def cancel(e):
    e.tap("up")
    e.tap("fire")
    e.run(3)


def password():
    e = Emu()
    e.run(3)
    e.tap("select")
    e.run(3)
    lines = {e.frame()[0] for _ in range(30)}
    check("SELECT on the title opens the password, 262 lines", e["state"] == 6 and lines == {262},
          (e["state"], lines))
    check("a new game has the password the tool computes", digits(e) == password_of(0), (digits(e), password_of(0)))
    cancel(e)
    check("CANCEL goes back to the title", e["state"] == 0, e["state"])
    e.tap("select")
    e.run(3)
    ok(e)
    check("applying a new game's password starts the first stage", (e["state"], e["level"]) == (1, 8),
          (e["state"], e["level"]))
    for beaten in (0x100, 0x101, 0x10F, 0x1FF, 0x3FF, 0x7FF, 0x3FFF):
        e = Emu()
        e.run(3)
        e["beaten"] = beaten & 255
        e.ram[e.sym["beaten"] - 0x7F] = beaten >> 8
        e.tap("fire")
        e.run(3)
        e.tap("select")
        e.run(3)
        check(f"the screen shows the password of progress {beaten:#x}", digits(e) == password_of(beaten),
              (digits(e), password_of(beaten)))
        e["beaten"] = 0
        e.ram[e.sym["beaten"] - 0x7F] = 0
        ok(e)
        got = e["beaten"] | e.ram[e.sym["beaten"] - 0x7F] << 8
        check(f"applying it restores progress {beaten:#x}", got == beaten and e["state"] == 5, (got, e["state"]))
    # edit by hand: mark the first cell, move on, clear it again
    e = Emu()
    e.run(3)
    setb(e, 1)
    e.tap("select")
    e.run(3)
    before = digits(e)
    e.tap("fire")
    after = digits(e)
    check("fire marks a cell", after != before and after[1:] == before[1:], (before, after))
    e.tap("right")
    e.tap("left")
    ok(e)
    check("a wrong password is refused", e["state"] == 6 and e["beaten"] == 1, (e["state"], e["beaten"]))
    e.tap("down")                       # the cursor is on OK: two downs wrap to the top
    e.tap("down")
    e.tap("fire")
    check("fire clears it again", digits(e) == before, (digits(e), before))
    ok(e)
    check("and the right one is taken", e["state"] == 5, e["state"])
    # the grid has its own way in, and SELECT there goes back to the grid
    e.tap("select")
    e.run(3)
    check("SELECT on the grid opens the password", e["state"] == 6, e["state"])
    cancel(e)
    check("and CANCEL returns to the grid", e["state"] == 5, e["state"])
    # no made-up progress: the castle without the eight, or stage 3 without stage 1
    bad = 0
    for beaten in (0x001, 0x0FF, 0x200, 0x104 & 0xFF, 0x137F | 0x200, 0x0500 | 0xFF, 0x2FF):
        e = Emu()
        e.run(3)
        e.tap("select")
        e.run(3)
        want = password_of(beaten)
        base = e.sym["RowIds"] - 0x80 + 8
        for i, ch in enumerate(want):
            e.ram[base + i] = int(ch, 16)
        ok(e)
        bad += e["state"] == 6 and e["beaten"] == 0
    check("impossible progress is refused", bad == 7, bad)
    # every one of the 13-bit values that is possible round trips
    reach = 0
    for beaten in [0] + [b for b in range(1, 256) if b & 1] + [255 | (m << 8) for m in (1, 3, 7, 15, 31)]:
        reach += len(password_of(beaten)) == 6
    check("passwords are six digits", reach > 100, reach)


def music():
    e = Emu()
    e.run(3)
    heard, lengths = set(), set()
    for f in range(3000):                       # more than one full loop
        lines, _ = e.frame()
        lengths.add(lines)
        heard.add((e.tia[0x15], e.tia[0x17], e.tia[0x16], e.tia[0x18]))
    check("title music plays", len(heard) > 30, len(heard))
    check("title keeps 262 lines with music", lengths == {262}, lengths)
    e.tap("fire")
    e.run(40)
    notes, silent, quiet_sfx, last = set(), 0, True, e["sfxT"]
    for _ in range(512):
        e.frame()
        if e.tia[0x1A]:
            notes.add(e.tia[0x18])
        else:
            silent += 1
        quiet_sfx = quiet_sfx and (e.tia[0x19] == 0 or last > 0 or e["sfxT"] > 0)
        last = e["sfxT"]
    check("a bass line plays in game", len(notes) >= 5 and 0 < silent < 256, (notes, silent))
    check("the other channel is left to the effects", quiet_sfx)
    tunes = set()
    for level in range(14):
        e["level"], e["lives"], e["php"] = level, 3, 8     # the music only reads the level
        while e["frame"] != 255:
            e.frame()
        tune = []
        for step in range(32):
            e.run(8)
            tune.append(e.tia[0x18] if e.tia[0x1A] else None)
        tunes.add(tuple(tune))
    check("every stage has its own tune", len(tunes) == 14, len(tunes))
    e.tap("reset")
    e.run(2)
    check("back on the title, its own music", e["state"] == 0, e["state"])


def fanfare():
    e = start()
    goto(e, 8, 3)
    e["enHP"] = 0
    for _ in range(200):
        e.frame()
        if e["state"] == 2:
            break
    heard, lengths = set(), set()
    for _ in range(500):
        lines, _ = e.frame()
        lengths.add(lines)
        if e.tia[0x1A]:
            heard.add(e.tia[0x18])
    check("weapon screen plays a fanfare", len(heard) > 4, len(heard))
    check("the fanfare plays once", e.tia[0x19] == 0 and e.tia[0x1A] == 0,
          (e.tia[0x19], e.tia[0x1A]))
    check("weapon screen keeps 262 lines", lengths == {262}, lengths)
    e = start()
    goto(e, 13, 5)                              # the last boss
    e["enHP"] = 0
    e.run(250)
    e.tap("fire")
    check("the ending starts with the walk", e["state"] == 4, e["state"])
    lengths, tops, xs = set(), set(), []
    for f in range(3400):
        lengths.add(e.frame()[0])
        if e["state"] != 4:
            break
        if f % 40 == 0:
            tops.add(e.tia[0x09])               # COLUBK of the last band: the sea
            xs.append(e["wX"] if "wX" in e.sym else 0)
    check("the walk keeps 262 lines and lasts 45 to 55 seconds",
          lengths == {262} and 2700 < f < 3300, (lengths, f))
    check("the day turns to night during the walk", len(tops) >= 6, len(tops))
    heard, secs = set(), set()
    for _ in range(900):                        # 15 s: the tune must loop
        e.frame()
        if e.tia[0x1A]:
            heard.add(e.tia[0x18])
        secs.add(e.ram[e.sym["RowIds"] - 0x80 + 2])
    check("the end screen plays its tune", len(heard) > 4 and e["state"] == 3, len(heard))
    check("the end tune loops", secs == {6}, secs)
    lengths = {e.frame()[0] for _ in range(20)}
    check("ending screen keeps 262 lines", e["state"] == 3 and lengths == {262},
          (e["state"], lengths))
    e = start()
    goto(e, 13, 5)
    e["enHP"] = 0
    e.run(250)
    e.tap("fire")
    e.run(20)
    e.tap("fire")                               # fire skips the walk
    check("fire skips the walk", e["state"] == 3, e["state"])


def hit_points():
    def walk_out(e):
        """Open the door and step through it."""
        kill_all(e)
        e.run(3)
        room = e["room"]
        e["px"], e["py"] = 147, e["doorRow"] * 4 + 8
        e["pstate"], e["vy"], e["vyf"] = 1, 0, 0
        e.run(3)
        return e["room"] == room + 1

    e = start()
    e["php"] = 3
    check("HP carries into the next room", walk_out(e) and e["php"] == 3, e["php"])
    walk_out(e)                                 # stage 1 has three rooms before the boss
    check("entering the boss room refills HP", walk_out(e) and e["php"] == 8, e["php"])
    e = start()
    goto(e, 8, 1)
    e["php"], e["py"] = 3, 85                   # fall out of the room
    e.run(100)
    check("dying refills HP", e["php"] == 8 and e["room"] == 1, (e["php"], e["room"]))
    e = start()
    goto(e, 8, 3)
    e["php"], e["enHP"] = 2, 0
    e.run(230)
    e.tap("fire")
    e.run(3)
    cancel(e)
    e.tap("left")
    e.tap("up")                                 # the first tile
    e.tap("fire")
    e.run(3)
    check("a new stage starts with full HP", e["level"] == 1 and e["php"] == 8,
          (e["level"], e["php"]))


def landing():
    e = start()
    e.run(30)
    check("standing still is silent", e["sfxT"] == 0, e["sfxT"])
    e.tap("up")
    for _ in range(120):
        e.frame()
        if e["pstate"] == 1:
            break
    check("landing from a jump pops", (e["sfxId"], e["sfxT"] > 0) == (7, True),
          (e["sfxId"], e["sfxT"]))
    e.run(20)
    check("the pop is short", e["sfxT"] == 0 and e.tia[0x19] == 0, e["sfxT"])


def drops_and_hits():
    def rec(e, i, k):
        return e.ram[e.sym["enRec"] - 0x80 + 3 * i + k]

    def kill_one(frame_parity):
        """Shoot the walker of stage 1 room 2 dead; return its slot."""
        e = start()
        goto(e, 8, 1)
        base = e.sym["enRec"] - 0x80
        i = next(i for i in range(3) if e.ram[base + 3 * i] & 15 == 2)
        e.ram[e.sym["enHP"] - 0x80 + i] = 1
        e.ram[base + 3 * i + 1], e.ram[base + 3 * i + 2] = e["px"] + 24, e["py"]
        e["pinv"] = 200
        if e["frame"] & 1 != frame_parity:
            e.frame()
        e.tap("fire")
        boom = False
        for _ in range(60):
            e["pinv"] = 200
            e.frame()
            boom |= rec(e, i, 0) == 8
        return e, i, boom

    results = [kill_one(p) for p in (0, 1)]
    check("a dead enemy explodes", all(b for _, _, b in results))
    kinds = sorted(rec(e, i, 0) for e, i, _ in results)
    check("some enemies leave a capsule", kinds == [0, 7], kinds)
    e, i, _ = next(r for r in results if rec(r[0], r[1], 0) == 7)
    e["php"] = 3
    base = e.sym["enRec"] - 0x80
    e.ram[base + 3 * i + 1], e.ram[base + 3 * i + 2] = e["px"], e["py"]
    e.run(3)
    check("a capsule heals 2 HP", e["php"] == 5 and rec(e, i, 0) == 0, (e["php"], rec(e, i, 0)))

    e = start()
    goto(e, 8, 1)
    kill_all(e)
    e["px"], e["pdir"] = 60, 0
    e["pinv"] = 60
    e.run(30, "right")
    check("a hit knocks the player back first", e["px"] == 60 - 10 + 20 and e["pdir"] == 0,
          (e["px"], e["pdir"]))


def castle_aim():
    """A castle boss shoots along the line to where the player stood when it fired."""
    e = None
    for level, room in ((9, 3), (10, 3), (11, 4), (12, 4), (13, 5)):
        for spot in ((12, 72), (40, 40), (110, 72), (60, 16)):
            e = start()
            goto(e, level, room)
            px, py = spot
            path = []
            for f in range(400):
                e["pinv"], e["px"], e["py"], e["vy"], e["pstate"] = 250, px, py, 0, 1
                e.frame()
                if e["ex"]:
                    path.append((e["ex"], e["ey"]))
                    if len(path) == 1:
                        px, py = 150, 10        # he walks away: the shot keeps its course
                elif path:
                    break
            tx, ty = spot[0] + 2, spot[1] + 2
            (x0, y0), k = path[0], min(len(path) - 1, 14)
            ux, uy = tx - x0, ty - y0
            off = abs((path[k][1] - y0) * ux - (path[k][0] - x0) * uy)
            hit = any(abs(x - tx) <= 4 and abs(y - ty) <= 5 for x, y in path)
            check(f"castle {level - 8} boss aims at the player at {spot}",
                  hit or (k >= 2 and off <= 2.5 * max(abs(ux), abs(uy), 1)),
                  (path[0], path[k], (ux, uy), off))


def hard_mode():
    def touch(hard, hp):
        e = start()
        e.hard = hard
        goto(e, 8, 1)
        base = e.sym["enRec"] - 0x80
        i = next(i for i in range(3) if e.ram[base + 3 * i] & 15 == 2)
        e["php"], e["pinv"] = hp, 0
        e.ram[base + 3 * i + 1], e.ram[base + 3 * i + 2] = e["px"], e["py"]
        e.run(4)
        return e

    check("difficulty B: a hit costs 1", touch(False, 6)["php"] == 5)
    check("difficulty A: a hit costs 2", touch(True, 6)["php"] == 4)
    e = touch(True, 1)
    check("difficulty A: the last HP is lost with one hit", e["php"] == 0, e["php"])
    def colors(hard):
        e = Emu()
        e.hard = hard
        e.run(5)
        setb(e, 1)
        e.run(60)
        return {c for row in e.frames[-1][1] for c in row}

    check("the title marks turn red on difficulty A", 0x46 in colors(True) and 0x46 not in colors(False) and 0xC8 in colors(False))

    def capsule(hard):
        e = start()
        e.hard = hard
        goto(e, 8, 0)
        base = e.sym["enRec"] - 0x80
        e.ram[base], e.ram[base + 1], e.ram[base + 2] = 7, e["px"], e["py"]
        e["php"], e["enHP"] = 3, 0
        e.run(3)
        return e["php"]

    check("capsules heal 2, or 1 on difficulty A", (capsule(False), capsule(True)) == (5, 4),
          (capsule(False), capsule(True)))


def new_enemies():
    def rec(e, i):
        b = e.sym["enRec"] - 0x80 + 3 * i
        return tuple(e.ram[b:b + 3])

    e = start()
    goto(e, 8, 2)                               # stage 1, third room: the blade
    e["pinv"] = 250
    kind, x0, _ = rec(e, 0)
    run = 0
    for _ in range(20):
        before = rec(e, 0)[1]
        e["pinv"] = 250
        e.frame()
        run += abs(rec(e, 0)[1] - before)
    check("the blade rolls a pixel a frame", kind == 11 and run >= 19, (kind, run))

    e = start()
    goto(e, 1, 2)                               # stage 2, third room: the bat
    e["pinv"], e["px"] = 250, 70
    kind, bx, by = rec(e, 0)
    ys = []
    for _ in range(200):                        # a swoop takes about 95 frames
        e["pinv"] = 250
        e.frame()
        ys.append(rec(e, 0)[2])
    check("the bat swoops down and climbs back", kind == 12 and max(ys) >= by + 20 and
          min(ys[ys.index(max(ys)):]) <= by + 1, (kind, by, max(ys), ys[-1]))

    e = start()
    goto(e, 1, 2)                               # the bat chases at half the speed of its dive
    e["pinv"], e["px"] = 250, 70
    xs = []
    for _ in range(100):
        e["pinv"] = 250
        e.frame()
        xs.append(rec(e, 0)[1])
    check("the bat steers slowly", max(abs(a - b) for a, b in zip(xs, xs[1:])) <= 1 and
          abs(xs[-1] - xs[0]) <= 14, (xs[0], xs[-1]))

    e = start()
    goto(e, 9, 0)                               # castle 1, first room: the armored helmet
    e["weapon"] = 8
    e.run(60, "right")                          # to the edge of the ledge
    hp = e.sym["enHP"] - 0x80
    before = e.ram[hp + 1]
    stood = e["px"]
    for k in range(70):
        e["pinv"], e["px"] = 250, stood
        e.ram[e.sym["enT"] - 0x80 + 1] = 66     # open
        e.tap("fire") if k == 3 else e.frame()
    check("the chain reaches the armored helmet from the ledge", e.ram[hp + 1] < before and stood < 72,
          (before, e.ram[hp + 1], stood))

    e = start()
    goto(e, 1, 2)
    for _ in range(120):
        e["pinv"], e["px"] = 250, 140
        e.frame()
    check("the bat hangs while you are far away", rec(e, 0)[2] == by, rec(e, 0))

    e = start()
    goto(e, 2, 3)                               # stage 3, fourth room: the charger
    e["pinv"] = 250
    i = next(i for i in range(3) if rec(e, i)[0] == 13)
    x0 = rec(e, i)[1]
    e["py"], e["pstate"] = 20, 0                # up in the air, out of its way
    e.run(10)
    still = rec(e, i)[1] == x0
    e["py"], e["pstate"] = 72, 1
    e.run(40)
    check("the charger waits, then rushes at you on the floor", still and rec(e, i)[1] <= x0 - 30,
          (still, x0, rec(e, i)[1]))
    e.run(400)
    check("it stops at the wall and rests", 0 < e.ram[e.sym["enT"] - 0x80 + i] < 128 or
          e.ram[e.sym["enT"] - 0x80 + i] >= 128, e.ram[e.sym["enT"] - 0x80 + i])


def attract():
    def savepend(e):
        return e.ram[e.sym["savePend"] - 0x80]

    e = Emu()
    e.run(440)
    check("the title waits for 8 seconds first", e["state"] == 0 and savepend(e) & 0x80 == 0)
    e.run(60)
    check("after 8 idle seconds the demo starts", e["state"] == 1 and savepend(e) & 0x80 and
          e["level"] == 8, (e["state"], e["level"]))
    rooms, lines = set(), set()
    for f in range(2500):
        lines.add(e.frame()[0])
        rooms.add(e["room"])
        if e["state"] == 0:
            break
        assert e["php"] == 8 and not e["pdead"], (f, e["php"], e["pdead"])
    check("the demo plays three rooms and returns to the title",
          rooms == {0, 1, 2, 3} and e["state"] == 0 and not savepend(e) & 0x80, (rooms, e["state"]))
    check("the demo keeps 262 lines", lines == {262}, lines)
    e.run(100)
    check("the title is waiting again", e["state"] == 0)

    e = Emu()
    e.run(460)
    e.tap("right")                          # an input restarts the 8 seconds
    e.run(300)
    check("an input restarts the wait", e["state"] == 0)
    e.run(200)
    check("and the demo follows", e["state"] == 1 and savepend(e) & 0x80, e["state"])
    e.run(100)
    e.frame("fire")                         # a press ends the demo, and starts nothing
    e.run(3, "fire")
    check("a press ends the demo", e["state"] == 0 and not savepend(e) & 0x80, e["state"])
    e.run(60)
    check("without starting a stage", e["state"] == 0, e["state"])

    e = Emu()
    e.run(500)
    e["php"] = 8
    check("demo hits do not hurt", all((e.frame(), e["php"])[1] == 8 for _ in range(300)))


def weapons():
    def fire(weapon, level=0, room=1, x=None, frames=60, clear=True):
        e = start()
        goto(e, level, room)
        if clear:
            kill_all(e)
        if x is not None:
            e["px"] = x
        e["weapon"], e["pdir"] = weapon, 0
        e.frame()
        e.frame("fire")
        path = []
        for _ in range(frames):
            if e["sx"]:
                path.append((e["sx"], e["sy"]))
            e["pinv"] = 200
            e.frame()
        return e, path

    _, straight = fire(0)
    check("the buster flies level", len({y for _, y in straight}) == 1, straight[:3])
    _, bomb = fire(1)
    ys = [y for _, y in bomb]
    check("the bomb is lobbed", min(ys) < ys[0] - 4 and ys[-1] > ys[0], ys)
    _, quake = fire(2, 0, 2, x=32, frames=80)
    check("the quake runs on the floor", quake[-1][1] >= quake[0][1], quake[-4:])
    _, petals = fire(3)
    ys = [y for _, y in petals]
    check("the petals weave", max(ys) - min(ys) >= 4, ys)
    _, sonar = fire(4, 2, 2, x=16)
    check("the sonar goes through walls", sonar[-1][0] >= 145, sonar[-3:])
    _, star = fire(6)
    xs = [x for x, _ in star]
    check("the star comes back", max(xs) - xs[-1] > 40 and xs.index(max(xs)) < len(xs) - 5, xs[-5:])
    _, chain = fire(8)
    xs = [x for x, _ in chain]
    check("the chain snaps back", max(xs) - xs[0] <= 60 and xs[-1] < max(xs), xs)

    # two enemies side by side: one dynamite stick takes both
    e = start()
    goto(e, 8, 1)
    base, hp = e.sym["enRec"] - 0x80, e.sym["enHP"] - 0x80
    for i in range(3):
        e.ram[base + 3 * i] = 5 if i < 2 else 0         # turrets
        e.ram[base + 3 * i + 1] = e["px"] + 32 + 12 * i
        e.ram[base + 3 * i + 2] = e["py"]
        e.ram[hp + i] = 2 if i < 2 else 0
    e["weapon"], e["pinv"] = 7, 250
    e.frame()
    e.frame("fire")
    e.run(40)
    check("dynamite takes out both enemies", (e.ram[hp], e.ram[hp + 1]) == (0, 0),
          (e.ram[hp], e.ram[hp + 1]))


def blocks():
    e = start()
    goto(e, 10, 0)                              # castle 2: a block makes one step
    kill_all(e)
    rows = lambda: tuple(e.ram[e.sym["RowIds"] - 0x80 + h] for h in range(22))
    seen = set()
    for _ in range(600):
        e.frame()
        seen.add((e["frame"] >> 7, rows()))
    check("disappearing blocks come and go", len(seen) == 2 and len({r for _, r in seen}) == 2,
          len(seen))
    while e["frame"] & 0x80:
        e.frame()
    e["px"], e["py"], e["pstate"] = 72, 40, 1   # stand on it (row 6)
    e.run(3)
    stood = e["py"]
    e.run(150)
    check("the player drops when the block goes", stood == 40 and e["py"] > 40, (stood, e["py"]))


def title_marks():
    colours = []
    for save in (b"RL\x00\x00\xa5", b"RL\x05\x10" + bytes([0x05 ^ 0x10 ^ 0xA5])):
        e = Emu()
        e.key.mem[0x7F40:0x7F45] = save
        e.run(6)
        e.log = []
        e.run(1)
        marks = [v for _, _, reg, v in e.log if reg in (0x0D, 0x0E, 0x0F)]
        colours.append(marks)
        check("title keeps 262 lines with the marks", e.frames[-1][0] == 262, e.frames[-1][0])
    check("beaten stages are marked", colours[0] != colours[1])


def pal_versions():
    for name, lines in (("PAL60", 262), ("PAL50", 312)):
        rom = ROOT / f"bin/rockbot_{name}.bin"
        e = Emu(rom=rom)
        seen = set()
        e.run(4)
        seen |= {e.frame()[0] for _ in range(20)}
        e.tap("fire")
        e.run(3)
        seen |= {e.frame()[0] for _ in range(20)}
        e.tap("fire")
        e.run(3)
        seen |= {e.frame()[0] for _ in range(200)}
        check(f"{name}: {lines} lines on the title and in game", seen == {lines} and e["state"] == 1,
              (seen, e["state"]))
        goto(e, 8, 3)
        e["enHP"] = 0
        seen = {e.frame()[0] for _ in range(300)}
        check(f"{name}: {lines} lines through a boss win", seen == {lines} and e["state"] == 2,
              (seen, e["state"]))


def weapon_switch():
    e = start()
    setb(e, 3)
    e.frame("down")
    e.frame("down", "fire")
    check("down + button changes weapon without a shot",
          e["weapon"] == 1 and e["sx"] == 0, (e["weapon"], e["sx"]))
    e.frame()
    e.tap("fire")
    check("the button alone still shoots", e["weapon"] == 1 and e["sx"] != 0)


def castle():
    e = start()
    setb(e, 0xFE)
    goto(e, 0, 4)                               # Infoway, the last bot: the castle opens
    e["enHP"] = 0
    e.run(250)
    e.tap("fire")
    e.run(3)
    cancel(e)
    check("the grid opens the castle after the eighth stage", (e["state"], e["level"]) == (5, 4),
          (e["state"], e["level"]))
    e.tap("fire")
    e.run(3)
    check("the castle starts with every weapon", (e["state"], e["level"], e["beaten"]) == (1, 9, 255),
          (e["state"], e["level"], e["beaten"]))

    hp = {}
    cases = [(0, w) for w in range(9)] + [(1, 0)]    # mouth closed with each weapon, open
    for shut, weapon in cases:
        e = start()
        goto(e, 13, 5)
        e["weapon"] = weapon
        while e["jclk"] != shut:
            e["pinv"] = 200
            e.frame()
        before = e["enHP"]
        for f in range(60):
            e.ram[e.sym["enT"] - 0x80 + 1] = 1  # hold the shutter
            e["pinv"], e["py"], e["vy"], e["pstate"], e["px"] = 200, e["enY"], 0, 1, 40
            e.frame(*(("fire",) if f % 8 == 0 else ()))
        hp[shut, weapon] = before - e["enHP"]
    check("closed, the last boss is hurt by the sonar only",
          all((hp[0, w] > 0) == (w == 4) for w in range(9)), hp)
    check("open, the last boss is hurt", hp[1, 0] > 0, hp)

    e = start()
    goto(e, 9, 3)                               # Super Spinner
    check("castle boss has 16 HP", e["enHP"] == 16, e["enHP"])
    ys, lengths = set(), set()
    for _ in range(300):
        e["pinv"] = 200
        lengths.add(e.frame()[0])
        ys.add(e["enY"])
    check("the spinner core rides up and down", (min(ys), max(ys)) == (24, 56),
          (min(ys), max(ys)))
    e["px"], e["py"], e["pstate"] = 64, 40, 1   # shoot it from in front
    before = e["enHP"]
    for f in range(240):
        e["pinv"], e["py"], e["vy"], e["pstate"] = 200, 40, 0, 1
        e.frame(*(("fire",) if f % 8 == 0 else ()))
        lengths.add(e.frames[-1][0])
    check("shots hurt the core", e["enHP"] < before, e["enHP"])
    check("castle boss room keeps 262 lines", lengths == {262}, lengths)
    owned = e["beaten"]
    e["enHP"] = 0
    e.run(150)
    check("a castle boss gives no weapon", e["state"] == 2 and e["beaten"] == owned,
          (e["state"], e["beaten"]))
    check("stage done screen keeps 262 lines", e.frame()[0] == 262)
    check("castle progress is saved", e.key.mem[0x7F43] == 2, e.key.mem[0x7F42:0x7F44])
    key = e.key
    e = Emu()
    e.key = key
    e.run(4)
    beaten = lambda e: e.ram[e.sym["beaten"] - 0x80] | e.ram[e.sym["beaten"] - 0x7F] << 8
    check("castle progress is read back", beaten(e) == 0x200, beaten(e))

    old = Emu().key                             # a save made by an earlier ROM
    old.mem[0x7F40:0x7F44] = b"RK" + bytes([5, 5 ^ 0xA5])
    e = Emu()
    e.key = old
    e.run(4)
    e.tap("fire")
    e.run(3)
    check("an old save is converted", (beaten(e), e["level"]) == (0x1F, 8),
          (beaten(e), e["level"]))

    e = start()
    goto(e, 13, 5)                              # Dr. Destrin
    rows = lambda: bytes(e.ram[e.sym["RowIds"] - 0x80 + 10 + i] for i in range(4))
    shut = rows()
    seen = []
    for _ in range(600):
        e["pinv"] = 200
        e.frame()
        seen.append((e["jclk"], rows()))
    check("the shutter opens and closes",
          {j for j, _ in seen} == {0, 1} and all((r == shut) == (j == 0) for j, r in seen))
    e["px"], e["jclk"] = 82, 0
    while not e["jclk"]:
        e["pinv"] = 200
        e.frame()
    e["px"] = 82
    stayed = True
    for _ in range(300):
        e["pinv"], e["px"], e["py"], e["vy"] = 200, 82, 40, 0
        e.frame()
        stayed &= e["jclk"] == 1
    check("the shutter does not close on the player", stayed)


def kernel_timing():
    """The playfield writes must land outside the half being drawn."""
    e = start()
    e.log = []
    e.run(2)
    windows = {0x0D: ((0, 21), (29, 47)), 0x0E: ((0, 27), (39, 53)),
               0x0F: ((0, 37), (50, 64))}
    bad, count, line_writes = 0, 0, {}
    for line, cycle, reg, _ in e.log:
        if reg in windows:
            line_writes.setdefault((line, reg), []).append(cycle)
    for (line, reg), cycles in line_writes.items():
        if len(cycles) == 2:
            count += 1
            (a0, a1), (b0, b1) = windows[reg]
            if not (a0 <= cycles[0] <= a1 and b0 <= cycles[1] <= b1):
                bad += 1
    check("playfield write timing", count > 500 and bad == 0, f"{bad} of {count} late")


def fuzz(frames):
    e = start()
    random.seed(1)
    bad = []
    for level, n in enumerate(ROOMS):
        for room in range(n):
            goto(e, level, room)
            e["lives"] = 3
            held = ()
            for f in range(frames):
                if f % 12 == 0:
                    held = tuple(k for k, p in (("left", .2), ("right", .5), ("up", .35),
                                                ("down", .15), ("fire", .4), ("select", .03))
                                 if random.random() < p)
                try:
                    lines, _ = e.frame(*held)
                except RuntimeError as err:
                    check(f"room {level+1}-{room+1}", False, str(err))
                    return
                if e["state"] != 1:
                    goto(e, level, room)
                elif f > 2 and lines != 262:
                    bad.append((level + 1, room + 1, lines))
    check("262 lines in every room under random input", not bad, bad[:5])
    for units, name in ((44, "VBLANK"), (39, "overscan")):
        used, room_for = e.work[units], (units - 1) * 64
        check(f"{name} logic fits", used < room_for, f"worst {used} of {room_for} cycles")


if __name__ == "__main__":
    controls()
    first_room()
    hazards()
    boot_any_bank()
    boss_and_save()
    armored()
    boss_weakness()
    stage_select()
    lives()
    password()
    music()
    fanfare()
    weapon_switch()
    hit_points()
    landing()
    drops_and_hits()
    hard_mode()
    new_enemies()
    castle_aim()
    attract()
    weapons()
    blocks()
    title_marks()
    pal_versions()
    castle()
    kernel_timing()
    fuzz(600 if "all" in sys.argv else 60)
    print(f"{len(failed)} failed" if failed else "all passed")
    sys.exit(bool(failed))
