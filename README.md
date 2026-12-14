# Rockbot 2600

An Atari 2600 take on [Rockbot](https://github.com/protoman/rockbot), written
in 6502 assembly with its own kernel. 32K cartridge (F4 bankswitching), NTSC and PAL.

(c) Iuri Fiedoruk

## License

The code, level maps, graphics and music are under the GNU General Public
License version 2, see [LICENSE](LICENSE). The Rockbot characters belong to
their authors.

## The game

Clear a room of enemies to open the door on its right. The last room of each
stage is a one on one boss fight; beating the boss gives you its weapon.

A new game starts in Chaos City (Milonga, no weapon) and plays it until it is
beaten. After that fire on the title opens the stage select: a 3 x 3 grid with
the eight masters, laid out as in the PC game (Deep Jungle, Flower Field,
Atlantida / Sun Realm, castle, Trick Castle / Dark Mine, Crystal Maze, Infoway).
Play them in any order; a beaten stage goes dark. The middle tile is the
castle, locked until all eight are beaten. You get 3 lives per try; lose
them all and you are back at the grid (dying on purpose is how you pick another
stage when you lack the right weapon).

No SaveKey? Press the console SELECT switch on the title or on the grid for the
password: six columns of four marks. Move over the grid, fire marks or clears a
cell, then OK (or CANCEL). The screen opens with the password of your progress,
and it also shows after every cleared stage and after a game over.

- Chaos City (the intro) and 8 stages, from 3 to 6 rooms plus the boss.
- Then 5 castle stages (Lava Pit, Space Base, Power Grid, Factory, Frozen
  Lair). Their bosses are big: the body is part of the room and only a weak
  point high on it can be hurt, so you have to jump or climb to reach it. They
  give no weapon.
- 8 HP. Touching an enemy or its shot costs 1; spikes kill at once. Damage
  carries from room to room; the bar refills at the start of a stage, on
  entering the boss room and after dying.
- Weapons behave differently: the bomb is lobbed, the quake runs along the
  ground through enemies, the petals weave, the sonar passes walls, the storm
  steers to an enemy, the star returns like a boomerang, dynamite blasts
  everything nearby and the chain is short but strong.
- After the last boss the robot walks home along a pier (about 50 seconds) while the day turns to night,
  with three layers scrolling at their own speeds; fire skips it.
- Each stage has its own bass line; sound effects have the other channel.
- A killed enemy sometimes leaves a capsule worth 2 HP.
- Dashed blocks come and go every two seconds.
- The marks above the title logo show which stages you have beaten.
- Enemies drawn in a weapon's colour can only be hurt by that weapon.
- Hard mode: set the left difficulty switch to A. Hits cost 2 HP and capsules give 1; the title marks turn red.
- Leave the title screen alone for 8 seconds and a demo plays the first rooms of stage 1 (any button stops it).
- Each of the 8 stage bosses takes triple damage from the previous stage's weapon.
- Weapons come from beating the masters, in whatever order you pick them; the castle has all eight.
- The white blocks under the energy bar show your lives.
- With a SaveKey (or AtariVox) in the right port, progress is saved after each boss.

## Controls

| Action        | Joystick                     | Genesis / Mega Drive pad |
|---------------|------------------------------|--------------------------|
| Move          | left / right                 | d-pad                    |
| Jump          | up                           | C (or up)                |
| Attack        | button                       | B                        |
| Ladders       | up / down while touching one | d-pad                    |
| Change weapon | down + button, SELECT, or the button of the second controller | same |

RESET returns to the title. On the title screen the button opens the stage
grid; the stick moves the cursor and the button starts the stage.

The Genesis pad is detected on the title screen. The second button of a Master
System pad cannot be read by an unmodified 2600.

### Enemies

- **Helmet**: only vulnerable while its shell is lifted. Shoot twice.
- **Walker**: patrols its ledge.
- **Bee**: drifts toward you.
- **Jumper**: hops toward you.
- **Turret**: fires at regular intervals.
- **Blade**: rolls along floors and ledges, twice as fast as a walker.
- **Bat**: hangs still until you pass below, then swoops down and back up.
- **Charger**: rushes along the floor when you are level with it.

## Building

Needs [DASM](https://dasm-assembler.github.io/), Python 3 and `make`.

    make            # bin/rockbot.bin (NTSC), and the two PAL versions
    make run        # open it in Stella
    make test       # headless tests (needs py65: pip install py65)

`make test` also runs `tools/reach.py`, which plays the jump and ladder code to
check that every door, enemy and boss can be dealt with (a quarter of an hour or
so).

`python3 tools/test.py all` also runs a long random-input pass over every room.

`bin/rockbot_PAL60.bin` has PAL colours at 60 Hz; `bin/rockbot_PAL50.bin` is a
312 line PAL version (the game itself runs about 17% slower, as the logic counts
frames). Stella recognises the 50 Hz one; for PAL60 choose that display format
in its game properties.

## Layout

| Path               | Contents                                              |
|--------------------|-------------------------------------------------------|
| `levels/levels.txt`| every room as a 20 x 11 text map (legend at the top)  |
| `art/hero.txt`     | the 16 x 16 robot of the title screens                |
| `tools/gen.py`     | builds playfield tables, rooms, sprites and font      |
| `tools/demo.py`    | records the title screen demo into `src/demo.inc`     |
| `tools/crossbank.py` | checks that no bank reads another one               |
| `tools/reach.py`   | checks that every room can be finished                |
| `tools/emu.py`     | small headless 2600 used by the tests                 |
| `src/logic.asm`    | bank 0: main loop, states and the player              |
| `src/actors.asm`   | bank 3: enemies, bosses, shots, collisions            |
| `src/kernel.asm`   | bank 1: gameplay kernel (+ display setup)             |
| `src/screens.asm`  | bank 2: title, weapon and ending screens              |
| `src/music.asm`    | bank 2: music player                                  |
| `src/select.asm`   | bank 5: the stage select grid                         |
| `src/pass.asm`     | bank 6: the password screen                           |
| `src/savekey.asm`  | bank 4: SaveKey                                       |
| `src/walk.asm`     | bank 4: the ending walk                               |
| `tools/music.py`   | title theme and weapon fanfare, written out as notes  |
| `src/colors.inc`   | every colour, for NTSC and PAL                        |
| `src/main.asm`     | bank layout; every room lives in bank 7         |

Bank 3 holds everything that moves besides the player, bank 4 the SaveKey and the ending walk; bank 5 holds the stage select screen, bank 6 the password screen, bank 7 holds every room. The
console may power up in any bank, so all eight
carry the reset vectors and a stub that switches to bank 0.

### Kernel

22 rows of 8 lines at two line resolution, with an asymmetric playfield whose
rows are pulled from RAM with `PLA`. Player 0 is the robot, player 1 the
enemies (multiplexed, so rooms with several of them flicker), the missiles are
the two shots and the ball draws the ladder. The energy bars sit below: what is
left in yellow (boss: white), what is lost in red.

Change room layouts in `levels/levels.txt`; the generator checks sizes, enemy
counts and (roughly) that every room can be finished.
