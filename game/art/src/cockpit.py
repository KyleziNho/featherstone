"""Right-hand-drive automatic hatchback cockpit. Run: Blender -b --factory-startup -P cockpit.py -- <out_dir> [bake_px]"""
import sys, os, math; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kit import *; import kit
OUT, PX = sys.argv[sys.argv.index('--') + 1], int((sys.argv[sys.argv.index('--') + 2:] or ['2048'])[0]); reset()
DX = .37; EYE = (DX, 1.20, .10); CAB = (0, .95, .15); pi = math.pi
def lin(a, b, n): return [a + (b - a) * i / (n - 1) for i in range(n)]
def D(x, y, w, h): return (x / 1024, y / 1024, (x + w) / 1024, (y + h) / 1024)   # decal atlas cell
def icon(n): return D(n % 8 * 128, 512 + n // 8 * 128, 128, 128)
def dec(cell, w, h, loc, rot): quad('d', w, h, loc, rot, 'decal', cell, 'decals')

# ---------------------------------------------------------------- dashboard
def dash(x):
    d = win(x, DX - .178, DX + .178, .05); r = win(x, DX - .160, DX + .160, .012); s = -.055 * (abs(x) / .74) ** 3; pas = win(x, -.60, -.17, .02) * .008
    return [(-1.12, .955, 0), (-.96, .972, .06), (-.72, .980 + .052 * d, .08), (-.530 + .028 * d + s, .962 + .072 * d, .016), (-.528 + .030 * d + s, .938 + .067 * d, .010), (-.532 - .112 * r + s, .932 + .034 * r, .006), (-.530 - .066 * r + s, .846 - .026 * r, .006),
            (-.526 + .006 * d + s, .838 - .026 * d, .010), (-.535 + s, .812 - .010 * d, .010), (-.548 + s - pas, .800, .006), (-.575 + s - pas, .690, .035), (-.66, .575, .05), (-.80, .50, .06), (-1.0, .46, 0)]
xs = sorted(set([round(x, 4) for x in lin(-.745, .745, 78)] + [round(DX + a * e + b, 4) for a in (-1, 1) for e in (.160, .178) for b in (-.024, -.012, -.006, -.003, 0, .003, .006, .012, .024)]))
rows = [[(x, y, z) for z, y in fillet(dash(x))] for x in xs]
def dmat(i, j, c):
    if c.y > .945 or c.z < -.62 and c.y > .9: return 0
    return 0 if c.y > .83 else 1
grid('dash', rows, ['soft', 'hard'], to=(0, 1.1, .3), mf=dmat, ang=50)
# satin strip and fabric inlay in front of the passenger
grid('inlay', [[(x, y, -.522 - .055 * (abs(x) / .74) ** 3 - .010 * (1 - math.sin(pi * (y - .852) / .076) ** .4 if .852 < y < .928 else 1)) for y in lin(.852, .928, 9)] for x in lin(-.545, -.155, 26)], ['trimcloth'], to=CAB)
sweep('strip', [(x, .846, -.519 - .055 * (abs(x) / .74) ** 3) for x in lin(-.70, -.150, 30)], superell(.0035, .0045, 3, 12), ['satin'])
sweep('strip2', [(x, .846, -.519 - .055 * (abs(x) / .74) ** 3) for x in lin(.553, .70, 10)], superell(.0035, .0045, 3, 12), ['satin'])
# glove box shut line and latch
for a in ([(-.60, .795), (-.60, .640), (-.19, .640), (-.19, .795)],): 
    sweep('gb', [(x, y, -.5535 - (.795 - y) * .245 - .055 * (abs(x) / .74) ** 3) for x, y in fillet([(p[0], p[1], .02) for p in a], 5)], superell(.0012, .004, 2, 6), ['black'], up=(0, 0, 1))
rbox('latch', (.075, .022, .012), .005, (-.395, .765, -.556), 'satin')
# ------------------------------------------------------------- air vents
def vent(x, y, z, rot, R=.040):
    lathe('vring', [(R - .007, -.012), (R - .006, .004), (R - .003, .008), (R + .002, .008), (R + .006, .003), (R + .007, -.012)], 'satin', 48, (x, y, z), rot); lathe('vback', [(R - .005, -.004), (R - .005, -.0035)], 'black', 32, (x, y, z), rot)
    M = rotm(*rot)
    for k in range(-2, 3):
        h = k * .0135; w = 2 * math.sqrt(max(0, (R - .007) ** 2 - h * h)); p = G(M @ V(0, h, .001)); rbox('slat', (w, .0022, .011), .0008, (x + p.x, y + p.y, z + p.z), 'hard', (rot[0] - 14, rot[1], rot[2]), 1)
    p = G(M @ V(0, 0, .007)); rbox('vk', (.010, .013, .008), .002, (x + p.x, y + p.y, z + p.z), 'satin', rot, 2)
vent(.640, .888, -.566, (-4, -6, 0)); vent(-.640, .888, -.566, (-4, 6, 0))
# ---------------------------------------------- centre: screen, vents, heater
rbox('tab', (.262, .150, .016), .007, (0, .945, -.500), 'gloss', (-10, 7, 0), 4); rbox('tabb', (.12, .08, .06), .01, (0, .935, -.535), 'hard', (-10, 7, 0))
quad('Screen', .244, .1373, (0 + .0082 * math.sin(math.radians(7)), .945 + .0015, -.500 + .0084), (-10, 7, 0), 'screen', group='screen')
def panel(name, w, h, y, z, tilt, m, t=.012, r=.008): plate(name, superell(w / 2, h / 2, 9, 56), t, .003, [m], loc=(0, y, z), rot=(tilt, 0, 0))
panel('cvent', .272, .066, .838, -.505, -8, 'gloss')
for sx in (-1, 1):
    plate('cv', superell(.058, .024, 6, 40), .002, .0008, ['black'], loc=(sx * .066, .838, -.5035), rot=(-8, 0, 0))
    for k in range(-1, 2): rbox('cs', (.108, .0022, .012), .0008, (sx * .066, .838 + k * .0125, -.5035 + k * .0015), 'hard', (-22, 0, 0), 1)
    rbox('ck', (.010, .012, .008), .002, (sx * .066, .838, -.496), 'satin', (-8, 0, 0), 2)
plate('hz', superell(.011, .017, 5, 24), .004, .0012, ['hard'], loc=(0, .838, -.502), rot=(-8, 0, 0)); dec(icon(6), .017, .017, (0, .8385, -.5016), (-8, 0, 0))
stack = [(-.60, .82), (-.520, .806), (-.505, .765), (-.488, .700), (-.455, .625), (-.395, .560), (-.330, .525), (-.250, .512), (.010, .505), (.030, .515), (.055, .590), (.075, .604), (.335, .600), (.352, .585), (.360, .30), (-.80, .30), (-.80, .82)]
extrude('console', stack, -.118, .118, .012, ['hard'], seg=4); extrude('stacktrim', [(-.516, .802), (-.500, .765), (-.483, .700), (-.450, .627), (-.391, .564), (-.328, .530), (-.250, .5165), (-.02, .5105), (-.02, .5), (-.6, .6), (-.6, .8)], -.104, .104, .004, ['deep'])
def knob(x, y, z, tilt, R=.021):
    lathe('kb', [(R + .004, 0), (R + .004, .003), (R + .001, .005)], 'satin', 40, (x, y, z), (tilt, 0, 0)); lathe('kn', [(R, .003), (R, .020), (R - .002, .0225), (R - .005, .023)], 'hard', 72, (x, y, z), (tilt, 0, 0), wob=lambda i, j: (-.0007 if j % 2 and i < 2 else 0), ang=20); lathe('kr', [(R - .0045, .0228), (R - .005, .0236), (R - .0065, .0236), (R - .007, .0228)], 'satin', 40, (x, y, z), (tilt, 0, 0))
for i, x in enumerate((-.066, 0, .066)): knob(x, .757, -.4955, -15); dec(icon(i), .017, .017, (x, .757 + .0062, -.4955 + .0231), (-15, 0, 0))
for i, x in enumerate((-.075, -.045, -.015, .015, .045, .075)):
    rbox('bt', (.026, .015, .006), .002, (x, .712, -.4843), 'hard', (-15, 0, 0), 2)
    if i < 5: dec(icon((3, 4, 5, 2, 7)[i]), .012, .012, (x, .7128, -.4809), (-15, 0, 0))
# start button on the driver's side of the stack
lathe('startring', [(.0205, 0), (.0205, .004), (.018, .006), (.016, .004)], 'satin', 40, (.215, .775, -.5520), (-13, 0, 0)); lathe('start', [(.016, .001), (.016, .0045), (.014, .0055)], 'gloss', 40, (.215, .775, -.5520), (-13, 0, 0)); dec(D(128, 0, 256, 256), .027, .027, (.215, .7763, -.5464), (-13, 0, 0))
# ------------------------------------------------ automatic selector + tray
plate('gate', superell(.040, .070, 7, 48), .004, .0015, ['satin'], loc=(.0, .5165, -.225), rot=(-86, 0, 0)); plate('gate2', superell(.036, .066, 7, 48), .004, .001, ['hard'], loc=(.0, .5180, -.225), rot=(-86, 0, 0))
rbox('slot', (.010, .001, .078), .0004, (-.010, .5186, -.225), 'black', (4, 0, 0), 1); dec(D(0, 0, 128, 512), .020, .080, (.016, .5186, -.225), (-86, 0, 0))
g = 'sel'; sweep('ls', [(-.010, .505, -.225), (-.010, .555, -.222), (-.010, .585, -.219)], superell(.0055, .0055, 2, 16), ['satin'], group=g, up=(0, 0, 1))
rbox('lk', (.046, .072, .050), .019, (-.010, .612, -.216), 'leather', (-6, 0, 0), 6, g, taper=(1.05, 1.15)); rbox('lt', (.020, .004, .024), .0018, (-.010, .6472, -.2135), 'satin', (-6, 0, 0), 2, g); rbox('lb', (.006, .022, .018), .0025, (.0145, .622, -.216), 'satin', (-6, 0, 0), 2, g)
rbox('epb', (.022, .010, .030), .003, (.070, .5185, -.110), 'hard', (2, 0, 0)); dec(icon(15), .014, .014, (.070, .5239, -.110), (-88, 0, 0))
for z in (-.075, .0): 
    x = -.045 if z < -.05 else .035
    lathe('cup', [(.030, -.050), (.034, -.002), (.036, .001), (.041, .001), (.042, -.002)], ['black', 'satin'], 40, (x, .5145, -.062 if z < -.05 else -.010), (-90, 0, 0), mf=lambda i: 0 if i < 1 else 1, cap='back')
rbox('arm', (.200, .055, .285), .022, (0, .612, .200), 'leather', None, 6); rbox('usb', (.030, .010, .004), .0015, (-.05, .600, -.428), 'black', (-38, 0, 0), 1)

# --------------------------------------------------------- instrument cluster
CT = 20; CC = (DX, .8915, -.617)
quad('Cluster', .306, .130, CC, (-CT, 0, 0), 'cluster', group='cluster')
for x, R in ((0, .0610), (-.107, .036), (.107, .036)):
    lathe('dr', [(R - .001, 0), (R - .0005, .006), (R + .0012, .0075), (R + .003, .006), (R + .0035, 0)], 'satin', 72, G(V(*CC) + rotm(-CT) @ V(x, -.001 if x == 0 else -.012, 0))[:], (-CT, 0, 0))
CP = G(V(*CC) + rotm(-CT) @ V(0, -.001, .004)); CB = rotm(-CT)
# needle points straight up at zero rotation; the game turns it about its own z axis
sweep('nd', [(0, .002, .0015), (0, .010, .0015), (0, .050, .001)], superell(.0017, .0008, 4, 12), ['needle'], 'needle', up=(0, 0, 1), scale=lambda t: (1.25 - .85 * t, 1)); lathe('nc', [(.0085, -.001), (.0085, .003), (.007, .0042), (.0001, .0042)], 'satin', 32, group='needle')
for o in PARTS['needle']: o.data.transform(Matrix.Translation(V(*CP)) @ CB)

# ------------------------------------------------- steering wheel + column
WC = (DX, .900, -.355); WT = -24; WB = rotm(WT); g = 'wheel'; RR = .178
def rim(t):   # t from 0 at 12 o'clock, clockwise; gently flattened bottom, fatter where the hands go
    a = pi / 2 - t; f = 1 - .030 * ss(.86, 1, -math.sin(a)); return RR * math.cos(a), RR * math.sin(a) * f
N = 144; rows = []
for i in range(N + 1):
    t = 2 * pi * (i % N) / N; x, y = rim(t); q = math.hypot(x, y); hx, hy = x / q, y / q; d = math.degrees(t); d = min(d, 360 - d); th = 1 + .14 * math.exp(-((d - 58) / 13) ** 2) + .05 * math.exp(-((d - 100) / 14) ** 2); r = []
    for j in range(20):
        b = 2 * pi * j / 20; seam = -.0011 * math.exp(-((j - 10) / .5) ** 2); a, c = (.0142 * th + seam) * math.cos(b), (.0168 * th + seam) * math.sin(b); r.append((x + hx * a, y + hy * a, c))
    rows.append(r)
grid('rim', rows, ['leather', 'leather2'], group=g, closed=True, away=(0, 0, 0), mf=lambda i, j, c: 1 if any(abs(((i + .5) * 360 / N) - k) < 24 for k in (90, 270)) else 0, ang=60)
for k in (66, 114, 246, 294):   # joins between leather sections
    t = math.radians(k); x, y = rim(t); q = math.hypot(x, y); hx, hy = x / q, y / q; sweep('join', [(x + hx * .0153 * math.cos(b), y + hy * .0153 * math.cos(b), .0180 * math.sin(b)) for b in lin(0, 2 * pi, 25)], superell(.0009, .0006, 2, 6), ['black'], g, up=(-hy, hx, 0), caps=False)
for i in range(150):            # stitching round the inside
    t = 2 * pi * i / 150; x, y = rim(t); q = math.hypot(x, y); hx, hy = x / q, y / q; d = math.degrees(t)
    if any(abs(d - k) < 9 for k in (90, 270)) or 164 < d < 196: continue
    rbox('st', (.0011, .0011, .0062), .0004, (x - hx * .0137, y - hy * .0137, 0), 'thread', (28, 0, math.degrees(math.atan2(-hx, hy))), 1, g)
def spoke(a0, w0, w1, n0, r1=.170, m='hard', dz=0, tk=.0085):
    c, s = math.cos(a0), math.sin(a0); P = [(c * q, s * q, z + dz) for q, z in ((.045, -.010), (.085, -.012), (.125, -.007), (r1, -.001))]; P = catmull(P, 6)
    sweep('sp', P, superell(1, 1, 5, 28), [m], g, up=(0, 0, 1), scale=lambda t: (w0 + (w1 - w0) * t + .012 * (2 * abs(t - .5)) ** 3, tk))
spoke(0, .027, .014, 0); spoke(pi, .027, .014, 0); spoke(-pi / 2 - .16, .016, .010, 0); spoke(-pi / 2 + .16, .016, .010, 0)
for s in (0, pi): spoke(s, .0295, .0165, 0, .160, 'satin', -.0035, .0062)
hub = []
for k, zz in ((1.0, -.040), (1.02, -.012), (1.0, .002), (.965, .0085), (.90, .0130), (.892, .0118), (.884, .0131), (.70, .0185), (.45, .0215), (.22, .0225), (.01, .0228)): hub.append([(x * k, y * k - .004 * (1 - k), zz - 1.6 * (y * k) ** 2 * (k < .99)) for x, y in superell(.080, .066, 3.0, 72)])
grid('hub', hub, ['soft'], group=g, closed=True, caps=True, ang=28)
lathe('emb', [(.0165, -.002), (.0165, .0012), (.0150, .0022), (.0135, .0010)], ['satin'], 48, (0, .003, .0226), group=g)
for sx in (-1, 1):
    plate('pod', superell(.0225, .0195, 5, 36), .010, .0025, ['gloss'], g, (sx * .1035, .001, .0060), (0, -sx * 9, 0), 3)
    for j, (ix, iy) in enumerate(((0, .0105), (0, -.0105), (-.012, 0), (.012, 0))):
        n = ((10, 11, 12, 13), (14, 9, 8, 12))[sx > 0][j]; quad('wd', .0095, .0095, (sx * .1035 + ix, .001 + iy, .0064 + ix * sx * .16 * 1), (0, -sx * 9, 0), 'decal', icon(n), g)
for o in PARTS[g]: o.data.transform(Matrix.Translation(V(*WC)) @ WB)
def onaxis(o): o.data.transform(Matrix.Translation(V(*WC)) @ WB); return o
onaxis(rbox('shroud', (.104, .094, .170), .026, (0, -.006, -.122), 'hard', None, 5, taper=(.86, .98))); onaxis(lathe('collar', [(.036, -.050), (.034, -.030), (.030, -.028)], 'black', 40)); onaxis(sweep('split', [(-.0525, -.006, z) for z in lin(-.195, -.050, 4)], superell(.001, .001, 2, 6), ['black']))
for sx, g in ((-1, 'stalkL'), (1, 'stalkR')):
    P = catmull([(sx * .040, .010, -.066), (sx * .085, .016, -.062), (sx * .135, .026, -.054), (sx * .182, .034, -.045)], 6)
    onaxis(sweep('sk', P, superell(.0085, .0060, 3, 20), ['hard'], g, up=(0, 0, 1), scale=lambda t: .75 + .55 * t)); onaxis(rbox('sr', (.012, .0215, .0150), .003, (sx * .158, .0305, -.0492), 'satin', (0, 0, sx * 11), 2, g)); onaxis(rbox('se', (.010, .022, .016), .005, (sx * .184, .0345, -.0446), 'hard', (0, 0, sx * 11), 4, g))

# ----------------------------------------------------------------- doors
def door(s, z0, z1, front, nz, ny):
    ys = lin(.27, .955, ny); zs = lin(z0, z1, nz); rows = []
    def dep(z, y):
        a, b = (-.43, .30) if front else (.56, 1.02); arm = win(z, a, b, .10); top = .955
        d = .012 + .016 * math.sin(pi * ss(.27, .97, y)) + .020 * ss(.800, .835, y) * (1 - .35 * ss(.91, .96, y)) + .058 * arm * ss(.590, .640, y) * (1 - ss(.664, .676, y)) + .034 * win(z, a - .05, b, .08) * ss(.285, .30, y) * (1 - ss(.440, .452, y))
        d -= .010 * win(z, a - .10, b + .06, .015) * win(y, .690, .795, .012) + .0022 * (abs(y - .817) < .006)
        return d
    for z in zs: rows.append([(s * (.733 - dep(z, y) - .02 * ss(-.55, -.85, z)), y, z) for y in ys] + [(s * (.733 - dep(z, .955) + k), .955 + e, z) for k, e in ((.006, .006), (.016, .009), (.030, .0085))])
    a, b = (-.53, .36) if front else (.50, 1.08)
    grid('door', rows, ['hard', 'soft', 'trimcloth', 'leather'], to=CAB, ang=42, mf=lambda i, j, c: 1 if c.y > .824 else (2 if .698 < c.y < .788 and a < c.z < b else (3 if .585 < c.y < .685 and a + .08 < c.z < b - .04 else 0)))
    X = lambda z, y, o=0: s * (.733 - dep(z, y) - o); hz = (a + b) / 2 - (.22 if front else .0)
    sweep('seal', [(s * .706, .966, z) for z in lin(z0, z1, 8)], superell(.0055, .007, 3, 12), ['rubber']); sweep('dstrip', [(X(z, .803, -.001), .803, z) for z in lin(a + .01, b - .01, 24)], superell(.0025, .0032, 3, 10), ['satin'])
    # door release in a cup
    plate('hc', superell(.060, .026, 4, 40), .006, .002, ['satin'], loc=(X(hz, .742, .004), .742, hz), rot=(0, -s * 90, 0)); plate('hc2', superell(.055, .021, 4, 40), .004, .001, ['black'], loc=(X(hz, .742, .0046), .742, hz), rot=(0, -s * 90, 0))
    sweep('hl', catmull([(X(hz, .742, .004), .742, hz - .046), (X(hz, .742, .016), .742, hz - .030), (X(hz, .742, .019), .742, hz + .010), (X(hz, .742, .017), .742, hz + .044)], 6), superell(.0035, .0105, 4, 20), ['satin'], scale=lambda t: (1, .7 + .5 * t))
    if front:
        R = .072; c = (X(-.56, .47, .003), .47, -.56); lathe('spr', [(R + .004, -.006), (R + .004, .001), (R, .003), (R - .002, 0)], 'hard', 56, c, (0, -s * 90, 0)); dec(D(512, 0, 512, 512), 2 * R - .004, 2 * R - .004, (c[0] - s * .0022, c[1], c[2]), (0, -s * 90, 0))
    n = 4 if s > 0 and front else 1; ax = s * .690
    rbox('swp', (.058, .008, .060 + .036 * (n > 1) + .03), .003, (ax, .6720, -.27 if front else .64), 'gloss', None, 2)
    for k in range(n):
        x, z = (ax + (.013 if k % 2 else -.013), -.298 + (k // 2) * .036) if n > 1 else (ax, -.27 if front else .64); rbox('sw', (.018, .008, .025), .0028, (x, .6775, z), 'hard', (10, 0, 0), 3)
        if n > 1 and k < 2 or n == 1: dec(icon(8 if n == 1 else 8), .010, .010, (x, .6822, z + .001), (-80, 0, 0))
    if n > 1: lathe('mk', [(.011, 0), (.010, .009), (.008, .010)], 'hard', 28, (ax, .675, -.222), (-90, 0, 0)); 
    if front: # little triangle panel that carries the door mirror
        o = [(-.09, 0), (.075, 0), (.066, .018), (-.058, .094), (-.09, .118)]; plate('sail', o if s > 0 else [(-x, y) for x, y in o[::-1]], .014, .005, ['hard'], loc=(s * .7015, .962, -.715), rot=(0, -s * 90, 0))
for s in (-1, 1): door(s, -.90, .425, True, 84, 62); door(s, .425, 1.26, False, 40, 40)
for s in (-1, 1): # trim beside the back seat, up to the tailgate
    grid('rside', [[(s * (.722 - .055 * ss(1.24, 1.36, z) - .02 * ss(.955, .90, y)), y, z) for y in (.27, .5, .7, .85, .90, .93, .952, .966)] for z in lin(1.235, 1.90, 16)], ['hard'], to=CAB); grid('rsill', [[(s * x, .964, z) for x in (.655, .70, .765)] for z in lin(1.24, 1.88, 8)], ['hard'], to=(0, 2, 1.5))

# ------------------------------------------------- pillars, roof, headliner
def oval(a, b, p=3, n=20): return superell(a, b, p, n)
for s in (-1, 1):
    A = catmull([(s * .735, .945, -1.075), (s * .700, 1.085, -.835), (s * .655, 1.240, -.575), (s * .600, 1.385, -.325), (s * .572, 1.432, -.200)], 7)
    sweep('apil', A, oval(.031, .024, 3.2, 24), ['liner'], up=(s * .85, .4, -.2), scale=lambda t: 1.10 - .12 * t); 
    sweep('aseal', [(p[0] + s * .010, p[1] - .012, p[2] + .034) for p in A], oval(.006, .010, 2, 10), ['rubber'], up=(s, .2, 0))
    rail = catmull([(s * .572, 1.430, -.215), (s * .583, 1.452, .10), (s * .584, 1.455, .45), (s * .574, 1.442, .95), (s * .555, 1.405, 1.36)], 7); sweep('rail', rail, oval(.034, .026, 3, 20), ['liner'], up=(0, 1, 0)); sweep('rseal', [(p[0] + s * .026, p[1] - .020, p[2]) for p in rail], oval(.007, .008, 2, 10), ['rubber'])
    B = catmull([(s * .725, .27, .47), (s * .722, .60, .46), (s * .708, .95, .445), (s * .660, 1.20, .435), (s * .590, 1.430, .425)], 7); sweep('bpil', B, oval(.052, .022, 5, 28), ['liner'], up=(s, 0, 0), scale=lambda t: 1.15 - .25 * t)
    sweep('cpil', catmull([(s * .72, .94, 1.36), (s * .67, 1.18, 1.36), (s * .565, 1.42, 1.32)], 7), oval(.115, .028, 5, 28), ['liner'], up=(s, 0, 0), scale=lambda t: (1.2 - .35 * t, 1)); sweep('dpil', catmull([(s * .66, .90, 1.80), (s * .62, 1.18, 1.68), (s * .55, 1.40, 1.50)], 6), oval(.055, .035, 3, 20), ['liner'], up=(s, 0, 0))
    rbox('grab', (.018, .014, .150), .006, (s * .566, 1.402, .06), 'liner', None, 4); [rbox('gf', (.018, .030, .022), .006, (s * .566, 1.412, z), 'liner', None, 3) for z in (-.008, .128)]
    # seat belt: strap, guide, buckle
    sweep('belt', catmull([(s * .640, 1.165, .405), (s * .628, 1.05, .400), (s * .640, .75, .425), (s * .660, .42, .44)], 8), oval(.0235, .0009, 6, 12), ['belt'], up=(s, .1, 0)); rbox('guide', (.016, .040, .066), .006, (s * .650, 1.180, .420), 'hard', (0, 0, s * 12), 3); rbox('bk', (.024, .085, .034), .007, (s * (DX - .255), .475, .235), 'hard', (-14, 0, 0), 3); rbox('bkr', (.018, .004, .024), .001, (s * (DX - .255), .518, .224), 'red', (-14, 0, 0), 1)
def roofy(x, z): return 1.462 - .040 * (x / .58) ** 2 - .055 * ss(.02, -.34, z) - .070 * ss(.95, 1.62, z)
grid('liner', [[(x, roofy(x, z), z) for x in lin(-.60, .60, 25)] for z in lin(-.262, 1.56, 34)], ['liner'], to=CAB); 
sweep('header', [(x, 1.418 - .030 * (x / .58) ** 2, -.245 + .03 * (x / .58) ** 2) for x in lin(-.58, .58, 25)], oval(.040, .016, 3, 20), ['liner'])
grid('roofout', [[(x, 1.505 - .05 * (x / .62) ** 2 - .062 * ss(.05, -.36, z) - .08 * ss(.95, 1.70, z), z) for x in lin(-.63, .63, 13)] for z in lin(-.31, 1.66, 18)], ['paint'], away=CAB, group='shell')
for s in (-1, 1):
    rbox('visor', (.330, .016, .150), .0075, (s * .325, 1.392, -.120), 'liner', (-9, 0, s * 3), 4); rbox('vtab', (.075, .003, .020), .001, (s * .325, 1.3835, -.075), 'hard', (-9, 0, s * 3), 1)
rbox('maplight', (.150, .026, .110), .011, (0, 1.402, -.115), 'liner', (-8, 0, 0), 4); [rbox('ml', (.044, .004, .034), .0016, (x, 1.3885, -.105), 'lamp', (-8, 0, 0), 1) for x in (-.034, .034)]; [rbox('mb', (.013, .005, .010), .0015, (x, 1.3875, -.140), 'hard', (-8, 0, 0), 1) for x in (-.034, .034)]
# windscreen edge band, sensor pod, wipers
def screen(x, t): return (x * (.725 - .155 * t), .968 + .452 * t - .012 * x * x, -1.045 + .775 * t - .055 * (1 - x * x) * (1 - .3 * t))
for t0, t1 in ((-.03, .035), (.955, 1.03)): grid('frit', [[screen(x, t) for x in lin(-1, 1, 25)] for t in (t0, (t0 + t1) / 2, t1)], ['black'], to=CAB)
for a, b in ((-1.02, -.955), (.955, 1.02)): grid('frit', [[screen(x, t) for x in (a, b)] for t in lin(0, 1, 14)], ['black'], to=CAB)
grid('fritm', [[screen(x, t) for x in lin(-.12, .12, 6)] for t in lin(.80, .97, 5)], ['black'], to=CAB); rbox('sensor', (.070, .036, .075), .012, (0, 1.366, -.345), 'hard', (28, 0, 0), 3)
grid('Windscreen', [[screen(x, t) for x in lin(-1, 1, 17)] for t in lin(0, 1, 9)], ['glass'], to=CAB, group='glass', keepuv=True)
for x0, x1 in ((-.52, .08), (.10, .60)): P = [Vector(screen(x, .012 + .03 * k)) + Vector((0, .008, -.014)) for k, x in enumerate(lin(x0 / .72, x1 / .72, 8))]; P = [Vector((p.x, screen(p.x / .72, .02 + i * .008)[1] + .006, screen(p.x / .72, .02 + i * .008)[2] - .014)) for i, p in enumerate(P)]; sweep('wiper', P, oval(.004, .006, 3, 10), ['black'], group='shell')

# ----------------------------------------------------------------- seats
def seatsec(w, h, bol, groove=True, n=60, ins=.62):
    """Upholstered section: flat centre, raised bolsters, stitched channels between them."""
    o = []
    for i in range(n):
        t = 2 * pi * i / n; c, s = math.cos(t), math.sin(t); x = w / 2 * math.copysign(abs(c) ** .5, c); y = h / 2 * math.copysign(abs(s) ** .5, s); q = abs(x) / (w / 2)
        if s > 0: y += bol * ss(ins - .05, .86, q) - .006 * math.exp(-((q - ins) / .035) ** 2) * groove
        o.append((x, y))
    return o
def loft(name, w, h, L, bol, M, mats, ends=(.09, .09), ins=.62, wf=None, bow=0, ribs=()):
    rows = []; zs = sorted(set([(1 - math.cos(pi * i / 44)) / 2 for i in range(45)] + [r + d for r in ribs for d in (-.012, -.006, 0, .006, .012)]))
    for t in zs:
        k = min(1, math.sqrt(max(0, 1 - ((ends[0] - t) / ends[0]) ** 2)) if t < ends[0] else 1, math.sqrt(max(0, 1 - ((t - 1 + ends[1]) / ends[1]) ** 2)) if t > 1 - ends[1] else 1); k = max(.02, k); f = wf(t) if wf else 1; rib = sum(math.exp(-((t - r) / .006) ** 2) for r in ribs)
        rows.append([tuple(G(M @ V(x * f * (.80 + .20 * k), y * (.25 + .75 * k) + bow * math.sin(pi * t) - (.005 * rib if y > 0 and abs(x) < w * ins * .5 else 0), (t - .5) * L))) for x, y in seatsec(w, h, bol * (.4 + .6 * k), ins=ins)])
    n = len(rows[0]); return grid(name, rows, mats, closed=True, caps=True, mf=lambda i, j, c: 1 if j < n / 2 and abs(seatsec(w, h, 0, ins=ins)[j][0]) < w * ins / 2 else 0, ang=60)
def T(loc, rot): return Matrix.Translation(V(*loc)) @ rotm(*rot)
for s in (-1, 1):
    x = s * DX; F = ['fabric', 'seatmid']
    loft('cush', .50, .135, .53, .034, T((x, .425, .075), (5, 0, 0)), F, (.16, .06), wf=lambda t: .94 + .06 * t, ribs=(.33, .58)); rbox('sbase', (.44, .13, .44), .03, (x, .315, .09), 'hard', None, 3); rbox('sside', (.030, .10, .36), .012, (x + s * .245, .37, .09), 'hard', None, 3)
    loft('back', .49, .125, .66, .040, T((x, .770, .375), (-90 + 15, 0, 0)) @ rotm(0, 0, 0), F, (.12, .05), wf=lambda t: .80 + .20 * ss(0, .45, t), ribs=(.36, .56, .76))
    for q in (-.045, .045): sweep('post', [(x + q, 1.05, .445), (x + q, 1.15, .455)], oval(.0055, .0055, 2, 12), ['satin'], up=(0, 0, 1))
    rbox('head', (.265, .185, .085), .038, (x, 1.200, .452), 'fabric', (12, 0, 0), 6, taper=(.86, .9))
loft('rcush', 1.28, .14, .50, .006, T((0, .43, .93), (6, 0, 0)), ['fabric', 'seatmid'], (.14, .06), ins=.86); loft('rback', 1.28, .13, .62, .006, T((0, .74, 1.235), (-90 + 20, 0, 0)), ['fabric', 'seatmid'], (.08, .05), ins=.86)
for x in (-.42, .42): rbox('rhead', (.25, .13, .075), .032, (x, 1.075, 1.375), 'fabric', (14, 0, 0), 5)
# ------------------------------------------------------- floor, pedals, back
grid('floor', [[(x, .215 + .15 * win(x, -.12, .12, .10) + .16 * ss(-.62, -.95, z), z) for x in lin(-.78, .78, 40)] for z in lin(-1.02, 1.5, 24)], ['carpet'], to=CAB); grid('bulk', [[(x, y, -.96 - .04 * ss(.3, .5, y)) for x in lin(-.82, .82, 6)] for y in lin(.18, .97, 6)], ['carpet'], to=CAB)
for s in (-1, 1): rbox('mat', (.44, .010, .56), .004, (s * .40, .226, -.42), 'rubber', None, 2); rbox('sill', (.075, .07, 1.9), .02, (s * .715, .245, .25), 'hard', None, 3)
for n, x, w, h, y, z, m in (('brk', .345, .105, .058, .375, -.690, 'rubber'), ('acc', .475, .050, .125, .350, -.700, 'rubber'), ('rest', .185, .075, .15, .315, -.745, 'rubber')):
    rbox(n, (w, h, .012), .005, (x, y, z), m, (-32, 0, 0), 3)
    for k in range(-2, 3): rbox('rb', (w * .8, .004, .004), .001, (x, y + k * h * .17 + .002, z + .0075 - k * h * .17 * math.tan(math.radians(32))), 'black', (-32, 0, 0), 1)
    if n != 'rest': sweep('pa', catmull([(x, y + .01, z - .008), (x, y + .12, z - .055), (x, y + .30, z - .075)], 5), oval(.008, .005, 4, 12), ['satin'], up=(1, 0, 0))
grid('shelf', [[(x, .925 + .006 * math.cos(x * 4), z) for x in lin(-.66, .66, 12)] for z in lin(1.37, 1.84, 8)], ['carpet'], to=CAB); sweep('tailb', [(x, .900, 1.845 - .06 * (x / .66) ** 2) for x in lin(-.68, .68, 13)], oval(.030, .055, 4, 16), ['liner']); sweep('tailt', [(x, 1.385, 1.530 - .03 * (x / .55) ** 2) for x in lin(-.57, .57, 13)], oval(.040, .024, 3, 16), ['liner'])
def side(y, z): return .845 - .10 * ss(.62, 1.0, y) - .06 * ss(.55, .15, y) - .13 * ss(-1.35, -2.06, z) - .10 * ss(1.35, 2.06, z) + .010 * math.exp(-((y - .70) / .02) ** 2)
for s in (-1, 1): # outside skin: seen through the windows and in the mirrors
    grid('skin', [[(s * side(y, z), y - .16 * ss(-1.05, -2.05, z) * ss(.4, .95, y) , z) for y in lin(.20, .962, 20)] for z in lin(-2.05, 2.05, 46)], ['paint'], away=(0, .6, 0), group='shell'); sweep('oseal', [(s * .752, .966, z) for z in lin(-.88, 1.42, 10)], oval(.010, .006, 3, 10), ['black'], group='shell')
def bon(x, z): return .968 - .012 * x * x * 1.6 - .115 * ss(-1.02, -2.10, z) ** 1.3 + .012 * math.exp(-((abs(x) - .50) / .06) ** 2) - .055 * ss(.62, .80, abs(x)) - .10 * ss(-1.92, -2.06, z)
grid('bonnet', [[(x * (1 - .13 * ss(-1.35, -2.06, z)), bon(x, z), z) for x in lin(-.80, .80, 41)] for z in lin(-1.10, -2.06, 30)], ['paint'], to=(0, 3, -1.5), group='shell')
grid('scuttle', [[(x, .955 + .010 * math.sin(k * 1.5), z) for x in lin(-.74, .74, 12)] for k, z in enumerate(lin(-1.135, -1.03, 4))], ['black'], to=(0, 3, -1), group='shell')

# --------------------------------------------------------------- mirrors
MIR = {}
def aim(pos, view):
    e = (Vector(EYE) - Vector(pos)).normalized(); n = (e + Vector(view).normalized()).normalized(); yaw = math.atan2(n.x, n.z); pit = -math.asin(n.y); m = Matrix.Rotation(yaw, 3, 'Y') @ Matrix.Rotation(pit, 3, 'X'); return (C @ m @ C.transposed()).to_4x4()
def mirror(key, pos, view, w, h, p, house):
    B = aim(pos, view); M = Matrix.Translation(V(*pos)) @ B; g = 'm' + key; bm = bmesh.new(); L = bm.loops.layers.uv.new('UVMap'); f = bm.faces.new([bm.verts.new(V(x, y, 0)) for x, y in superell(w / 2, h / 2, p, 56)]); f.normal_update()
    if f.normal.dot(V(0, 0, 1)) < 0: f.normal_flip()
    for l in f.loops: q = G(l.vert.co); l[L].uv = (q.x / w + .5, q.y / h + .5)
    bmesh.ops.triangulate(bm, faces=bm.faces); o = obj('Mirror' + key, bm, 'mirror', g, uv=False); o.data.transform(M); MIR[key] = (pos, B); house(M)
def inner(M):
    for o in (plate('ih', superell(.120, .0335, 5, 64), .026, .010, ['hard'], seg=4, loc=(0, 0, -.0012)), plate('ir', superell(.1185, .0320, 5, 64), .002, .0006, ['black'], loc=(0, 0, -.0004))): o.data.transform(M)
    sweep('istem', catmull([(0, 1.318, -.425), (0, 1.345, -.405), (0, 1.362, -.372)], 5), oval(.010, .010, 2, 16), ['hard'], up=(1, 0, 0)); rbox('dim', (.014, .012, .010), .003, tuple(G(M @ V(0, -.034, -.010))), 'hard', None, 2)
def outer(s):
    def f(M):
        rows = []
        for k, d in ((.90, .003), (.985, .006), (1.0, .0), (1.03, -.018), (1.0, -.045), (.88, -.072), (.62, -.092), (.25, -.101), (.02, -.102)): rows.append([(x * k, y * k, d) for x, y in superell(.108, .074, 3.4, 56)])
        grid('mh', rows, ['paint', 'black'], group='shell', closed=True, away=(0, 0, -.04), mf=lambda i, j, c: 1 if i < 2 else 0).data.transform(M); plate('mb', superell(.099, .066, 3.4, 48), .002, .0005, ['black'], 'shell', (0, 0, -.0006)).data.transform(M)
        sweep('marm', catmull([(s * .735, .955, -.715), (s * .790, .950, -.690), (s * .850, .950, -.650)], 5), oval(.030, .016, 3, 18), ['black'], group='shell', up=(0, 1, 0))
    return f
mirror('Centre', (0, 1.300, -.405), (0, -.062, .998), .226, .056, 5, inner)
mirror('Right', (.925, .995, -.575), (.13, -.040, .99), .186, .122, 3.4, outer(1)); mirror('Left', (-.925, .995, -.560), (-.13, -.040, .99), .186, .122, 3.4, outer(-1))

# ---------------------------------------------- join, unwrap, bake, export
O = {'Cabin': join('static', 'Cabin'), 'Shell': join('shell', 'Shell'), 'Decals': join('decals', 'Decals'), 'Glass': join('glass', 'Glass'), 'Screen': join('screen', 'Screen'), 'Cluster': join('cluster', 'Cluster')}
O['SpeedNeedle'] = join('needle', 'SpeedNeedle', tuple(CP), CB); O['SteeringWheel'] = join('wheel', 'SteeringWheel', WC, WB); O['Selector'] = join('sel', 'Selector', (-.010, .505, -.225))
for k, g in (('IndicatorStalk', 'stalkL'), ('WiperStalk', 'stalkR')): O[k] = join(g, k, tuple(G(V(*WC) + WB @ V(-.04 if g == 'stalkL' else .04, .010, -.066))), WB)
for k, (p, B) in MIR.items(): O['Mirror' + k] = join('m' + k, 'Mirror' + k, p, B)
sh = O['Cabin'].copy(); sh.data = sh.data.copy(); sh.name = 'CabinShadow'; sc = bpy.context.scene; sc.collection.objects.link(sh); q = sh.modifiers.new('d', 'DECIMATE'); q.ratio = .10; dg = bpy.context.evaluated_depsgraph_get(); me = bpy.data.meshes.new_from_object(sh.evaluated_get(dg)); sh.modifiers.clear(); sh.data = me; me.materials.clear(); me.materials.append(mat('black')); [setattr(p, 'material_index', 0) for p in me.polygons]; sh.hide_render = True
for k, o in O.items(): print('TRIS', k, tris(o), [m.name for m in o.data.materials])
sc = bpy.context.scene; sc.render.engine = 'CYCLES'; cp = bpy.context.preferences.addons['cycles'].preferences
try: cp.compute_device_type = 'METAL'; cp.get_devices(); [setattr(d, 'use', True) for d in cp.devices]; sc.cycles.device = 'GPU'
except Exception as e: print('cpu bake', e)
w = bpy.data.worlds.new('w'); sc.world = w; w.use_nodes = True; nt = w.node_tree; bg = nt.nodes.get('Background') or nt.nodes.new('ShaderNodeBackground'); bg.inputs[0].default_value = (1, 1, 1, 1)
ALB = dict(soft=.10, hard=.12, liner=.62, fabric=.14, seatmid=.20, trimcloth=.22, leather=.08, carpet=.09, paint=.35, satin=.5)
for m in bpy.data.materials:
    m.use_nodes = True; b = next(n for n in m.node_tree.nodes if n.type == 'BSDF_PRINCIPLED'); a = ALB.get(m.name, .06); b.inputs['Base Color'].default_value = (a, a, a, 1); b.inputs['Roughness'].default_value = 1
def unwrap(o, margin):
    bpy.ops.object.select_all(action='DESELECT'); o.select_set(True); bpy.context.view_layer.objects.active = o; uv = o.data.uv_layers.new(name='UV2'); o.data.uv_layers.active = uv
    bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=margin, area_weight=.2); bpy.ops.object.mode_set(mode='OBJECT')
def bake(o, name, px, spp):
    img = bpy.data.images.new(name, px, px, float_buffer=True)
    for s in o.material_slots:
        nt = s.material.node_tree; n = nt.nodes.get('bk') or nt.nodes.new('ShaderNodeTexImage'); n.name = 'bk'; n.image = img; nt.nodes.active = n
    sc.cycles.samples = spp; sc.cycles.use_denoising = False; sc.cycles.max_bounces = 6; sc.render.bake.margin = 14; bpy.ops.object.select_all(action='DESELECT'); o.select_set(True); bpy.context.view_layer.objects.active = o
    bpy.ops.object.bake(type='DIFFUSE', pass_filter={'DIRECT', 'INDIRECT'}); img.filepath_raw = os.path.join(OUT, name + '.png'); img.file_format = 'PNG'; img.save(); print('BAKED', name, px)
for k in ('Glass', 'Decals', 'Screen'): O[k].hide_render = True
if PX > 0:
    unwrap(O['Cabin'], .0012); bake(O['Cabin'], 'cabin_ao', PX, 1600)
    unwrap(O['SteeringWheel'], .004)
    for k in O:
        if k not in ('SteeringWheel',): O[k].hide_render = True
    bg.inputs[1].default_value = 1; bake(O['SteeringWheel'], 'wheel_ao', 1024, 500)
for o in O.values(): o.hide_render = False; o.data.uv_layers.active_index = 0
e = bpy.data.objects.new('Eye', None); e.location = V(*EYE); sc.collection.objects.link(e)
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, 'cockpit.glb'), export_format='GLB', export_materials='EXPORT', export_image_format='NONE', export_apply=True, export_yup=True, export_tangents=False)
print('SHADOW', tris(sh)); print('DONE')
