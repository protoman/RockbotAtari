#!/usr/bin/env python3
"""Can the door of each room be reached? Searches with the game's own player
code (PlayerInput and PlayerPhysics), run in the emulator. Enemies are ignored."""

import heapq
import sys

from emu import Emu

STATE = ("px", "py", "pstate", "vy", "vyf", "pyf")
UP, DOWN, LEFT, RIGHT, JUMP = 0x10, 0x20, 0x40, 0x80, 0x08
P_AIR = 0
SENTINEL = 0x0200


def call(e, routine):
    m = e.mpu
    e.bank = 0
    for byte in ((SENTINEL - 1) >> 8, (SENTINEL - 1) & 0xFF):
        m.memory[0x100 + m.sp] = byte
        m.sp -= 1
    m.pc = e.sym[routine]
    while m.pc != SENTINEL:
        m.step()
    e.pending.clear()


def door_reachable(e, limit=3000):
    """e is in the room to check. Returns True when the player can walk out."""
    e = prepare(e)
    start = tuple(e[n] for n in STATE)
    door_y = e["doorRow"] * 4 + 8
    seen = {start[:3]}
    todo = [(0, 0, start)]
    count = 0
    while todo and count < limit:
        _, _, node = heapq.heappop(todo)
        for held, delay, length in actions(node[2]):
            found = run(e, node, held, delay, length)
            if found == "door":
                return True
            if found and found[:3] not in seen:
                seen.add(found[:3])
                count += 1
                cost = (147 - found[0]) // 8 + abs(found[1] - door_y) // 4
                heapq.heappush(todo, (cost, count, found))
    return False


def prepare(e):
    for i in range(3):
        e.ram[e.sym["enHP"] - 0x80 + i] = 0
    for i in range(4):                          # open the door
        e.ram[e.sym["RowIds"] - 0x80 + e["doorRow"] + i] = e.ram[e.sym["openIds"] - 0x80 + i]
    e.mpu.sp = 0xFF
    return e


def actions(pstate):
    """(buttons, frames before they start, frames in all)"""
    for d in (LEFT, RIGHT):
        yield d, 0, 4
        yield d, 0, 12
    for d in (0, LEFT, RIGHT):                  # jumps, steering from various moments
        for delay in (0, 8, 14, 20, 26):
            yield JUMP | d, delay, 60
        for length in (8, 14, 20):
            yield JUMP | d | 0x100, 0, length   # 0x100: let go after `length`
    yield UP, 0, 8
    yield DOWN, 0, 8


def run(e, node, held, delay, length):
    for name, v in zip(STATE, node):
        e[name] = v
    e["php"], e["pdead"] = 8, 0
    jump, release = held & JUMP, held & 0x100
    held &= 0xF0
    for f in range(120):
        buttons = held if f >= delay and not (release and f >= length) else 0
        if not release and not jump and f >= length:
            buttons = 0
        e["buttons"] = buttons
        e["pressed"] = (jump if f == 0 else 0)
        e["frame"] = f & 0xFF
        call(e, "PlayerInput")
        call(e, "PlayerPhysics")
        if e["pdead"]:
            return None
        if e["px"] >= 147:
            return "door"
        done = f + 1 >= length if not jump else f > 2
        if done and e["pstate"] != P_AIR:
            return tuple(e[n] for n in STATE)
    return None


def main():
    from test import goto, start
    levels = [len(lv) for lv in __import__("gen").parse("levels/levels.txt")]
    bad = []
    for level, rooms in enumerate(levels):
        for room in range(rooms - 1):           # boss rooms have no door
            e = start()
            goto(e, level, room)
            if not door_reachable(e):
                bad.append((level + 1, room + 1))
                print(f"level {level+1} room {room+1}: door not reached", flush=True)
    print(f"{sum(levels) - len(levels)} doors checked, {len(bad)} not reached")
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
