#!/usr/bin/env python3
"""Builds art/manual/Rockbot2600_Manual.pdf in the style of an 80s Atari manual.

Needs reportlab and Pillow. Pictures come from art/manual/ (cover.jpeg, logo.png,
rockbot.png, bosses/, minions/); edit the text below and run it again.
"""
import io
import sys
from pathlib import Path

from PIL import Image
from reportlab.lib.colors import Color, black, white
from reportlab.lib.enums import TA_CENTER, TA_JUSTIFY
from reportlab.lib.styles import ParagraphStyle
from reportlab.lib.utils import ImageReader
from reportlab.pdfgen import canvas
from reportlab.platypus import (BaseDocTemplate, Flowable, Frame, KeepTogether, PageBreak,
                                PageTemplate, Paragraph, Spacer, Table, TableStyle)

ROOT = Path(__file__).resolve().parent.parent
ART = ROOT / "art/manual"
OUT = ART / "Rockbot2600_Manual.pdf"
sys.path.insert(0, str(ROOT / "tools"))
from emu import ntsc  # noqa: E402  (the game's own NTSC palette for the swatches)

W, H = 396, 612                      # 5.5 x 8.5 inch, like the old booklets
M = 38
STRIPES = [Color(*c) for c in ((.84, .13, .1), (.95, .45, .1), (.98, .75, .12),
                               (.3, .62, .25), (.15, .42, .7))]
INK = Color(.1, .1, .12)


def style(name, **kw):
    base = dict(fontName="Helvetica", fontSize=9.2, leading=12.4, textColor=INK,
                alignment=TA_JUSTIFY, spaceAfter=5)
    base.update(kw)
    return ParagraphStyle(name, **base)


BODY = style("body")
SMALL = style("small", fontSize=7.6, leading=9.6, alignment=0, spaceAfter=0)
CAP = style("cap", fontName="Helvetica-Bold", fontSize=7.6, leading=9, alignment=TA_CENTER,
            spaceAfter=0)
H1 = style("h1", fontName="Helvetica-Bold", fontSize=21, leading=24, alignment=0,
           spaceAfter=3, spaceBefore=0)
H2 = style("h2", fontName="Helvetica-Bold", fontSize=11.5, leading=14, alignment=0,
           spaceBefore=7, spaceAfter=3, textColor=Color(.84, .13, .1))
CELL = style("cell", fontSize=8.2, leading=10.2, alignment=0, spaceAfter=0)
CELLB = style("cellb", fontName="Helvetica-Bold", fontSize=8.2, leading=10.2, alignment=0,
              spaceAfter=0)
HEAD = style("head", fontName="Helvetica-Bold", fontSize=8, leading=10, alignment=0,
             spaceAfter=0, textColor=white)

_cache = {}


def picture(path, w, h, pad=0):
    """Fits the picture in a w x h box, filled with its own corner colour."""
    key = (str(path), w, h)
    if key not in _cache:
        im = Image.open(path).convert("RGBA")
        flat = Image.new("RGBA", im.size, (255, 255, 255, 255))
        flat.alpha_composite(im)
        im = flat.convert("RGB")
        px = [im.getpixel(p) for p in ((2, 2), (im.width - 3, 2), (2, im.height - 3))]
        bg = max(set(px), key=px.count)
        scale = 3                                  # 216 dpi is plenty for a booklet
        box = Image.new("RGB", (int(w * scale), int(h * scale)), bg)
        im.thumbnail((int((w - 2 * pad) * scale), int((h - 2 * pad) * scale)), Image.LANCZOS)
        box.paste(im, ((box.width - im.width) // 2, (box.height - im.height) // 2))
        buf = io.BytesIO()
        box.save(buf, "JPEG", quality=84)
        buf.seek(0)
        _cache[key] = ImageReader(buf)
    return _cache[key]


class Pic(Flowable):
    """A framed picture, like the boxed illustrations of the old manuals."""

    def __init__(self, path, w, h, pad=4):
        super().__init__()
        self.path, self.w, self.h, self.pad = path, w, h, pad
        self.width, self.height = w, h

    def draw(self):
        self.canv.drawImage(picture(self.path, self.w, self.h, self.pad), 0, 0, self.w, self.h)
        self.canv.setLineWidth(1.4)
        self.canv.setStrokeColor(INK)
        self.canv.rect(0, 0, self.w, self.h)


class Swatch(Flowable):
    def __init__(self, code, w=22, h=11):
        super().__init__()
        self.code, self.width, self.height = code, w, h

    def draw(self):
        r, g, b = ntsc(self.code)
        self.canv.setFillColorRGB(r / 255, g / 255, b / 255)
        self.canv.setStrokeColor(INK)
        self.canv.setLineWidth(.8)
        self.canv.rect(0, 0, self.width, self.height, fill=1)


class Banner(Flowable):
    """Title with the five Atari-ish stripes under it."""

    def __init__(self, text, sub=None):
        super().__init__()
        self.text, self.sub = text, sub
        self.width, self.height = W - 2 * M, 54 if sub else 38

    def draw(self):
        c = self.canv
        c.setFillColor(INK)
        c.setFont("Helvetica-Bold", 22)
        c.drawString(0, self.height - 20, self.text.upper())
        if self.sub:
            c.setFont("Helvetica-Oblique", 9)
            c.drawString(1, self.height - 34, self.sub)
        for i, col in enumerate(STRIPES):
            c.setFillColor(col)
            c.rect(0, 1 + (4 - i) * 2.6, self.width, 2.6, stroke=0, fill=1)


def stripes(c, y, h=14, x0=0, x1=W):
    step = h / len(STRIPES)
    for i, col in enumerate(STRIPES):
        c.setFillColor(col)
        c.rect(x0, y + (len(STRIPES) - 1 - i) * step, x1 - x0, step + .3, stroke=0, fill=1)


def footer(c, doc):
    c.saveState()
    c.setStrokeColor(INK)
    c.setLineWidth(.6)
    c.line(M, 41, W - M, 41)
    c.drawImage(picture(ART / "logo.png", 74, 25, 0), M, 11, 74, 25)
    c.setFont("Helvetica", 7.5)
    c.setFillColor(INK)
    c.drawRightString(W - M, 20, f"- {doc.page} -")
    c.setFont("Helvetica-Oblique", 6.8)
    c.drawCentredString(W / 2 + 20, 20, "ROCKBOT 2600   (c) Iuri Fiedoruk")
    c.restoreState()


def cover(c, doc):
    c.saveState()
    c.setFillColor(white)
    c.rect(0, 0, W, H, stroke=0, fill=1)
    stripes(c, H - 58, 30)
    c.setFillColor(INK)
    c.setFont("Helvetica-Bold", 10)
    c.drawString(M, H - 78, "ATARI 2600 / VCS  -  GAME PROGRAM  -  32K CARTRIDGE")
    cw = W - 2 * M
    ch = cw * 1536 / 2752
    c.drawImage(picture(ART / "cover.jpeg", cw, ch, 0), M, H - 96 - ch, cw, ch)
    c.setLineWidth(2)
    c.setStrokeColor(INK)
    c.rect(M, H - 96 - ch, cw, ch)
    c.drawImage(picture(ART / "logo.png", 300, 100, 0), (W - 300) / 2, H - 96 - ch - 110, 300, 100)
    c.setFont("Helvetica-Bold", 12)
    c.drawCentredString(W / 2, 168, "INSTRUCTION MANUAL")
    c.setFont("Helvetica", 9)
    c.drawCentredString(W / 2, 154, "One player  -  Joystick or Genesis / Mega Drive pad")
    c.drawCentredString(W / 2, 142, "NTSC, PAL60 and PAL50 versions  -  SaveKey / AtariVox saves")
    stripes(c, 64, 30)
    c.setFont("Helvetica-Oblique", 8)
    c.drawCentredString(W / 2, 40, "(c) Iuri Fiedoruk. The Rockbot characters belong to their authors.")
    c.drawCentredString(W / 2, 29, "Program, maps, graphics and music under the GNU General Public License v2.")
    c.restoreState()


def table(rows, widths, head=True, zebra=True):
    t = Table(rows, colWidths=widths, repeatRows=1 if head else 0)
    st = [("VALIGN", (0, 0), (-1, -1), "MIDDLE"),
          ("GRID", (0, 0), (-1, -1), .6, INK),
          ("TOPPADDING", (0, 0), (-1, -1), 3), ("BOTTOMPADDING", (0, 0), (-1, -1), 3),
          ("LEFTPADDING", (0, 0), (-1, -1), 4), ("RIGHTPADDING", (0, 0), (-1, -1), 4)]
    if head:
        st.append(("BACKGROUND", (0, 0), (-1, 0), INK))
    if zebra:
        for r in range(1 if head else 0, len(rows)):
            if r % 2 == 0:
                st.append(("BACKGROUND", (0, r), (-1, r), Color(.93, .93, .9)))
    t.setStyle(TableStyle(st))
    return t


def P(t, s=BODY):
    return Paragraph(t, s)


def bullets(items):
    return [Paragraph(f"&bull;&nbsp;&nbsp;{t}", style("b", leftIndent=12, firstLineIndent=-10,
                                                      spaceAfter=3)) for t in items]


def side(img_path, w, h, flow, gap=10):
    """A picture with text beside it."""
    t = Table([[Pic(img_path, w, h), flow]], colWidths=[w + gap, W - 2 * M - w - gap])
    t.setStyle(TableStyle([("VALIGN", (0, 0), (-1, -1), "TOP"), ("LEFTPADDING", (0, 0), (-1, -1), 0),
                           ("RIGHTPADDING", (0, 0), (-1, -1), 0),
                           ("TOPPADDING", (0, 0), (-1, -1), 0), ("BOTTOMPADDING", (0, 0), (-1, -1), 0)]))
    return t


def strip(names, folder, w=62, h=62, captions=None):
    """A row of small framed pictures with captions."""
    cells = [[Pic(ART / folder / n, w, h) for n in names],
             [P(captions[i] if captions else n.split(".")[0].replace("_", " ").title(), CAP)
              for i, n in enumerate(names)]]
    t = Table(cells, colWidths=[(W - 2 * M) / len(names)] * len(names))
    t.setStyle(TableStyle([("ALIGN", (0, 0), (-1, -1), "CENTER"), ("VALIGN", (0, 0), (-1, -1), "TOP"),
                           ("LEFTPADDING", (0, 0), (-1, -1), 1), ("RIGHTPADDING", (0, 0), (-1, -1), 1),
                           ("TOPPADDING", (0, 0), (-1, -1), 2), ("BOTTOMPADDING", (0, 0), (-1, -1), 1)]))
    return t


# ---- game data -------------------------------------------------------------------
WEAPONS = [  # name, colour code, from, how it behaves
    ("Rock Buster", 0x66, "(start)", "The plain shot. Always with you; the robot is purple."),
    ("Timed Bomb", 0x46, "Technobot", "Lobbed in an arc. Falls, bounces and blows up."),
    ("Ape Quake", 0xF6, "Apebot", "Runs along the ground and goes through enemies."),
    ("Petals", 0x5C, "Daisiebot", "Weaves up and down in a wave as it flies."),
    ("Sonar Wave", 0x9C, "Seahorsebot", "Passes through walls and platforms."),
    ("Desert Storm", 0x1C, "Mummybot", "Steers itself toward the nearest enemy."),
    ("Magic Star", 0x8A, "Magebot", "Flies out and comes back like a boomerang."),
    ("Dynamite", 0x38, "Dynamitebot", "Blasts everything near it. Hits twice as hard."),
    ("Spiked Chain", 0xC8, "Spikebot", "Short reach, hits twice as hard."),
]
STAGES = [  # area, boss, picture, the weapon it gives (index in WEAPONS); the grid order of the PC game
    ("Deep Jungle", "Apebot", "apebot.png", 2),
    ("Flower Field", "Daisiebot", "daisiebot.png", 3),
    ("Atlantida", "Seahorsebot", "seahorsebot.png", 4),
    ("Sun Realm", "Mummybot", "mummybot.jpeg", 5),
    ("Trick Castle", "Magebot", "magebot.png", 6),
    ("Dark Mine", "Dynamitebot", "dynamitebot.png", 7),
    ("Crystal Maze", "Spikebot", "spikebot.png", 8),
    ("Infoway", "Technobot", "technobot.png", 1),
]
CASTLE = [
    ("Lava Pit", "Super Spinner", "master_spinnister.png",
     "Its core rides up and down the front of the machine."),
    ("Space Base", "Gas Terror", "terror_mask.png",
     "Hangs overhead and drifts from side to side."),
    ("Power Grid", "Heavy Tank", "tank.png",
     "Climb onto the hull to reach the turret."),
    ("Factory", "Wasper", "giant_wasp.png",
     "Platforms on both sides of its sting."),
    ("Frozen Lair", "Dr. Destrin", "dr_destin_mecha.png",
     "The final machine."),
]


def build():
    doc = BaseDocTemplate(str(OUT), pagesize=(W, H), title="Rockbot 2600 - Instruction Manual",
                          author="Iuri Fiedoruk", leftMargin=M, rightMargin=M)
    frame = Frame(M, 52, W - 2 * M, H - 52 - 40, id="f", leftPadding=0, rightPadding=0,
                  topPadding=0, bottomPadding=0)
    doc.addPageTemplates([PageTemplate("cover", [Frame(0, 0, 1, 1)], onPage=cover),
                          PageTemplate("body", [frame], onPage=footer)])
    from reportlab.platypus import NextPageTemplate
    s = [NextPageTemplate("body"), PageBreak()]

    # --- page 2: the story and contents
    s += [Banner("Rockbot 2600", "Instruction manual"), Spacer(1, 6)]
    s += [side(ART / "rockbot.png", 118, 178, [
        P("<b>THE STORY</b>", H2),
        P("Dr. Destrin has taken over the land with his machines. Chaos City, the jungle, "
          "the flower fields and the deep sea are all full of his robots, and eight robot "
          "masters stand guard over their own corners of the world."),
        P("You are <b>Rockbot</b>, a small purple robot with a big arm cannon. Clear every room, "
          "beat every master, take their weapons and carry the fight to Destrin's castle."),
        P("Every master you beat leaves you a new weapon. Use them well.")]), Spacer(1, 4)]
    s += [P("CONTENTS", H2)]
    contents = [("Getting started", 3), ("Controls", 3), ("How to play", 4), ("What you will see", 5),
                ("Weapons", 6), ("Armored enemies", 7),
                ("The eight stages and their masters", 8), ("The castle", 9),
                ("The minions", 10), ("Saving, tips and credits", 11)]
    s += [table([[P(n, CELL), P(str(p), CELLB)] for n, p in contents],
                [W - 2 * M - 40, 40], head=False)]
    s += [Spacer(1, 6), strip(["wasp.png", "rabbit4.jpg", "metools_v2.png", "bat.png"], "minions", 70, 70,
                              ["Bee", "Jumper", "Helmets", "Bat"])]
    s += [PageBreak()]

    # --- page 3: getting started + controls
    s += [Banner("Getting started"), Spacer(1, 4)]
    s += bullets([
        "Turn the console <b>off</b>, insert the Rockbot cartridge, and turn it on. Use the "
        "left joystick port. The left difficulty switch picks the difficulty (see below).",
        "Plug a <b>SaveKey</b> or <b>AtariVox</b> in the right port if you want to keep your progress.",
        "A Genesis / Mega Drive pad works in the left port. The game finds it on the title screen.",
        "<b>Fire</b> on the title screen starts <b>Chaos City</b>; beat it and you get the <b>stage "
        "select</b>, a grid with the eight masters. Move the cursor and press fire to enter a stage. "
        "Play them in <b>any order</b>: each master you beat gives you its weapon, and its tile goes dark. You have "
        "<b>3 lives</b> per try; lose them all and you are back at the grid. Entered a stage without "
        "the right weapon? Let enemies or spikes take your three lives on purpose: the game over "
        "sends you back to the grid to pick another stage.",
        "The middle tile is <b>Dr. Destrin's castle</b>: locked until all eight masters are beaten, "
        "then its five stages follow one another.",
        "Leave the title screen alone for 8 seconds and a <b>demo</b> plays. Press any button to stop it."])
    s += [P("Controls", H2)]
    rows = [[P("ACTION", HEAD), P("JOYSTICK", HEAD), P("GENESIS PAD", HEAD)],
            [P("Walk", CELLB), P("Left / Right", CELL), P("D-pad", CELL)],
            [P("Jump", CELLB), P("Up", CELL), P("C (or Up)", CELL)],
            [P("Shoot", CELLB), P("Fire button", CELL), P("B", CELL)],
            [P("Climb a ladder", CELLB), P("Up / Down at the ladder", CELL), P("D-pad", CELL)],
            [P("Change weapon", CELLB), P("<b>Down + fire</b>, or SELECT, or the fire button of the "
                                         "second controller", CELL), P("Same", CELL)],
            [P("Back to title", CELLB), P("RESET", CELL), P("RESET", CELL)]]
    s += [table(rows, [86, 160, 94])]
    s += [P("Difficulty", H2),
          P("Set the <b>left difficulty switch</b> to <b>A</b> for <b>hard mode</b>: every hit costs "
            "<b>2</b> bars of energy instead of 1, and a capsule gives 1 bar instead of 2. The marks "
            "on the title screen turn red. Switch back to B for the normal game, even in mid-stage.")]
    s += [Spacer(1, 2), P("<b>Changing weapons.</b> The color of your robot shows the ready one; "
                          "purple is the plain Rock Buster (see the Weapons page).")]
    s += [PageBreak()]

    # --- page 4: how to play
    s += [Banner("How to play"), Spacer(1, 4)]
    s += [Pic(ART / "screens/room.png", W - 2 * M, 188, 0),
          P("A room. The robot starts at the left; enemies wait inside; the gap in the right wall "
            "is the door.", style("c2", fontSize=7.6, leading=9, alignment=TA_CENTER, spaceBefore=2)),
          Spacer(1, 2)]
    s += [P("<b>Rooms and doors.</b> Each stage is a row of rooms followed by a boss room. "
            "Defeat <b>every enemy</b> in a room and the door on its right side opens. The door can be "
            "at any height: climb or jump to the ledge beside it and walk in."),
          P("<b>Energy.</b> You have 8 bars of energy, shown in yellow at the bottom of the screen "
            "(the boss has a white bar). Touching an enemy or its shot costs one bar and knocks you "
            "back. Energy <b>carries over</b> from room to room. It refills when a stage begins, when "
            "you enter a boss room and after you lose a life. The white blocks under the yellow bar "
            "are your <b>lives</b> (outside boss rooms)."),
          P("<b>Boss rooms.</b> The last room of a stage is a one-on-one fight. Beat the master and you "
            "win its weapon.")]
    s += [PageBreak()]
    s += [Banner("What you will see"), Spacer(1, 4)]
    icons = [("door", "Door", "Opens when every enemy in the room is defeated. It can be at any height."),
             ("capsule", "Energy capsule", "Left by a defeated enemy now and then. Walk over it for 2 bars of energy."),
             ("spikes", "Spikes", "Touch them and you are out at once, whatever your energy."),
             ("ladder", "Ladder", "Press Up or Down while touching it to climb. The top is a platform."),
             ("platform", "Thin platform", "Jump up through it from below, then stand on it."),
             ]
    rows = [[Pic(ART / f"screens/{k}.png", 82, 56, 0),
             [P(f"<b>{n}</b>", style("li", fontSize=9.4, leading=11, alignment=0, spaceAfter=1)),
              P(d, style("ld", fontSize=8.4, leading=10.4, alignment=0, spaceAfter=0))]]
            for k, n, d in icons]
    t = Table(rows, colWidths=[92, W - 2 * M - 92])
    t.setStyle(TableStyle([("VALIGN", (0, 0), (-1, -1), "MIDDLE"), ("LEFTPADDING", (0, 0), (-1, -1), 0),
                           ("TOPPADDING", (0, 0), (-1, -1), 4), ("BOTTOMPADDING", (0, 0), (-1, -1), 4),
                           ("LINEBELOW", (0, 0), (-1, -2), .5, Color(.7, .7, .7))]))
    s += [t]
    s += bullets([
        "<b>Dashed blocks</b> come and go every two seconds. Wait for them, then cross.",
        "Rooms with several enemies make them <b>flicker</b>: the 2600 can only draw so much at once. "
        "It is normal."])
    s += [Spacer(1, 4), strip(["bat.png", "crabby.png", "drone.png", "dolphin.png"], "minions", 70, 74)]
    s += [PageBreak()]

    # --- page 5: weapons
    s += [Banner("Weapons"), Spacer(1, 4)]
    rows = [[P("WEAPON", HEAD), P("COLOR", HEAD), P("GIVEN BY", HEAD), P("HOW IT BEHAVES", HEAD)]]
    for name, col, src, how in WEAPONS:
        rows.append([P(name, CELLB), Swatch(col), P(src, CELL), P(how, CELL)])
    s += [table(rows, [68, 40, 62, 170])]
    s += [Spacer(1, 6), P("Every weapon has its uses. Try them all on everything you meet.")]
    s += [Spacer(1, 4), strip(["technobot.png", "apebot.png", "daisiebot.png", "seahorsebot.png"], "bosses", 74, 84)]
    s += [PageBreak()]

    # --- page 6: colored enemies, weaknesses
    s += [Banner("Armored enemies"), Spacer(1, 4)]
    s += [P("Some enemies are painted in the color of a weapon. They are <b>armored</b>: the Rock "
            "Buster and every other weapon bounces off them with a metallic <i>clink</i>. Only the "
            "weapon of that color can hurt them. In each stage the armored enemies wear the color "
            "of the <b>previous stage's</b> weapon, so you always have the right tool by the time you meet them.")]
    rows = [[P("STAGE", HEAD), P("ARMOR COLOR", HEAD), P("ONLY HURT BY", HEAD)]]
    for area, boss, _, wpn in STAGES[:7]:       # Infoway has none: it is where the chain starts
        rows.append([P(area, CELL), Swatch(WEAPONS[wpn - 1][1]), P(WEAPONS[wpn - 1][0], CELLB)])
    s += [table(rows, [120, 80, 140])]
    s += [P("The eight kinds of enemy", H2)]
    kinds = [("helmet", "Helmet", "Only vulnerable while its shell is lifted. Shoot it twice."),
             ("walker", "Walker", "Patrols its ledge, back and forth."),
             ("bee", "Bee", "Drifts toward you. Keep moving."),
             ("jumper", "Jumper", "Hops toward you. Shoot it in mid-air."),
             ("turret", "Turret", "Stays put and fires at regular intervals."),
             ("blade", "Blade", "Rolls along floors and ledges, twice as fast as a walker."),
             ("bat", "Bat", "Hangs still until you pass below, then swoops down and climbs back."),
             ("charger", "Charger", "Waits until you are level with it, then rushes along the floor.")]
    rows = [[P("IN GAME", HEAD), P("ENEMY", HEAD), P("BEHAVIOR", HEAD)]]
    for key, name, text in kinds:
        rows.append([Pic(ART / f"screens/enemy_{key}.png", 40, 22, 0), P(name, CELLB), P(text, CELL)])
    s += [table(rows, [54, 56, 230])]
    s += [PageBreak()]

    # --- page 7: stages and masters
    s += [Banner("The eight stages"), Spacer(1, 2)]
    s += [P("The game starts in <b>Chaos City</b>, against the robot Milonga: it gives no weapon. "
            "After it you pick the stage on the grid; a beaten stage goes dark.")]
    cells = []
    for i, (area, boss, pic, wpn) in enumerate(STAGES):
        txt = [P(f"<b>{i + 1}. {area.upper()}</b>", style("x", fontSize=8.2, leading=10, alignment=0,
                                                       spaceAfter=1)),
               P(f"Master: <b>{boss}</b>", SMALL),
               P(f"Weapon: <b>{WEAPONS[wpn][0]}</b>", SMALL)]
        cells.append([Pic(ART / "bosses" / pic, 74, 92), txt])
    rows = [[cells[j][0], cells[j][1], cells[j + 1][0], cells[j + 1][1]] for j in range(0, 8, 2)]
    t = Table(rows, colWidths=[80, 88, 80, 92])
    t.setStyle(TableStyle([("VALIGN", (0, 0), (-1, -1), "TOP"), ("LEFTPADDING", (0, 0), (-1, -1), 0),
                           ("TOPPADDING", (0, 0), (-1, -1), 3), ("BOTTOMPADDING", (0, 0), (-1, -1), 7)]))
    s += [t, PageBreak()]

    # --- page 8: castle
    s += [Banner("The castle"), Spacer(1, 2)]
    s += [P("Beat the eight masters and Dr. Destrin's castle opens: five more stages, harder and "
            "taller. Their bosses are huge machines: find the way to reach them.")]
    rows = []
    for i, (area, boss, pic, hint) in enumerate(CASTLE):
        rows.append([Pic(ART / "bosses" / pic, 84, 54),
                     [P(f"<b>CASTLE {i + 1}: {area.upper()}</b>", style("y", fontSize=8.8, leading=11,
                                                                     alignment=0, spaceAfter=1)),
                      P(f"<b>{boss}</b>", SMALL), P(hint, SMALL)]])
    t = Table(rows, colWidths=[94, 246])
    t.setStyle(TableStyle([("VALIGN", (0, 0), (-1, -1), "TOP"), ("LEFTPADDING", (0, 0), (-1, -1), 0),
                           ("TOPPADDING", (0, 0), (-1, -1), 3), ("BOTTOMPADDING", (0, 0), (-1, -1), 3)]))
    s += [t, Spacer(1, 2)]
    s += [side(ART / "bosses" / "dr_destrin.png", 76, 100, [
        P("<b>DR. DESTRIN</b>", H2),
        P("The mind behind the machines, and the last obstacle between you and home.")])]
    s += [PageBreak()]

    # --- page 9: minions
    s += [Banner("The minions"), Spacer(1, 2)]
    s += [P("Dr. Destrin's robots come in all shapes. Learn their habits and the rooms get easier.")]
    names = ["bat", "crabby", "dog", "dolphin", "drill_tank", "drone", "ema", "fat_bee", "flying_spehere",
             "ghost", "mine_cart", "penguim", "perfuratriz", "rhino", "spike_armor", "spinning_blade",
             "tamandua", "tucano", "turtle", "wasp", "trickster", "rabbit4", "scorpion_tank", "metools_v2"]
    files = {"spike_armor": "spike_armor.jpg", "rabbit4": "rabbit4.jpg"}
    shown = [files.get(n, n + ".png") for n in names]
    labels = [n.replace("_", " ").replace("spehere", "sphere").replace("penguim", "penguin")
              .replace("perfuratriz", "borer").replace("metools v2", "helmets").replace("rabbit4", "rabbit")
              .replace("ema", "emu").title() for n in names]
    for k in range(0, 24, 5):
        s += [strip(shown[k:k + 5], "minions", 60, 66, labels[k:k + 5]), Spacer(1, 3)]
    s += [PageBreak()]

    # --- page 10: save, tips, credits
    s += [Banner("Saving, tips and credits"), Spacer(1, 2)]
    s += [P("Saving", H2),
          P("With a SaveKey or AtariVox in the right port, the game saves after every boss and "
            "the stage select marks every beaten stage. Without one, use the <b>password</b>: it is shown after every "
            "cleared stage and after a game over, so write it down. To enter one, press the console "
            "<b>SELECT</b> switch on the title screen, set the marks in the grid (<b>fire</b> marks "
            "or clears a cell), then go down to <b>OK</b> and press fire.")]
    shot = Pic(ART / "screens/password.png", 150, 90, 0)
    shot.hAlign = "CENTER"
    s += [Spacer(1, 3), shot]
    s += [P("Tips", H2)]
    s += bullets([
        "Shoot first, walk later: enemies that come to you can be cleared from a safe ledge.",
        "Look for the capsules. After a hard room, a little energy goes a long way.",
        "Bosses are not all the same. If one weapon is not working, try another.",
        "The Quake runs along the floor, the Sonar goes through walls, the Storm hunts. "
        "Pick the weapon for the room.",
        "Armored enemies are the same color as a weapon: change to it and the clinks turn into hits.",
        "Boss rooms refill your energy when you step in. Save your capsules for the stage rooms."])
    s += [P("Credits", H2),
          P("Game, program, levels, graphics and music: <b>Iuri Fiedoruk</b>. "
            "Based on the C++ game <b>Rockbot</b>. Code written in 6502 assembly with its own "
            "kernel for the Atari 2600, 32K, F4 bankswitching. PAL50, PAL60 and NTSC versions."),
          P("Source and license (GNU GPL v2): github.com/protoman/RockbotAtari")]
    doc.build(s)
    print(f"wrote {OUT} ({OUT.stat().st_size // 1024} KB)")


if __name__ == "__main__":
    build()
