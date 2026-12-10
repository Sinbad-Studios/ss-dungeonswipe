"""Generate Dungeon Swipe UI sprites: concrete with gold trim, pixel art, 9-slice ready.
Usage: python gen_ui.py <outdir>
"""
import random, sys, os
from PIL import Image

OUT = sys.argv[1]
os.makedirs(OUT, exist_ok=True)

def hexc(h, a=255):
    h = h.lstrip('#'); return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), a)

OUTLINE = hexc('#120c08')
GOLD_HI = hexc('#fff0a8')
GOLD = hexc('#f2c04a')
GOLD_MID = hexc('#d29a2c')
GOLD_LO = hexc('#8a5a14')
GOLD_DK = hexc('#4f3108')
CLEAR = (0, 0, 0, 0)

def concrete(base, rng):
    """one concrete pixel: grey base, fine speckle, rare pits and flecks"""
    r = rng.random()
    if r < 0.05: d = -26           # pit
    elif r < 0.09: d = 16          # aggregate fleck
    else: d = rng.choice([-8, -5, -3, 0, 0, 0, 3, 5])
    return tuple(max(0, min(255, c + d)) for c in base[:3]) + (255,)

def shade(c, d):
    return tuple(max(0, min(255, v + d)) for v in c[:3]) + (c[3],)

def plate(w, h, base, trim, lip=0, seed=1, rivets=False, bevel=True, pressed_pad=0):
    """Concrete slab with a gold trim ring.
    trim: list of colours from the outside in (the ring layers).
    lip: rows of darker concrete under the slab (the raised edge of a button).
    pressed_pad: transparent rows on top (pressed state: slab sits lower, lip gone)."""
    rng = random.Random(seed)
    im = Image.new('RGBA', (w, h), CLEAR)
    px = im.load()
    top = pressed_pad
    bot = h - lip  # slab spans rows [top, bot)
    n = len(trim)
    for y in range(top, bot):
        for x in range(w):
            ring = min(x, w - 1 - x, y - top, bot - 1 - y)
            if ring < n:
                c = trim[ring]
                # light from top-left: lighten top/left edges of the gold, darken bottom/right
                if 0 < ring < n - 1:
                    if (y - top) == ring or x == ring: c = shade(c, 22)
                    elif (bot - 1 - y) == ring or (w - 1 - x) == ring: c = shade(c, -34)
                px[x, y] = c
            else:
                c = concrete(base, rng)
                if bevel:
                    if (y - top) == n or x == n: c = shade(c, 14)
                    elif (bot - 1 - y) == n or (w - 1 - x) == n: c = shade(c, -16)
                px[x, y] = c
    # lip: dark concrete with a gold under-rim
    for y in range(bot, h):
        for x in range(w):
            edge = x == 0 or x == w - 1 or y == h - 1
            px[x, y] = OUTLINE if edge else (GOLD_LO if y == bot else shade(concrete(base, rng), -40))
    # round the corners: knock out the outermost corner pixels
    for (cx, cy) in [(0, top), (w - 1, top), (0, h - 1), (w - 1, h - 1)]:
        px[cx, cy] = CLEAR
    if rivets:
        o = n + 1
        for (rx, ry) in [(o, top + o), (w - 2 - o, top + o), (o, bot - 2 - o), (w - 2 - o, bot - 2 - o)]:
            px[rx, ry] = GOLD_HI; px[rx + 1, ry] = GOLD
            px[rx, ry + 1] = GOLD_MID; px[rx + 1, ry + 1] = GOLD_DK
    return im

TRIM_BTN = [OUTLINE, GOLD, GOLD_MID, GOLD_LO, OUTLINE]          # 5 px ring
TRIM_SM = [OUTLINE, GOLD, OUTLINE]                               # 3 px ring
TRIM_PANEL = [OUTLINE, GOLD_LO, GOLD, GOLD_MID, GOLD_LO, OUTLINE]  # 6 px ring

CONC = hexc('#6a666c')      # button concrete (mid grey, reads against the dark scene)
CONC_HI = hexc('#7d776f')   # primary button: warmer, lighter slab
CONC_PANEL = hexc('#38343c')  # panel concrete: dark so text stays readable
CONC_WALL = hexc('#2b2830')

# buttons: 16 wide, slab 16 high + 2 lip. slice: 5 sides, bottom 7. pressed: 2 clear rows on top, no lip.
plate(16, 18, CONC, TRIM_BTN, lip=2, seed=3).save(f'{OUT}/btn.png')
plate(16, 18, CONC, TRIM_BTN, lip=0, seed=3, pressed_pad=2).save(f'{OUT}/btn-down.png')
plate(16, 18, CONC_HI, TRIM_BTN, lip=2, seed=4).save(f'{OUT}/btn-hi.png')
plate(16, 18, CONC_HI, TRIM_BTN, lip=0, seed=4, pressed_pad=2).save(f'{OUT}/btn-hi-down.png')
# small buttons: 3 px ring + 1 lip. slice 3 sides, bottom 4.
plate(10, 11, CONC, TRIM_SM, lip=1, seed=5).save(f'{OUT}/btn-sm.png')
plate(10, 11, CONC, TRIM_SM, lip=0, seed=5, pressed_pad=1).save(f'{OUT}/btn-sm-down.png')
# selected / active small button: gold-lit slab
plate(10, 11, hexc('#9a7a3a'), [OUTLINE, GOLD_HI, OUTLINE], lip=1, seed=6).save(f'{OUT}/btn-sm-on.png')
# panel: 24x24, 6 ring + rivets. slice 8 (ring + rivet room).
TRIM_PANEL = [OUTLINE, GOLD, GOLD_LO, OUTLINE]
plate(20, 20, CONC_PANEL, TRIM_PANEL, seed=7, rivets=True).save(f'{OUT}/panel.png')
# frame: same trim, hollow centre (for the arena and the board)
fr = plate(14, 14, CONC_PANEL, TRIM_PANEL, seed=7, bevel=False)
fp = fr.load()
for y in range(4, 10):
    for x in range(4, 10): fp[x, y] = CLEAR
fr.save(f'{OUT}/frame.png')
# panel highlighted (featured / selected): brighter trim
plate(20, 20, hexc('#45403a'), [OUTLINE, GOLD_HI, GOLD, OUTLINE], seed=8, rivets=True).save(f'{OUT}/panel-hi.png')

# wall: 32x32 seamless concrete blocks, 16 high courses, half-offset, dark mortar
def wall(seed=9):
    rng = random.Random(seed)
    im = Image.new('RGBA', (32, 32)); px = im.load()
    mortar = hexc('#17141b')
    for y in range(32):
        course = y // 16; yy = y % 16
        off = 0 if course == 0 else 16
        for x in range(32):
            xx = (x + off) % 32 % 16
            if yy == 15 or xx == 15:
                px[x, y] = mortar
            else:
                c = concrete(CONC_WALL, rng)
                if yy == 0 or xx == 0: c = shade(c, 9)
                elif yy == 14 or xx == 14: c = shade(c, -10)
                px[x, y] = c
    # a couple of hairline cracks
    for (sx, sy, n) in [(5, 4, 5), (22, 20, 4)]:
        x, y = sx, sy
        for _ in range(n):
            px[x % 32, y % 32] = shade(CONC_WALL, -18); x += rng.choice([1, 1, 0]); y += 1
    return im
wall().save(f'{OUT}/wall.png')
print('ok')

# ================= nav: tab bar + pixel icons =================
import math

def navbar():
    """bottom bar: gold trim on top, dark concrete below; 9-slice top 5, rest repeats"""
    rng = random.Random(11); im = Image.new('RGBA', (8, 12)); px = im.load()
    trim = [OUTLINE, GOLD_HI, GOLD, GOLD_LO, OUTLINE]
    for y in range(12):
        for x in range(8):
            px[x, y] = trim[y] if y < 5 else shade(concrete(hexc('#2a2630'), rng), 10 if y == 5 else 0)
    return im
navbar().save(f'{OUT}/navbar.png')

def tab_on():
    """active tab: raised gold plate, open at the bottom (it sinks into the bar)"""
    rng = random.Random(12); w, h = 12, 12; im = Image.new('RGBA', (w, h), CLEAR); px = im.load()
    for y in range(h):
        for x in range(w):
            if (x in (0, w - 1)) and y == 0: continue
            if y == 0 or x == 0 or x == w - 1: px[x, y] = OUTLINE
            elif y == 1 or x == 1: px[x, y] = GOLD_HI
            elif x == w - 2: px[x, y] = GOLD_LO
            else:
                c = GOLD if y < 5 else GOLD_MID
                px[x, y] = shade(c, rng.choice([-6, 0, 0, 6]))
    return im
tab_on().save(f'{OUT}/tab-on.png')

# icon palette: shared by every icon so the set reads as one family
PAL = {
    'S': hexc('#e4e8ef'), 's': hexc('#9aa3b2'), 'z': hexc('#5d6575'),   # steel
    'G': GOLD, 'Y': GOLD_HI, 'D': GOLD_LO,                              # gold
    'B': hexc('#9a6a3a'), 'b': hexc('#6a4424'),                          # leather
    'R': hexc('#e2403f'), 'r': hexc('#8f1f24'),                          # red
    'k': OUTLINE,
}
def outlined(im):
    """add the shared 1px dark outline around every filled pixel (4-neighbour)"""
    w, h = im.size; src = im.load(); out = im.copy(); px = out.load()
    for y in range(h):
        for x in range(w):
            if src[x, y][3]: continue
            if any(0 <= x + dx < w and 0 <= y + dy < h and src[x + dx, y + dy][3] for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                px[x, y] = OUTLINE
    return out
def from_art(rows, n=16):
    im = Image.new('RGBA', (n, n), CLEAR); px = im.load()
    for y, row in enumerate(rows):
        for x, ch in enumerate(row.ljust(n, '.')[:n]):
            if ch != '.': px[x, y] = PAL[ch]
    return outlined(im)

# Tiles: a 2x2 of board tiles in the game's tile colours
def icon_tiles():
    im = Image.new('RGBA', (16, 16), CLEAR); px = im.load()
    cols = [hexc('#d2464a'), hexc('#3fae6a'), hexc('#8a54d6'), hexc('#e6b52c')]
    for i, (ox, oy) in enumerate([(1, 1), (9, 1), (1, 9), (9, 9)]):
        for y in range(6):
            for x in range(6):
                if (x, y) in ((0, 0), (5, 0), (0, 5), (5, 5)): continue    # rounded corners
                c = cols[i]
                if y == 0 or (x == 0 and y < 5): c = shade(c, 45)
                elif y == 5 or x == 5: c = shade(c, -45)
                px[ox + x, oy + y] = c
        px[ox + 2, oy + 2] = shade(cols[i], 90)                          # glint
    return outlined(im)

GEAR_ART = [  # knight helm with plume
    '................',
    '...........RR...',
    '..........RRr...',
    '......SSSSRr....',
    '....SSSSSSSSs...',
    '...SSSSSSSSSss..',
    '...SSSSSSSSSss..',
    '..SSSSSSSSSSsss.',
    '..Skkkkkkkkkkss.',
    '..SSSSSsSSSSsss.',
    '..SSSSSsSSSSsss.',
    '..SkSkSsSkSkss..',
    '..sSSSSsSSSsss..',
    '...zzzzzzzzzz...',
]
MARKET_ART = [  # coin sack
    '................',
    '......bBBb......',
    '.......BB.......',
    '......YGGD......',
    '......bBBb......',
    '.....BBBBBB.....',
    '....BBBBBBBBb...',
    '...BBBBYYBBBb...',
    '...BBBYGGDBBBb..',
    '..BBBBYGGDBBBb..',
    '..BBBBBDDBBBBb..',
    '..BBBBBBBBBBBb..',
    '...bBBBBBBBBb...',
    '....bbbbbbbb....',
]
LOCK_ART = [
    '................',
    '................',
    '.....ssssss.....',
    '....ss....ss....',
    '....s......s....',
    '....s......s....',
    '...GYYYYYYYYG...',
    '...YGGGGGGGGD...',
    '...YGGGkkGGGD...',
    '...YGGGkkGGGD...',
    '...YGGGGkGGGD...',
    '...YGGGGGGGGD...',
    '...GDDDDDDDDD...',
]
def icon_cog():
    im = Image.new('RGBA', (16, 16), CLEAR); px = im.load(); c = 7.5
    for y in range(16):
        for x in range(16):
            dx, dy = x - c, y - c; r = math.hypot(dx, dy); a = math.degrees(math.atan2(dy, dx)) % 45
            tooth = r < 7.0 and (a < 12 or a > 33)
            if (r < 5.0 or tooth) and r > 2.0:
                lit = -(dx + dy)
                px[x, y] = PAL['S'] if lit > 3 else PAL['s'] if lit > -4 else PAL['z']
    return outlined(im)
def icon_swords(n=20):
    im = Image.new('RGBA', (n, n), CLEAR); px = im.load()
    def sword(flip):
        P = lambda x, y, ch: px.__setitem__(((n - 1 - x) if flip else x, y), PAL[ch])
        P(2, 2, 'S')
        for t in range(3, 12): P(t, t, 'S'); P(t + 1, t, 's' if not flip else 'S'); P(t, t + 1, 'z' if not flip else 's')
        for k in range(-3, 4): P(12 + k, 12 - k, 'G' if k < 0 else 'D')       # cross-guard
        P(12, 12, 'Y')
        for t in (13, 14): P(t, t, 'B'); P(t + 1, t, 'b')                      # grip
        P(15, 15, 'Y'); P(16, 16, 'G'); P(16, 15, 'D'); P(15, 16, 'D')          # pommel
    sword(False); sword(True)
    return outlined(im)

icon_tiles().save(f'{OUT}/ic-tiles.png')
from_art(GEAR_ART).save(f'{OUT}/ic-gear.png')
from_art(MARKET_ART).save(f'{OUT}/ic-market.png')
icon_cog().save(f'{OUT}/ic-settings.png')
icon_swords().save(f'{OUT}/ic-fight.png')
from_art(LOCK_ART).save(f'{OUT}/ic-lock.png')
print('nav ok')

# world-select chevrons (gold, shared outline); left is the mirror of right
CHEV = [
    '..........',
    '.YG.......',
    '.YGG......',
    '..YGG.....',
    '...YGG....',
    '....YGG...',
    '.....YGD..',
    '.....GGD..',
    '....GGD...',
    '...GGD....',
    '..GGD.....',
    '.GGD......',
    '.GD.......',
    '..........',
]
ch = from_art(CHEV, 14).crop((0, 0, 10, 14))
ch.save(f'{OUT}/chev-r.png')
ch.transpose(Image.FLIP_LEFT_RIGHT).save(f'{OUT}/chev-l.png')
print('chev ok')

# cleared badge: gold medal with a check, red ribbon tails
CLEAR_ART = [
    '................',
    '.....YYYYYD.....',
    '....YGGGGGGD....',
    '...YGGGGGGkGD...',
    '..YGGGGGGkkGGD..',
    '..YGkGGGkkGGGD..',
    '..YGkkGkkGGGGD..',
    '..YGGkkkGGGGGD..',
    '...YGGkGGGGGD...',
    '....DGGGGGGD....',
    '.....DDDDDD.....',
    '....RRr..rRR....',
    '....RRr..rRR....',
    '....Rr....rR....',
]
from_art(CLEAR_ART).save(f'{OUT}/ic-cleared.png')
print('badge ok')
