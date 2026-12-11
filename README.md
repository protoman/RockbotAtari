# Rockbot 2600

An Atari 2600 take on [Rockbot](https://github.com/protoman/rockbot), written
in 6502 assembly with its own kernel. 32K cartridge (F4 bankswitching), NTSC.

(c) Iuri Fiedoruk

## License

The code, level maps, graphics and music are under the GNU General Public
License version 2, see [LICENSE](LICENSE). The Rockbot characters belong to
their authors.

## The game

Clear a room of enemies to open the door on its right. The last room of each
stage is a one on one boss fight; beating the boss gives you its weapon.

- 8 stages, from 2 to 5 rooms plus the boss.
- Then 5 castle stages (Lava Pit, Space Base, Power Grid, Factory, Frozen
  Lair). Their bosses are big: the body is part of the room and only a weak
  point high on it can be hurt, so you have to jump or climb to reach it. They
  give no weapon.
- 8 HP. Touching an enemy or its shot costs 1; spikes kill at once. Damage
  carries from room to room; the bar refills at the start of a stage, on
  entering the boss room and after dying.
- Enemies drawn in a weapon's colour can only be hurt by that weapon.
- Each of the 8 stage bosses takes triple damage from the previous stage's weapon.
- Picking a stage on the title screen gives you the weapons of all earlier ones.
- With a SaveKey (or AtariVox) in the right port, progress is saved after each boss.

## Controls

| Action        | Joystick                     | Genesis / Mega Drive pad |
|---------------|------------------------------|--------------------------|
| Move          | left / right                 | d-pad                    |
| Jump          | up                           | C (or up)                |
| Attack        | button                       | B                        |
| Ladders       | up / down while touching one | d-pad                    |
| Change weapon | down + button, SELECT, or the button of the second controller | same |

RESET returns to the title. On the title screen, left / right choose the stage
and the button starts it.

The Genesis pad is detected on the title screen. The second button of a Master
System pad cannot be read by an unmodified 2600.

### Enemies

- **Helmet**: only vulnerable while its shell is lifted. Shoot twice.
- **Walker**: patrols its ledge.
- **Bee**: drifts toward you.
- **Jumper**: hops toward you.
- **Turret**: fires at regular intervals.

## Building

Needs [DASM](https://dasm-assembler.github.io/), Python 3 and `make`.

    make            # bin/rockbot.bin
    make run        # open it in Stella
    make test       # headless tests (needs py65: pip install py65)

`make test` also runs `tools/reach.py`, which plays the jump and ladder code to
check that every door can be reached (about two minutes).

`python3 tools/test.py all` also runs a long random-input pass over every room.

## Layout

| Path               | Contents                                              |
|--------------------|-------------------------------------------------------|
| `levels/levels.txt`| every room as a 20 x 11 text map (legend at the top)  |
| `art/hero.txt`     | the 16 x 16 robot of the title screens                |
| `tools/gen.py`     | builds playfield tables, rooms, sprites and font      |
| `tools/reach.py`   | checks that every door can be reached                 |
| `tools/emu.py`     | small headless 2600 used by the tests                 |
| `src/logic.asm`    | bank 0: main loop and game logic (+ enemies, sound)   |
| `src/kernel.asm`   | bank 1: gameplay kernel (+ display setup)             |
| `src/screens.asm`  | bank 2: title, weapon and ending screens              |
| `src/music.asm`    | bank 2: music player                                  |
| `src/savekey.asm`  | bank 2: SaveKey                                       |
| `tools/music.py`   | title theme and weapon fanfare, written out as notes  |
| `src/main.asm`     | bank layout; room data lives in banks 6 and 7         |

Banks 3, 4 and 5 are free; bank 3 is reserved for more code. The console may power up in any bank, so all eight
carry the reset vectors and a stub that switches to bank 0.

### Kernel

22 rows of 8 lines at two line resolution, with an asymmetric playfield whose
rows are pulled from RAM with `PLA`. Player 0 is the robot, player 1 the
enemies (multiplexed, so rooms with several of them flicker), the missiles are
the two shots and the ball draws the ladder. The energy bars sit below: what is
left in yellow (boss: white), what is lost in red.

Change room layouts in `levels/levels.txt`; the generator checks sizes, enemy
counts and (roughly) that every room can be finished.
