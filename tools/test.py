#!/usr/bin/env python3
"""Headless behaviour tests: make test (add 'all' to also fuzz every room)."""
import random
import sys

from emu import Emu

ROOMS = (3, 3, 4, 4, 5, 5, 6, 6, 4, 4, 5, 5, 6)
failed = []


def check(name, ok, info=""):
    print(("ok    " if ok else "FAIL  ") + name + (f"  [{info}]" if info else ""))
    if not ok:
        failed.append(name)


def start(**kw):
    e = Emu(**kw)
    e.run(3)
    e.tap("fire")
    e.run(3)
    return e


def goto(e, level, room):
    """Reload through the death path (level and room count from 0)."""
    e["level"], e["room"], e["pdead"], e["state"] = level, room, 1, 1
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
    goto(e, 0, 1)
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
    goto(e, 0, 2)
    check("boss has 16 HP", e["enHP"] == 16, e["enHP"])
    e["enHP"] = 0
    e.run(150)
    check("beating a boss gives its weapon", e["owned"] == 1 and e["state"] == 2,
          (e["owned"], e["state"]))
    check("SaveKey record written", bytes(e.key.mem[0x7F40:0x7F44]) == b"RK\x01\xa4",
          bytes(e.key.mem[0x7F40:0x7F44]))
    e.run(80)
    e.tap("fire")
    e.run(3)
    check("next stage starts", e["level"] == 1 and e["state"] == 1)
    e.tap("select")
    check("SELECT changes weapon", e["weapon"] == 1)
    e.tap("fire2")
    check("second controller changes weapon", e["weapon"] == 0)

    # power cycle with the same key
    key = e.key
    e = Emu()
    e.key = key
    e.run(4)
    check("SaveKey read at power on", e["cleared"] == 1 and e["level"] == 1,
          (e["cleared"], e["level"]))
    e = Emu(savekey=False)
    e.run(4)
    check("boots without a SaveKey", e["cleared"] == 0 and e["state"] == 0)


def armored():
    e = start()
    goto(e, 2, 0)           # stage 3, first room: one armored bee (weapon 2)
    types = [e.ram[e.sym["enRec"] - 0x80 + 3 * i] for i in range(3)]
    i = next(i for i, t in enumerate(types) if t >> 4)

    def shoot(weapon):
        e["weapon"], e["owned"], e["pinv"] = weapon, 255, 200
        base = e.sym["enRec"] - 0x80 + 3 * i
        e.ram[base + 1], e.ram[base + 2] = e["px"] + 24, e["py"]
        before = e.ram[e.sym["enHP"] - 0x80 + i]
        e.tap("fire")
        e.run(12)
        return before - e.ram[e.sym["enHP"] - 0x80 + i]

    check("armored enemy ignores the buster", shoot(0) == 0)
    check("armored enemy takes its weapon", shoot(types[i] >> 4) > 0)


def stage_select():
    e = Emu()
    e.run(3)
    for _ in range(4):
        e.tap("right")
    e.tap("fire")
    e.run(3)
    check("stage select starts stage 5", e["level"] == 4 and e["owned"] == 15,
          (e["level"], e["owned"]))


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
    check("music stops in game", e.tia[0x19] == 0 and e.tia[0x1A] == 0,
          (e.tia[0x19], e.tia[0x1A]))


def fanfare():
    e = start()
    goto(e, 0, 2)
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
    goto(e, 12, 5)                              # the last boss
    e["enHP"] = 0
    e.run(250)
    e.tap("fire")
    lengths = {e.frame()[0] for _ in range(20)}
    check("ending screen keeps 262 lines", e["state"] == 3 and lengths == {262},
          (e["state"], lengths))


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
    check("entering the boss room refills HP", walk_out(e) and e["php"] == 8, e["php"])
    e = start()
    goto(e, 0, 1)
    e["php"], e["py"] = 3, 85                   # fall out of the room
    e.run(100)
    check("dying refills HP", e["php"] == 8 and e["room"] == 1, (e["php"], e["room"]))
    e = start()
    goto(e, 0, 2)
    e["php"], e["enHP"] = 2, 0
    e.run(230)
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
        goto(e, 0, 1)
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
    goto(e, 0, 1)
    kill_all(e)
    e["px"], e["pdir"] = 60, 0
    e["pinv"] = 60
    e.run(30, "right")
    check("a hit knocks the player back first", e["px"] == 60 - 10 + 20 and e["pdir"] == 0,
          (e["px"], e["pdir"]))


def weapon_switch():
    e = start()
    e["owned"] = 3
    e.frame("down")
    e.frame("down", "fire")
    check("down + button changes weapon without a shot",
          e["weapon"] == 1 and e["sx"] == 0, (e["weapon"], e["sx"]))
    e.frame()
    e.tap("fire")
    check("the button alone still shoots", e["weapon"] == 1 and e["sx"] != 0)


def castle():
    e = Emu()
    e.run(3)
    e.tap("left")
    check("stage select wraps to the last castle stage", e["level"] == 12, e["level"])
    e.tap("fire")
    e.run(3)
    check("castle stages start with every weapon",
          e["state"] == 1 and e["owned"] == 255, (e["state"], e["owned"]))

    e = start()
    goto(e, 7, 5)                               # eighth bot: the castle follows
    e["enHP"] = 0
    e.run(250)
    e.tap("fire")
    e.run(3)
    check("the castle follows the eighth stage", (e["level"], e["state"]) == (8, 1),
          (e["level"], e["state"]))

    e = start()
    goto(e, 8, 3)                               # Super Spinner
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
    owned = e["owned"]
    e["enHP"] = 0
    e.run(150)
    check("a castle boss gives no weapon", e["state"] == 2 and e["owned"] == owned,
          (e["state"], e["owned"]))
    check("stage done screen keeps 262 lines", e.frame()[0] == 262)
    check("castle progress is saved", e.key.mem[0x7F42] == 9, e.key.mem[0x7F42])
    key = e.key
    e = Emu()
    e.key = key
    e.run(4)
    check("castle progress is read back", (e["cleared"], e["level"]) == (9, 9),
          (e["cleared"], e["level"]))

    e = start()
    goto(e, 12, 5)                              # Dr. Destrin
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
            e["owned"] = 255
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
    for units, name in ((43, "VBLANK"), (35, "overscan")):
        used, room_for = e.work[units], (units - 1) * 64
        check(f"{name} logic fits", used < room_for, f"worst {used} of {room_for} cycles")


if __name__ == "__main__":
    controls()
    first_room()
    hazards()
    boot_any_bank()
    boss_and_save()
    armored()
    stage_select()
    music()
    fanfare()
    weapon_switch()
    hit_points()
    landing()
    drops_and_hits()
    castle()
    kernel_timing()
    fuzz(600 if "all" in sys.argv else 60)
    print(f"{len(failed)} failed" if failed else "all passed")
    sys.exit(bool(failed))
