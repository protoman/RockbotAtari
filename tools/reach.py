#!/usr/bin/env python3
"""Can every room be finished with a plain joystick (Up jumps, from the ground
only; no Genesis C button)? Searches with the game's own player code
(PlayerInput and PlayerPhysics), run in the emulator. In normal rooms the door
must be reachable and the enemies shootable; in castle boss rooms every position of the weak point must be
in the line of fire. Enemies are ignored."""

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


def search(e, goal, towards, limit=3000):
    """Best first search over the places the player can stand on or hang from.
    goal(e) is asked after every frame; towards(node) orders the search."""
    start = tuple(e[n] for n in STATE) + (0,)
    seen = {start[:3] + (0,)}
    todo = [(0, 0, start)]
    count = 0
    while todo and count < limit:
        _, _, node = heapq.heappop(todo)
        moves = list(actions(node[2]))
        if e.blocks:                            # standing still until they change
            moves.append((None, 0, 0))
        for held, delay, length in moves:
            found = run(e, node, held, delay, length, goal)
            if found == "goal":
                return True
            if found and found[:3] + found[-1:] not in seen:
                seen.add(found[:3] + found[-1:])
                count += 1
                heapq.heappush(todo, (towards(found), count, found))
    return False


def door_reachable(e):
    """e is in the room to check. Returns True when the player can walk out."""
    e = prepare(e)
    door_y = e["doorRow"] * 4 + 8
    return search(e, lambda e: e["px"] >= 147,
                  lambda n: (147 - n[0]) // 8 + abs(n[1] - door_y) // 4)


def core_exposed(e, grid):
    """Castle boss room: True when a shot can reach the weak point wherever it
    is on its way. Returns (ok, positions never in the line of fire)."""
    e.mpu.sp = 0xFF
    i = e["level"] - 9
    table = lambda name: e.read(e.sym[name] + i)
    e.bank = 3
    top, bottom, left, right = map(table, ("CsTop", "CsBottom", "CsLeft", "CsRight"))
    missing = {(x, y) for x in range(left, right + 1, 4) for y in range(top, bottom + 1)}

    def shot(e):
        row_y = e["py"] + 3
        cells = grid[min(row_y // 8, 10)]
        for x, y in list(missing):
            if not (row_y <= y + 7 and row_y + 1 >= y):
                continue
            mine, theirs = (e["px"] + 3) // 8, (x + 7) // 8
            lo, hi = sorted((mine, theirs))
            if "#" not in cells[lo:hi]:
                missing.discard((x, y))
        return not missing

    ok = search(e, shot, lambda n: n[1], limit=600)
    return ok, sorted(missing)


def enemies_exposed(e, grid):
    """Every enemy that stays on its row (bees come down by themselves) must be
    in the line of fire from somewhere. Returns those that never are."""
    e.mpu.sp = 0xFF
    missing = {(c, r) for r, line in enumerate(grid) for c, ch in enumerate(line)
               if ch in "1245abde"}
    level = e["level"]
    weapon = ((level if level < 8 else level - 1) - 1) % 8 + 1  # what armoured enemies take
    reach = {2: 6, 8: 7}.get(weapon, 20)    # in columns, for the short weapons

    def shot(e):
        row = (e["py"] + 3) // 8
        mine = (e["px"] + 3) // 8
        for c, r in list(missing):
            limit = reach if grid[r][c] in "abde" else 20
            if r == row and abs(mine - c) <= limit and "#" not in grid[r][min(mine, c):max(mine, c)]:
                missing.discard((c, r))
        return not missing

    if missing:
        search(e, shot, lambda n: min(abs(n[1] - r * 8) for _, r in missing | {(0, 9)}),
               limit=600)
    return sorted(missing)


def room_blocks(e, level, room):
    """[(half row, (id in phase 0, id in phase 1))] from the room record."""
    at = 7 * 4096 + (e.sym[f"Room_{level+1}_{room+1}"] & 0xFFF) + 39
    rec = e.rom[at:at + 6]
    return [(rec[i], (rec[i + 1], rec[i + 2])) for i in (0, 3) if rec[i] < 22]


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


def run(e, node, held, delay, length, goal):
    for name, v in zip(STATE, node):
        e[name] = v
    phase = node[-1]
    if held is None:
        phase, held, length = 1 - phase, 0, 1
    for half, ids in e.blocks:
        e.ram[e.sym["RowIds"] - 0x80 + half] = ids[phase]
    e["php"], e["pdead"] = 8, 0
    jump, release = held & JUMP, held & 0x100
    held &= 0xF0
    for f in range(120):
        buttons = held if f >= delay and not (release and f >= length) else 0
        if not release and not jump and f >= length:
            buttons = 0
        if jump and not (release and f >= length):
            buttons |= UP                       # joystick only: Up is the jump
        e["buttons"] = buttons
        e["pressed"] = (UP if jump and f == 0 else 0)
        e["frame"] = f & 0xFF
        call(e, "PlayerInput")
        call(e, "PlayerPhysics")
        if e["pdead"]:
            return None
        if goal(e):
            return "goal"
        done = f + 1 >= length if not jump else f > 2
        if done and e["pstate"] != P_AIR:
            return tuple(e[n] for n in STATE) + (phase,)
    return None


def main():
    from gen import parse
    from test import goto, start
    levels = parse("levels/levels.txt")
    only = sys.argv[1:]                     # e.g. 9.2 13.6
    bad = 0
    for level, rooms in enumerate(levels):
        for room, data in enumerate(rooms):
            if data["boss"] and level < 9:
                continue                        # flat rooms, nothing to climb
            if only and f"{level+1}.{room+1}" not in only:
                continue
            e = start()
            goto(e, level, room)
            e.blocks = room_blocks(e, level, room)
            where = f"level {level+1} room {room+1}"
            if data["boss"]:
                ok, missing = core_exposed(e, data["rows"])
                if not ok:
                    bad += 1
                    print(f"{where}: weak point out of reach at {missing[:6]}", flush=True)
            else:
                missing = enemies_exposed(e, data["rows"])
                if missing:
                    bad += 1
                    print(f"{where}: cannot shoot the enemies at {missing}", flush=True)
                e = start()
                goto(e, level, room)
                e.blocks = room_blocks(e, level, room)
                if not door_reachable(e):
                    bad += 1
                    print(f"{where}: door not reached", flush=True)
    print(f"{sum(map(len, levels)) - 9} rooms checked, {bad} failed")
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
