"""Manual coupe cockpit after photos of the 2000-2006 Celica, with the bonnet, vent and rear wing of the 1990s GT-Four outside it. Reuses parts of cockpit.py. Run: Blender -b --factory-startup -P celica_cockpit.py -- <out_dir> [bake_px]
Coordinates here are LIFT higher than in the car, so that the shared parts fit; everything is lowered at the end."""
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kit import *; import kit
SRC = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'cockpit.py')).read(); LIFT = .12
def cut(a, b, *subs):
    i = SRC.index(a); t = SRC[i:SRC.index(b, i + 1)]
    for x, y in subs: assert x in t, x; t = t.replace(x, y)
    exec(compile(t, 'cockpit.py: ' + a[:30], 'exec'), globals())
cut('OUT, PX =', '# ---------------------------------------------------------------- dashboard', ('EYE = (DX, 1.20, .10)', 'EYE = (DX, 1.205, .10)'))
def oval(a, b, p=3, n=20): return superell(a, b, p, n)
# ---------------------------------------------------------------- dashboard: low, sweeping, arched over three dials
def dash(x):   # bulges out round the dials and over the glove box, and comes back towards the doors at both ends
    d = win(x, DX - .178, DX + .178, .07); r = win(x, DX - .160, DX + .160, .012); q = abs(x) / .74; s = -.055 * q ** 3 + .060 * ss(.58, .76, abs(x)); pas = win(x, -.60, -.17, .02) * .008; p = .034 * win(x, -.62, -.20, .16) + .012 * win(x, -.20, .19, .10); c = 1 - .30 * ((x - DX) / .178) ** 2; hump = .056 * d * c + .012 * win(x, -.17, .17, .10)
    return [(-1.12, .955, 0), (-.96, .970, .06), (-.74, .968 + hump, .10), (-.545 + .055 * d + s + p * .6, .955 + .076 * d + .010 * p / .034 * (1 - d), .045), (-.530 + .046 * d + s + p, .925 + .080 * d, .020), (-.532 - .112 * r + s + p * (1 - r), .915 + .051 * r, .012), (-.530 - .066 * r + s + p * .7, .862 - .042 * r, .020),
            (-.526 + .010 * d + s + p * .25, .838 - .026 * d, .015), (-.535 + s, .812 - .010 * d, .010), (-.548 + s - pas, .800, .006), (-.575 + s - pas, .690, .035), (-.66, .575, .05), (-.80, .50, .06), (-1.0, .46, 0)]
cut('xs = sorted(set([round(x, 4)', '# satin strip')
cut('# glove box', '# ---------------------------------------------- centre', ("(R + .007, -.012)], 'satin'", "(R + .007, -.012)], 'hard'"), ('vent(.640, .888, -.566, (-4, -6, 0)); vent(-.640, .888, -.566, (-4, 6, 0))', 'vent(.622, .896, -.534, (-6, -16, 0), .036); vent(-.622, .896, -.530, (-6, 16, 0), .036)'))
for sx in (-1, 1): vent(sx * .158, .948, -.519, (-12, 0, 0), .031)
# centre: a pointed arch leaning back, with display, lidded box, head unit, heater dials
def panel(name, w, h, y, z, tilt, m, t=.012, r=.008): plate(name, superell(w / 2, h / 2, 7, 56), t, .003, [m], loc=(0, y, z), rot=(tilt, 0, 0))
FT = -14; FR = rotm(FT)
def F(x, v, d=0): return tuple(Vector((0, .690, -.462)) + G(FR @ V(x, v, d)))
VT = .345
def aw(v): return .122 if v < .165 else .122 * max(0, 1 - ((v - .165) / (VT - .165)) ** 2.1) ** .72
vs = [-.012] + lin(.0, .165, 6) + [.165 + (VT - .165) * (1 - (1 - k / 26) ** 2.0) for k in range(1, 27)]; arch = [(aw(v), v) for v in vs] + [(-aw(v), v) for v in vs[-2::-1]]
plate('face', arch, .070, .006, ['silver'], loc=F(0, 0), rot=(FT, 0, 0), seg=4)
def onface(name, pts, t, m, d, r=.0012): plate(name, pts, t, r, [m], loc=F(0, 0, d), rot=(FT, 0, 0))
def trap(v0, v1, w0, w1, bow=0): return [(-w0, v0), (w0, v0)] + [(w0 + (w1 - w0) * k / 8 - 0, v0 + (v1 - v0) * k / 8) for k in range(1, 9)] + [(w1 * (1 - k / 5), v1 + bow * (1 - (1 - k / 5) ** 2)) for k in range(1, 10)] + [(-w1 + (w1 - w0) * k / 8, v1 - (v1 - v0) * k / 8) for k in range(0, 8)]
onface('lidgap', trap(.1965, .2785, .1060, .0800, .010), .003, 'black', .0006); onface('lid', trap(.1985, .2768, .1035, .0785, .010), .006, 'silver', .0040, .0025); rbox('lidk', (.020, .008, .006), .002, F(0, .2005, .0045), 'black', (FT, 0, 0), 2)
onface('disp', trap(.2975, .3120, .0560, .0400, .010), .003, 'gloss', .0014); onface('radio', [(x, .1365 + y) for x, y in superell(.1065, .0565, 9, 56)], .008, 'gloss', .0040, .002); quad('Screen', .200, .1125 * .96, F(0, .1365, .0052), (FT, 0, 0), 'screen', group='screen')
rbox('hz', (.020, .009, .006), .002, F(0, .3035, .0035), 'hard', (FT, 0, 0), 2)
for x, R, i in ((-.076, .0215, 0), (0, .0165, 1), (.076, .0215, 2)):
    p = F(x, .036, 0); lathe('hr', [(R + .009, -.002), (R + .009, .0012), (R + .007, .0024), (R + .002, .0014)], 'deep', 48, p, (FT, 0, 0)); lathe('hk', [(R, .001), (R, .015), (R - .002, .0175), (R - .005, .018)], 'hard', 56, p, (FT, 0, 0), wob=lambda i, j: (-.0008 if j % 2 and i < 2 else 0), ang=20); rbox('hp', (.0045, 2 * R - .006, .010), .0018, F(x, .036, .020), 'satin', (FT, 0, 0), 2); dec(icon(i), .010, .010, F(x + (R + .0135) * (0 if i == 1 else .0), .036 + R + .0125, .0008), (FT, 0, 0))
rbox('slide', (.070, .007, .003), .0012, F(0, .0715, .0004), 'black', (FT, 0, 0), 1); rbox('slk', (.009, .012, .010), .002, F(.018, .0715, .004), 'hard', (FT, 0, 0), 2)
for x in (-.040, .040): rbox('bt', (.015, .009, .005), .002, F(x, .012, .001), 'hard', (FT, 0, 0), 2); dec(icon(3 if x < 0 else 4), .008, .008, F(x, .0122, .0040), (FT, 0, 0))
# console: slopes from the heater to a raised tray round the lever, then cup holder and lidded box between the seats
def cy(z): return catm(z, ((-.462, .690), (-.430, .645), (-.385, .614), (-.330, .596), (-.270, .585), (-.12, .577), (.05, .570), (.13, .568)))
def catm(z, P):
    i = max(k for k in range(len(P) - 1) if P[k][0] <= z or k == 0); (z0, y0), (z1, y1) = P[i], P[i + 1]; t = min(1, (z - z0) / (z1 - z0)); m0 = (P[i + 1][1] - P[max(0, i - 1)][1]) / (P[i + 1][0] - P[max(0, i - 1)][0]) * (z1 - z0); j = min(len(P) - 1, i + 2); m1 = (P[j][1] - y0) / (P[j][0] - z0) * (z1 - z0)
    return (2 * t ** 3 - 3 * t * t + 1) * y0 + (t ** 3 - 2 * t * t + t) * m0 + (3 * t * t - 2 * t ** 3) * y1 + (t ** 3 - t * t) * m1
hl = lambda z: .084 + .038 * ss(-.31, -.462, z) + .012 * ss(-.04, .10, z)
zs = lin(-.462, .13, 34); hw = lambda z: .108 + .014 * ss(-.34, -.462, z)
grid('contop', [[(-hl(z) - .014, .30, z)] + [(-hl(z) - .007, cy(z) - .030, z), (-hl(z), cy(z) - .008, z), (-hl(z) + .008, cy(z), z)] + [(x, cy(z), z) for x in lin(-hl(z) + .016, hw(z) - .016, 9)] + [(hw(z) - .008, cy(z), z), (hw(z), cy(z) - .008, z), (hw(z) + .006, cy(z) - .030, z), (hw(z) + .010, .30, z)] for z in zs], ['silver', 'hard'], away=(0, .35, -.1), mf=lambda i, j, c: 1 if j < 1 or j > 13 else 0, ang=50)
extrude('conback', [(-.60, .700), (-.466, .690), (-.45, .30), (-.80, .30), (-.80, .82), (-.60, .82)], -.112, .116, .008, ['hard']); extrude('conbox', [(.125, .570), (.150, .600), (.600, .600), (.62, .30), (.125, .30)], -.100, .100, .010, ['hard'], seg=4); rbox('conlid', (.186, .024, .420), .010, (0, .606, .375), 'silver', None, 4)
def ontop(x, z, d=0): return (x, cy(z) + d, z)
def rot_at(z): return -90 + math.degrees(math.atan2(cy(z - .01) - cy(z + .01), .02))
plate('cubby', superell(.052, .017, 6, 36), .003, .001, ['black'], loc=ontop(.022, -.375, .001), rot=(rot_at(-.375), 0, 0)); lathe('sock', [(.0165, -.002), (.0165, .002), (.0135, .003), (.0130, .001)], 'satin', 32, ontop(-.066, -.375, .001), (rot_at(-.375), 0, 0)); lathe('sockc', [(.0125, 0), (.0125, .004), (.011, .005)], 'black', 28, ontop(-.066, -.375, .001), (rot_at(-.375), 0, 0))
plate('swp', superell(.046, .0200, 5, 36), .003, .001, ['gloss'], loc=ontop(-.024, -.082, .0025), rot=(-89, 0, 0))
for x in (-.046, -.024, -.002): rbox('csw', (.016, .007, .024), .0025, ontop(x, -.082, .004), 'hard', (3, 0, 0), 2)
lathe('cup', [(.0370, -.004), (.0370, .0030), (.0415, .0030), (.0420, -.002)], ['silver'], 40, ontop(-.034, .020, .002), (-90, 0, 0), cap=False); lathe('cupin', [(.0372, 0), (.0372, .0006), (.0001, .0006)], ['black'], 40, ontop(-.034, .020, .002), (-90, 0, 0))
lathe('ign', [(.017, -.004), (.017, .006), (.014, .008), (.012, .006)], 'satin', 32, (.505, .775, -.5480), (-13, 0, 0)); rbox('igk', (.004, .020, .026), .0015, (.505, .776, -.530), 'hard', (-13, 0, 0), 2)

# ------------------------------------------------ gear lever, gaiter, handbrake
P0 = (0, .52, -.20); GY = cy(-.20) + .002; g = 'lever'
sweep('sh', [(0, .0, 0), (0, .10, 0), (0, .196, 0)], superell(.0062, .0062, 2, 20), ['black'], g, up=(0, 0, 1), scale=lambda t: 1.1 - .2 * t)
def turned(name, prof, m, n=40, sx=1.0, sz=1.0, grp=g): return grid(name, [[(r * sx * math.cos(2 * pi * j / n), y, r * sz * math.sin(2 * pi * j / n)) for j in range(n)] for r, y in prof], m, group=grp, closed=True, caps=True, ang=40)
def rdisc(R, y):   # round printed cap with the gear pattern
    bm = bmesh.new(); L = bm.loops.layers.uv.new('UVMap'); f = bm.faces.new([bm.verts.new(V(R * math.cos(2 * pi * i / 40), y, R * math.sin(2 * pi * i / 40))) for i in range(40)]); f.normal_update()
    if f.normal.dot(V(0, 1, 0)) < 0: f.normal_flip()
    for l in f.loops: q = G(l.vert.co); l[L].uv = (.875 + .125 * q.x / .0190, 1 - (.75 + .25 * q.z / .0190))
    bmesh.ops.triangulate(bm, faces=bm.faces); obj('gp', bm, 'pattern', g, uv=False)
turned('ring', [(.0150, .176), (.0185, .178), (.0188, .188), (.0160, .191)], ['satin'])                                                          # lift ring for reverse
turned('knob', [(.0150, .189), (.0172, .192), (.0185, .202), (.0208, .216), (.0238, .232), (.0252, .245), (.0250, .256), (.0232, .265), (.0205, .270), (.0195, .2705)], ['leather'], 48, .98, 1.04)
turned('cap', [(.0200, .2690), (.0200, .2715), (.0192, .2724), (.0184, .2720), (.0001, .2720)], ['black'], 48); rdisc(.0186, .2726)
GH = .52 + .180 - GY; rows = []                                                                                                                    # gaiter: soft folds from the oval tray up to the collar
for i in range(31):
    t = i / 30; w = .15 * (1 - t) + .85 * (1 - t) ** 2.4; pl = .0030 * math.sin(i * 1.55) * math.sin(pi * min(1, t * 1.15)); r = []
    for j in range(48):
        q = 2 * pi * j / 48; c, s_ = math.cos(q), math.sin(q); c, s_ = (math.copysign(abs(k) ** .8, k) for k in (c, s_)); fold = .0028 * math.sin(q * 5 + t * 4) * math.sin(pi * t); r.append(((.0155 + (.047 - .0155) * w + pl + fold) * c, GH * t - (.004 if i == 0 else 0), (.0155 + (.062 - .0155) * w + pl + fold) * s_))
    rows.append(r)
grid('gaiter', rows, ['leather2'], group='gaiter', closed=True, away=(0, .05, 0), ang=60)
sweep('gring', [ontop(.056 * math.copysign(abs(math.cos(a)) ** .75, math.cos(a)), P0[2] + .071 * math.copysign(abs(math.sin(a)) ** .75, math.sin(a)), .002) for a in lin(0, 2 * pi, 57)], superell(.0095, .0075, 2.5, 14), ['satin'], caps=False)
H0 = (.082, .575, .11); g = 'hb'; hp = catmull([(0, -.010, .020), (0, .006, -.05), (0, .026, -.13), (0, .046, -.21), (0, .058, -.258)], 7)
sweep('hbs', hp[:16], superell(.0120, .0110, 4, 16), ['hard'], g); sweep('hbg', hp[9:], superell(1, 1, 2.6, 24), ['leather'], g, scale=lambda t: (.0135 + .0020 * math.sin(pi * t), .0185 + .0010 * math.sin(pi * t) - .003 * t))
lathe('hbb', [(.0075, -.004), (.0075, .014), (.0062, .0155)], 'satin', 24, (0, .0582, -.259), (-14, 180, 0), g); lathe('hbr', [(.0140, -.004), (.0145, 0), (.0140, .003)], 'satin', 32, (0, .0578, -.2565), (-14, 180, 0), g)
rbox('hboot', (.026, .016, .150), .006, (.084, .574, .055), 'leather2', (2, 0, 0), 4)

# --------------------------------------------------------- instrument cluster: revs, speed, fuel and warning lights
CT = 20; CC = (DX, .8915, -.617); RV = (-.097, -.008); quad('Cluster', .306, .130, CC, (-CT, 0, 0), 'cluster', (0, 0, .75, 1), group='cluster')
def oncl(x, y, z=0): return tuple(G(V(*CC) + rotm(-CT) @ V(x, y, z)))
for x, y, R, z in ((0, -.001, .0600, .0008), (-RV[0], RV[1], .0500, 0), (RV[0], RV[1], .0500, 0)):
    a = [i for i in range(73) if z or (abs(x + .0500 * math.cos(2 * pi * i / 72)) > .0 and math.hypot(x + R * math.cos(2 * pi * i / 72), y + .001 + R * math.sin(2 * pi * i / 72)) > .0605)]; runs = [a] if z else ([a] if a[0] != 0 or a[-1] != 72 else [[i - 72 for i in a if i > 36 and all(k in a for k in range(i, 73))] + [i for i in a if all(k in a for k in range(0, i + 1))]])
    for r in runs: sweep('dr', [oncl(x + R * math.cos(2 * pi * i / 72), y + R * math.sin(2 * pi * i / 72), .003 + z) for i in dict.fromkeys(sorted(r))], superell(.0024, .0034, 2.5, 12), ['satin'], up=tuple(G(rotm(-CT) @ V(0, 0, 1))), caps=False)
CB = rotm(-CT); NR = rotm(0, 0, 50); ND = {}                                                            # rest pose: 50 degrees left of straight up, so that zero is at the bottom of the dial
for key, grp, x, y, L in (('SpeedNeedle', 'needle', 0, -.001, .050), ('RevNeedle', 'revs', RV[0], RV[1], .041)):
    M = Matrix.Translation(V(*oncl(x, y, .0045))) @ CB @ NR; ND[key] = (grp, tuple(G(M.translation)), CB @ NR)
    sweep('nd', [(0, .002, .0015), (0, .010, .0015), (0, L, .001)], superell(.0019, .0008, 4, 12), ['needle'], grp, up=(0, 0, 1), scale=lambda t: (1.25 - .75 * t, 1)); lathe('nc', [(.0085, -.001), (.0085, .003), (.007, .0042), (.0001, .0042)], 'black', 32, group=grp)
    for o in PARTS[grp]: o.data.transform(M)
cut('# ------------------------------------------------- steering wheel', '# ----------------------------------------------------------------- doors',
    ("onaxis(rbox('shroud', (.104, .094, .170), .026, (0, -.006, -.122), 'hard', None, 5, taper=(.86, .98))); onaxis(lathe('collar', [(.036, -.050), (.034, -.030), (.030, -.028)], 'black', 40)); onaxis(sweep('split', [(-.0525, -.006, z) for z in lin(-.195, -.050, 4)], superell(.001, .001, 2, 6), ['black']))", "pass"), ("spoke(-pi / 2 - .16, .016, .010, 0); spoke(-pi / 2 + .16, .016, .010, 0)", "spoke(-pi / 2, .036, .026, 0)"), ("0, .027, .014, 0", ".06, .034, .020, 0"), ("spoke(pi, .027, .014, 0)", "spoke(pi - .06, .034, .020, 0)"),
    ("for s in (0, pi): spoke(s, .0295, .0165", "for s in (): spoke(s, .0265, .0175"), ("lathe('emb', [(.0165, -.002), (.0165, .0012), (.0150, .0022), (.0135, .0010)], ['satin']", "lathe('emb', [(.0310, -.004), (.0310, .0022), (.0296, .0034), (.0280, .0026), (.0001, .0036)], ['gloss']"), ("superell(.080, .066, 3.0, 72)", "superell(.070, .062, 2.5, 72)"), ("grid('hub', hub, ['soft']", "grid('hub', hub, ['leather']"), ("r1=.170, m='hard'", "r1=.170, m='leather'"), ("for o in PARTS[g]: o.data.transform(Matrix.Translation(V(*WC)) @ WB)", "emblem('badge', .046, 'chrome', g, .0016, (0, .003, .0290)); rbox('abag', (.030, .012, .003), .0012, (0, -.044, .0170), 'gloss', (12, 0, 0), 2, g)\nfor o in PARTS[g]: o.data.transform(Matrix.Translation(V(*WC)) @ WB)"), ("for sx in (-1, 1):\n    plate('pod'", "for sx in ():\n    plate('pod'"))

# column cover and tilt lever, in the axes of the wheel (z towards the driver)
g = 'column'; sweep('shroud', [(0, y, z) for y, z in ((-.006, -.036), (-.006, -.040), (-.006, -.060), (-.007, -.120), (-.009, -.190), (-.018, -.250), (-.026, -.330))], superell(1, 1, 4.5, 44), ['hard'], g, up=(0, 1, 0), scale=lambda t: (.0455 if t < .02 else .0505 + .002 * math.sin(pi * t) - .012 * ss(.62, 1, t), .0410 if t < .02 else .0470 - .017 * ss(.60, 1, t)))
lathe('collar', [(.036, -.050), (.034, -.030), (.030, -.028)], 'black', 40, group=g); sweep('split', [(-.0520, -.007, z) for z in lin(-.185, -.050, 4)], superell(.0012, .0010, 2, 6), ['black'], g); rbox('tslot', (.030, .004, .060), .0015, (-.004, -.0535, -.128), 'black', None, 2, g)
TL = (-.004, -.052, -.150); g = 'tilt'; tp = catmull([(0, 0, 0), (-.010, -.012, .022), (-.036, -.018, .050), (-.066, -.017, .082), (-.086, -.013, .106)], 6)
sweep('tarm', tp, superell(1, 1, 4, 20), ['silver'], g, up=(0, 1, 0), scale=lambda t: (.0075 + .0055 * ss(.45, .8, t), .0040 + .0012 * ss(.45, .8, t))); lathe('tpin', [(.009, -.014), (.009, .014), (.006, .016)], 'black', 20, (0, 0, 0), (0, 90, 0), g)
for k in range(5): z = .078 + .0055 * k; rbox('trib', (.020, .0016, .0018), .0006, (-.0610 - .85 * (z - .078), -.0118 + .16 * (z - .078), z), 'black', None, 1, g)

# ----------------------------------------------------------------- one long door each side, fixed panel behind it
cut('def door(', 'for s in (-1, 1): door(', ("(-.43, .30) if front", "(-.43, .42) if front"), ("(-.53, .36) if front", "(-.53, .50) if front"))
for s in (-1, 1):
    door(s, -.90, .620, True, 92, 62)
    grid('rpan', [[(s * (.733 - .012 - .016 * math.sin(pi * ss(.27, .97, y)) - .024 * ss(.800, .835, y) - .016 * win(z, .70, 1.12, .1) * win(y, .60, .70, .03)), y, z) for y in lin(.27, .955, 34)] + [(s * .700, .964, z), (s * .720, .964, z)] for z in lin(.620, 1.30, 24)], ['hard', 'soft', 'trimcloth'], to=CAB, mf=lambda i, j, c: 1 if c.y > .824 else 2 if .70 < c.y < .79 else 0)
    grid('rside', [[(s * (.722 - .055 * ss(1.24, 1.36, z) - .02 * ss(.955, .90, y)), y, z) for y in (.27, .5, .7, .85, .93, .966, 1.03)] for z in lin(1.28, 1.86, 14)], ['hard'], to=CAB)

MC = (.668, .888, -.330); MB = rotm(-38, -90 + 14, 0); SX, PX_, TZ = -.042, .054, .0125
def onpanel(o): o.data.transform(Matrix.Translation(V(*MC)) @ MB); return o
def word(t, x, y, h, m='mark', g='static'):
    c = bpy.data.curves.new('t', 'FONT'); c.body = t; c.size = h; c.offset = h * .02; c.resolution_u = 3; c.align_x = 'CENTER'; c.align_y = 'CENTER'; o = bpy.data.objects.new('t', c); bpy.context.scene.collection.objects.link(o); bpy.context.view_layer.update(); me = bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get())); bpy.data.objects.remove(o); me.materials.clear()
    for v in me.vertices: v.co = V(v.co.x + x, v.co.y + y, 0)
    me.update(); [p.flip() for p in me.polygons if p.normal.dot(V(0, 0, 1)) < 0]; return obj('word', me, m, g)
onpanel(rbox('mpod', (.200, .086, .074), .013, (.004, 0, -.037), 'hard', None, 5)); onpanel(plate('mface', superell(.0935, .0360, 7, 72), .003, .0010, ['gloss'], loc=(.004, 0, .0012), seg=2))
onpanel(lathe('mring', [(.0205, .001), (.0205, .0030), (.0190, .0038), (.0180, .0026)], 'satin', 48, (SX, 0, 0))); onpanel(lathe('pring', [(.0350, .001), (.0350, .0030), (.0334, .0038), (.0322, .0026)], 'satin', 56, (PX_, 0, 0)))
for t, x in (('L', -.035), ('R', .035)): w_ = word(t, SX + x, .0035, .0170); w_.data.transform(Matrix.Translation(V(0, 0, .0030))); onpanel(w_)
g = 'mknob'; lathe('mk0', [(.0172, 0), (.0172, .0095), (.0160, .0115), (.0001, .0120)], 'hard', 48, group=g, wob=lambda i, j: (-.0006 if j % 2 and i < 2 else 0), ang=30); rbox('mk1', (.0060, .0320, .0080), .0022, (0, 0, .0140), 'hard', None, 3, g); rbox('mk2', (.0022, .0100, .0010), .0004, (0, .0095, .0182), 'mark', None, 1, g)
g = 'mpad'; lathe('mp0', [(.0312, 0), (.0312, .0070), (.0296, .0090), (.0220, .0080), (.0001, .0068)], 'hard', 56, group=g)
for k in range(4):
    a = k * pi / 2; bm = bmesh.new(); p3 = [(-.0052, .0195), (.0052, .0195), (0, .0268)]; f = bm.faces.new([bm.verts.new(V(x * math.cos(a) - y * math.sin(a), x * math.sin(a) + y * math.cos(a), .0096)) for x, y in p3]); f.normal_update(); f.normal.dot(V(0, 0, 1)) < 0 and f.normal_flip(); obj('tri', bm, 'mark', g)
for k, x in (('lampL', -.035), ('lampR', .035)): lathe('lamp', [(.0036, 0), (.0036, .0010), (.0028, .0018), (.0001, .0021)], 'mlamp', 20, group=k)

for s in (-1, 1):   # sweeping grip from the mirror down to the arm rest
    sweep('dgrip', catmull([(s * .688, .895, -.560), (s * .655, .872, -.470), (s * .628, .815, -.360), (s * .620, .745, -.250), (s * .634, .690, -.150), (s * .660, .660, -.070)], 7), oval(.0115, .0235, 2.6, 20), ['hard'], up=(-s, .1, 0), scale=lambda t: (1, .75 + .35 * math.sin(pi * t)))
# ------------------------------------------------- pillars, roof, headliner: low roof, broad rear pillars
for s in (-1, 1):
    A = catmull([(s * .735, .945, -1.060), (s * .692, 1.070, -.840), (s * .645, 1.185, -.590), (s * .592, 1.292, -.330), (s * .562, 1.332, -.205)], 7)
    sweep('apil', A, oval(.029, .022, 3.2, 24), ['liner'], up=(s * .85, .4, -.2), scale=lambda t: 1.10 - .12 * t); sweep('aseal', [(p[0] + s * .010, p[1] - .012, p[2] + .032) for p in A], oval(.006, .010, 2, 10), ['rubber'], up=(s, .2, 0))
    rail = catmull([(s * .562, 1.330, -.215), (s * .575, 1.352, .10), (s * .575, 1.353, .45), (s * .562, 1.340, .80), (s * .548, 1.322, 1.07)], 7); sweep('rail', rail, oval(.034, .022, 3, 20), ['liner'], up=(0, 1, 0)); sweep('rseal', [(p[0] + s * .026, p[1] - .018, p[2]) for p in rail], oval(.007, .008, 2, 10), ['rubber'])
    B = catmull([(s * .725, .27, .66), (s * .722, .60, .65), (s * .706, .95, .635), (s * .652, 1.16, .620), (s * .580, 1.335, .600)], 7); sweep('bpil', B, oval(.050, .022, 5, 28), ['liner'], up=(s, 0, 0), scale=lambda t: 1.15 - .30 * t)
    sweep('cpil', catmull([(s * .700, .93, 1.36), (s * .662, 1.13, 1.28), (s * .572, 1.330, 1.00)], 8), oval(.150, .026, 5, 28), ['liner'], up=(s, 0, 0), scale=lambda t: (1.15 - .45 * t, 1))
    rbox('grab', (.018, .014, .150), .006, (s * .558, 1.300, .10), 'liner', None, 4); [rbox('gf', (.018, .030, .022), .006, (s * .558, 1.311, z), 'liner', None, 3) for z in (.032, .168)]
    sweep('belt', catmull([(s * .640, 1.120, .590), (s * .625, 1.02, .575), (s * .640, .75, .585), (s * .660, .42, .60)], 8), oval(.0235, .0009, 6, 12), ['belt'], up=(s, .1, 0)); rbox('guide', (.016, .040, .066), .006, (s * .645, 1.135, .605), 'hard', (0, 0, s * 12), 3); rbox('bk', (.024, .085, .034), .007, (s * (DX - .255), .475, .235), 'hard', (-14, 0, 0), 3); rbox('bkr', (.018, .004, .024), .001, (s * (DX - .255), .518, .224), 'red', (-14, 0, 0), 1)
def roofy(x, z): return 1.366 - .034 * (x / .57) ** 2 - .045 * ss(.02, -.34, z) - .060 * ss(.50, 1.20, z)
grid('liner', [[(x, roofy(x, z), z) for x in lin(-.59, .59, 25)] for z in lin(-.255, 1.10, 30)], ['liner'], to=CAB)
sweep('header', [(x, 1.330 - .024 * (x / .57) ** 2, -.232 + .03 * (x / .57) ** 2) for x in lin(-.57, .57, 25)], oval(.036, .013, 3, 20), ['liner'])
grid('roofout', [[(x, 1.412 - .045 * (x / .62) ** 2 - .052 * ss(.05, -.36, z) - .070 * ss(.50, 1.20, z), z) for x in lin(-.62, .62, 13)] for z in lin(-.30, 1.15, 18)], ['paint'], away=CAB, group='shell')
for s in (-1, 1): rbox('visor', (.330, .014, .130), .0065, (s * .320, 1.311, -.125), 'liner', (-9, 0, s * 3), 4); rbox('vtab', (.075, .003, .020), .001, (s * .320, 1.3035, -.085), 'hard', (-9, 0, s * 3), 1)
rbox('maplight', (.140, .020, .090), .009, (0, 1.319, -.120), 'liner', (-8, 0, 0), 4); [rbox('ml', (.044, .004, .030), .0016, (x, 1.3085, -.110), 'lamp', (-8, 0, 0), 1) for x in (-.034, .034)]
cut('# windscreen edge band', '# ----------------------------------------------------------------- seats', (".968 + .452 * t", ".968 + .366 * t"), ("-1.045 + .775 * t - .055", "-1.040 + .800 * t - .060"), ("(0, 1.366, -.345), 'hard', (28, 0, 0)", "(0, 1.300, -.345), 'hard', (22, 0, 0)"), ("(.070, .036, .075)", "(.050, .020, .050)"))

# ----------------------------------------------------------------- seats, floor, pedals
cut('# ----------------------------------------------------------------- seats', "loft('rcush'", ("bol, groove=True", "bol, groove=True"), (".034, T((x, .425", ".052, T((x, .425"), (".040, T((x, .770", ".060, T((x, .770"))
loft('rcush', 1.10, .13, .46, .006, T((0, .43, .90), (8, 0, 0)), ['fabric', 'seatmid'], (.14, .06), ins=.80); loft('rback', 1.10, .12, .56, .006, T((0, .70, 1.170), (-90 + 24, 0, 0)), ['fabric', 'seatmid'], (.08, .05), ins=.80); rbox('rdiv', (.16, .06, .40), .025, (0, .505, .90), 'hard', (8, 0, 0), 4)
for x in (-.32, .32): rbox('rhead', (.24, .09, .065), .028, (x, .985, 1.300), 'fabric', (18, 0, 0), 5)
grid('floor', [[(x, .215 + .15 * win(x, -.12, .12, .10) + .16 * ss(-.62, -.95, z), z) for x in lin(-.78, .78, 40)] for z in lin(-1.02, 1.5, 24)], ['carpet'], to=CAB); grid('bulk', [[(x, y, -.96 - .04 * ss(.3, .5, y)) for x in lin(-.82, .82, 6)] for y in lin(.18, .97, 6)], ['carpet'], to=CAB)
for s in (-1, 1): rbox('mat', (.44, .010, .56), .004, (s * .40, .226, -.42), 'rubber', None, 2); rbox('sill', (.075, .07, 1.9), .02, (s * .715, .245, .25), 'hard', None, 3)
PED = {}; tl = math.radians(32)
for n, x, w, h, y, z, holes in (('PedalClutch', .222, .068, .060, .375, -.690, [(a, b) for a in (-.020, 0, .020) for b in (-.017, .017)] + [(-.010, 0), (.010, 0)]), ('PedalBrake', .338, .072, .060, .375, -.690, [(a, b) for a in (-.022, 0, .022) for b in (-.017, .017)] + [(-.011, 0), (.011, 0)]), ('PedalAccelerator', .462, .048, .135, .350, -.700, [(a, b) for a in (-.011, .011) for b in (-.048, -.024, 0, .024, .048)]), ('rest', .143, .062, .200, .325, -.745, [(0, -.065), (0, -.015), (0, .035), (.012, .072)])):
    g = 'static' if n == 'rest' else n; rbox(n, (w, h, .008), .0035, (x, y, z), 'satin', (-32, 0, 0), 3, g, taper=(.86, 1) if n == 'rest' else None)
    for a, b in holes: R = .0105 if n == 'rest' else .0048; p = Vector((x, y, z)) + G(rotm(-32) @ V(a, b, .0041)); lathe('hole', [(R + .0016, 0), (R + .0012, .0008), (R, .0002), (.0001, .0002)], ['satin', 'black'], 16, tuple(p), (-32, 0, 0), g, mf=lambda i: 1 if i > 1 else 0)
    if n != 'rest': PED[n] = (x, y + .30, z - .075); sweep('pa', catmull([(x, y + .01, z - .008), (x, y + .12, z - .055), (x, y + .30, z - .075)], 5), oval(.008, .005, 4, 12), ['hard'], g, up=(1, 0, 0))
grid('shelf', [[(x, .975 + .006 * math.cos(x * 4), z) for x in lin(-.66, .66, 12)] for z in lin(1.28, 1.86, 8)], ['carpet'], to=CAB); sweep('tailb', [(x, 1.035, 1.820 - .06 * (x / .66) ** 2) for x in lin(-.66, .66, 13)], oval(.030, .040, 4, 16), ['liner']); sweep('tailt', [(x, 1.318 - .02 * (x / .55) ** 2, 1.085 - .03 * (x / .55) ** 2) for x in lin(-.56, .56, 13)], oval(.040, .018, 3, 16), ['liner'])

# ----------------------------------------------------------------- body seen from inside: falling bonnet, raised wings, scoop
cut('def side(y, z)', "def bon(x, z)", ("y - .16 * ss(-1.05, -2.05, z) * ss(.4, .95, y)", "y - .25 * ss(-1.00, -2.12, z) * ss(.4, .95, y)"), (".845 -", ".860 -"))
def bon(x, z): return .966 - .020 * x * x - .215 * ss(-.95, -2.45, z) / ss(-.95, -2.45, -2.10) + .026 * math.exp(-((abs(x) - .60) / .11) ** 2) * ss(-1.0, -1.35, z) - .060 * ss(.68, .82, abs(x)) - .07 * ss(-1.96, -2.12, z)
grid('bonnet', [[(x * (1 - .16 * ss(-1.35, -2.12, z)), bon(x, z), z) for x in lin(-.82, .82, 45)] for z in lin(-1.10, -2.12, 34)], ['paint'], to=(0, 3, -1.5), group='own')
SC = [(-1.600, .040), (-1.585, .048), (-1.55, .050), (-1.48, .046), (-1.40, .034), (-1.32, .016), (-1.26, .002), (-1.24, -.003)]
grid('scoop', [[(x * (1 - .25 * ss(-1.45, -1.24, z)), bon(x, z) + (h + .002) * (1 - (abs(x) / .19) ** 6) - .002, z) for x in lin(-.19, .19, 21)] for z, h in SC], ['paint'], to=(0, 3, -1.5), group='own'); grid('scoopin', [[(x, bon(x, -1.60) + k * .038 * (1 - (abs(x) / .19) ** 6), -1.598) for x in lin(-.185, .185, 15)] for k in (0, 1)], ['black'], to=(0, .9, -4), group='own')
for s in (-1, 1):
    for k in range(5): z = -1.52 - .032 * k; grid('louvre', [[(s * x, bon(x, z + d) + h, z + d) for x in lin(.33, .50, 6)] for d, h in ((-.010, .0015), (.010, .0055))], ['black'], to=(0, 3, -1.5), group='own')
# high rear wing and boot edge: only seen in the mirrors and over the shoulder
WY = 1.398
sweep('wing', [(x, WY - .020 * (abs(x) / .64) ** 3, 2.020 - .035 * (x / .64) ** 2) for x in lin(-.74, .74, 21)], [(a, b + .005 * (a / .085)) for a, b in superell(.085, .0085, 2.4, 20)], ['paint'], group='own')
for s in (-1, 1): sweep('wpost', catmull([(s * .70, 1.085, 1.985), (s * .72, 1.22, 2.000), (s * .72, WY - .020, 2.005)], 5), superell(.0600, .0080, 3, 16), ['paint'], group='own', up=(s, 0, 0))
grid('boot', [[(x, 1.030 - .03 * (x / .70) ** 4 - .02 * ss(2.05, 2.20, z), z) for x in lin(-.70, .70, 15)] for z in (1.86, 1.95, 2.05, 2.13, 2.19)], ['paint'], to=(0, 3, 2), group='shell')
grid('scuttle', [[(x, .955 + .010 * math.sin(k * 1.5), z) for x in lin(-.74, .74, 12)] for k, z in enumerate(lin(-1.135, -1.03, 4))], ['black'], to=(0, 3, -1), group='shell')
# --------------------------------------------------------------- mirrors
cut('MIR = {}', "mirror('Centre'", ("['paint', 'black'], group='shell', closed", "['paint', 'black'], group='own', closed"), ("['black'], 'shell', (0, 0, -.0006)", "['black'], 'own', (0, 0, -.0006)"), ("['black'], group='shell', up=(0, 1, 0))", "['black'], group='own', up=(0, 1, 0))"), ("(0, 1.318, -.425), (0, 1.345, -.405), (0, 1.362, -.372)", "(0, 1.262, -.378), (0, 1.290, -.372), (0, 1.306, -.350)"))
MJ = {}
def inner2(M):   # slim shell round the glass, ball joint behind it; glass and shell turn together about the ball
    g = 'hCentre'; W_, H_ = .124, .030; grid('ih', [[(x, y, z) for x, y in superell(W_ + d, H_ + d, 5, 72)] for d, z in ((-.0006, -.0004), (.0004, .0012), (.0022, .0014), (.0034, .0002), (.0036, -.0050), (.0030, -.0120), (-.0010, -.0190), (-.0090, -.0240), (-.0190, -.0265), (-.0270, -.0270))], ['black', 'hard'], group=g, closed=True, away=(0, 0, -.012), mf=lambda i, j, c: 0 if i < 1 else 1, ang=30)
    grid('ihb', [[(x * k, y * k, -.0270 - .0006 * (1 - k)) for x, y in superell(W_ - .0270, H_ - .0270, 5, 72)] for k in (1, .5, .01)], ['hard'], group=g, closed=True, to=(0, 0, -1)); rbox('dim', (.020, .0075, .0085), .0025, (0, -.0335, -.0085), 'hard', None, 3, g)
    lathe('sock', [(.0160, -.0255), (.0150, -.0310), (.0125, -.0365), (.0100, -.0390)], 'hard', 32, (0, .004, 0), None, g, cap=False)
    for o in PARTS[g]: o.data.transform(M)
    j = G(M @ V(0, .004, -.0400)); MJ['Centre'] = tuple(j); bm = bmesh.new(); bmesh.ops.create_uvsphere(bm, u_segments=24, v_segments=14, radius=.0118); obj('ball', bm, 'satin', 'static', tuple(j)); up_ = catmull([tuple(j + Vector((0, .006, -.001))), tuple(j + Vector((0, .026, -.004))), tuple(j + Vector((0, .044, .002))), (0, 1.306, -.345)], 6)
    sweep('istem', up_, oval(1, 1, 2, 20), ['hard'], up=(1, 0, 0), scale=lambda t: (.0062 + .0040 * t * t, .0062 + .0040 * t * t)); rbox('ipad', (.046, .012, .040), .0055, (0, 1.306, -.352), 'hard', (22, 0, 0), 4)
def outer2(s):   # glass set back in a dark well, so that it can turn without coming out of the housing
    def f(M):
        O_ = lambda k, z: [(x * k, y * k, z) for x, y in superell(.084 + .0050, .0475 + .0050, 3.6, 64)]; ps = [grid('well', [O_(1.0, .0085), O_(1.0, -.0220), O_(.97, -.0240), O_(.5, -.0245), O_(.01, -.0245)], ['black'], closed=True, to=(0, 0, .02), ang=30)]
        ps.append(sweep('rim', [(p[0], p[1], .0085) for p in O_(1.004, 0) + O_(1.004, 0)[:1]], superell(.0024, .0020, 2.2, 10), ['black'], up=(0, 0, 1), caps=False)); [o.data.transform(M) for o in ps]
        rows = [[(x * k + a, y * k + a * 0, d) for x, y in superell(.0925, .0560, 3.6, 56)] for k, d, a in ((.985, .0080, 0), (1.0, .004, 0), (1.03, -.018, 0), (1.0, -.045, 0), (.88, -.072, 0), (.62, -.092, 0), (.02, -.102, 0))]; grid('mh', rows, ['paint'], group='own', closed=True, away=(0, 0, -.04)).data.transform(M)
        sweep('marm', catmull([(s * .735, .955, -.715), (s * .790, .950, -.690), (s * .850, .950, -.650)], 5), oval(.030, .016, 3, 18), ['black'], group='own', up=(0, 1, 0))
    return f
mirror('Centre', (0, 1.238, -.330), (0, -.016, 1), .248, .060, 5, inner2)
mirror('Right', (.925, 1.000, -.575), (.104, -.012, .99), .168, .095, 3.6, outer2(1)); mirror('Left', (-.925, 1.000, -.560), (-.057, -.012, .99), .168, .095, 3.6, outer2(-1))

# ---------------------------------------------- lower everything, join, unwrap, bake, export
down = Matrix.Translation(V(0, -LIFT, 0)); LOCAL = ('lever', 'gaiter', 'hb', 'column', 'tilt', 'mknob', 'mpad', 'lampL', 'lampR')
for g, os_ in PARTS.items():
    if g not in LOCAL: [o.data.transform(down) for o in os_]
def dn(p): return (p[0], p[1] - LIFT, p[2])
O = {k: join(g, k) for k, g in (('Cabin', 'static'), ('Shell', 'shell'), ('ShellOwn', 'own'), ('Decals', 'decals'), ('Glass', 'glass'), ('Screen', 'screen'), ('Cluster', 'cluster'))}
O['SteeringWheel'] = join('wheel', 'SteeringWheel', dn(WC), WB)
for k, (g, p, B) in ND.items(): O[k] = join(g, k, dn(p), B)
for k, g in (('IndicatorStalk', 'stalkL'), ('WiperStalk', 'stalkR')): O[k] = join(g, k, dn(tuple(G(V(*WC) + WB @ V(-.04 if g == 'stalkL' else .04, .010, -.066)))), WB)
for k, (p, B) in MIR.items(): O['Mirror' + k] = join('m' + k, 'Mirror' + k, dn(p), B)
for k, p in PED.items(): O[k] = join(k, k, dn(p))
for k, g, p in (('GearLever', 'lever', P0), ('Gaiter', 'gaiter', (0, GY, P0[2])), ('Handbrake', 'hb', H0)): O[k] = join(g, k); O[k].matrix_world = Matrix.Translation(V(*dn(p)))
COL = Matrix.Translation(V(*dn(WC))) @ WB; PAN = Matrix.Translation(V(*dn(MC))) @ MB
for k, g, M in (('Column', 'column', COL), ('TiltLever', 'tilt', COL @ Matrix.Translation(V(*TL))), ('MirrorSwitchKnob', 'mknob', PAN @ Matrix.Translation(V(SX, 0, .0020))), ('MirrorPadKey', 'mpad', PAN @ Matrix.Translation(V(PX_, 0, .0020))), ('MirrorLampLeft', 'lampL', PAN @ Matrix.Translation(V(SX - .035, -.0145, .0012))), ('MirrorLampRight', 'lampR', PAN @ Matrix.Translation(V(SX + .035, -.0145, .0012)))): O[k] = join(g, k); O[k].matrix_world = M
O['MirrorCentreHousing'] = join('hCentre', 'MirrorCentreHousing', dn(MIR['Centre'][0]), MIR['Centre'][1]); h = O['MirrorCentreHousing']; h.parent = O['MirrorCentre']; h.matrix_parent_inverse = Matrix.Identity(4); h.matrix_basis = Matrix.Identity(4)
EYE = dn(EYE)
for k in O.values(): print('TRIS', k.name, tris(k))
cut("sh = O['Cabin'].copy()", "for k, o in O.items(): print('TRIS'"); cut("sc = bpy.context.scene; sc.render.engine", "e = bpy.data.objects.new('Eye'", ("for k in ('Glass', 'Decals', 'Screen')", "for k in ('Glass', 'Decals', 'Screen', 'GearLever', 'Gaiter', 'Handbrake', 'PedalClutch', 'PedalBrake', 'PedalAccelerator', 'Column', 'TiltLever', 'MirrorSwitchKnob', 'MirrorPadKey', 'MirrorLampLeft', 'MirrorLampRight', 'MirrorCentreHousing', 'MirrorCentre')"), ("paint=.35,", "paint=.35, silver=.30,"), ("'cabin_ao'", "'celica_ao'"), ("unwrap(O['SteeringWheel'], .004)", "O['SteeringWheel'].data.uv_layers.active_index = 0; unwrap(O['SteeringWheel'], .004)"), ("'wheel_ao'", "'celica_wheel_ao'"))
def empty(n, p, parent=None):
    e = bpy.data.objects.new(n, None); sc.collection.objects.link(e); e.location = V(*p)
    if parent: e.parent = O[parent]
# what the mirrors see of our own cabin: rear window, pillars, seats and headrests, one light mesh with the daylight painted in
import json, re as _re
GD = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'cockpit.gd')).read(); trim = {k: [float(x) for x in v.split(',')] for k, v in _re.findall(r'"(\w+)": Color\(([\d., ]+)\)', GD[GD.index('const TRIM'):GD.index('\n', GD.index('const TRIM'))])}
mc = O['Cabin'].copy(); mc.data = mc.data.copy(); mc.name = 'MirrorCabin'; sc.collection.objects.link(mc); bm = bmesh.new(); bm.from_mesh(mc.data)
bmesh.ops.delete(bm, geom=[f for f in bm.faces if not (lambda c: c.z > .08 and c.y > .66 and abs(c.x) < .74 and not (c.z > .98 and c.y > .955) and c.z < 1.40)(G(f.calc_center_median()))], context='FACES'); bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=.0004); bm.to_mesh(mc.data); bm.free()
q = mc.modifiers.new('d', 'DECIMATE'); q.ratio = min(1, 6000 / tris(mc)); dg = bpy.context.evaluated_depsgraph_get(); me = bpy.data.meshes.new_from_object(mc.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg); mc.modifiers.clear(); mc.data = me
lin1 = lambda c: ((c + .055) / 1.055) ** 2.4 if c > .04045 else c / 12.92; names = [m.name for m in me.materials]; img = bpy.data.images.get('celica_ao'); px = None
if img and PX > 0:
    import numpy as np; px = np.empty(PX * PX * 4, 'f'); img.pixels.foreach_get(px); px = px.reshape(PX, PX, 4)[:, :, 0]
ca = me.color_attributes.new('Col', 'FLOAT_COLOR', 'CORNER'); u2 = me.uv_layers.get('UV2')
for p in me.polygons:
    c = [lin1(x) for x in trim.get(names[p.material_index], [.16, .16, .17])]
    for l in p.loop_indices:
        ao = .35
        if px is not None: x, y = u2.data[l].uv; x = int(min(max(x, 0), .999) * PX); y = int(min(max(y, 0), .999) * PX); ao = float(px[max(0, y - 2):y + 3, max(0, x - 2):x + 3].max())
        k = .34 + 1.05 * min(1, max(0, ao)) ** .55; ca.data[l].color = (*[min(1, x * k) for x in c], 1)
me.materials.clear(); me.materials.append(mat('mirrorcabin')); [setattr(p, 'material_index', 0) for p in me.polygons]
for u in list(me.uv_layers): me.uv_layers.remove(u)
me.color_attributes.active_color = ca
# back window opening, drawn flat so that its size is known exactly (mirror_view() in cockpit.gd): WINDOW = left, bottom, right, top at z
WINDOW, WZ = (-.435, .979, .435, 1.201), 1.43; bm = bmesh.new(); bm.from_mesh(me); L_ = bm.loops.layers.float_color['Col']; cx, cy_, a_, b_ = 0, (WINDOW[1] + WINDOW[3]) / 2, WINDOW[2], (WINDOW[3] - WINDOW[1]) / 2; ring = []
for d, z in ((0, .035), (.004, .012), (.016, 0), (.060, -.010), (.40, -.06)): ring.append([bm.verts.new(V(max(-.545, min(.545, x)), max(.62, min(1.235, y + cy_)), WZ + z)) for x, y in superell(a_ + d, b_ + d * (.8 if d < .3 else 1.4), 7 if d < .3 else 12, 64)])      # stays inside the bodywork, or it would hide road in the door mirrors
SH = ((.025, .025, .027), (.045, .045, .048), (.33, .33, .315), (.27, .27, .26), (.12, .12, .12))
for i in range(4):
    for j in range(64):
        k = (j + 1) % 64; vs = [ring[i][j], ring[i][k], ring[i + 1][k], ring[i + 1][j]]; f = bm.faces.new(vs); f.normal_update(); idx = [i, i, i + 1, i + 1]
        if f.normal.dot(V(0, 0, -1)) < 0: f.normal_flip()
        for l in f.loops:
            q = next(m for m, r_ in enumerate(ring) if l.vert in r_); y = G(l.vert.co).y; dark = .16 if y < WINDOW[1] + .01 else 1; l[L_] = (*[c * dark for c in SH[q]], 1)
bm.to_mesh(me); bm.free(); print('TRIS MirrorCabin', tris(mc))
def spot(n, parent, M):
    e = bpy.data.objects.new(n, None); sc.collection.objects.link(e)
    if parent: e.parent = bpy.data.objects[parent]
    e.matrix_basis = M; return e
spot('MirrorSwitch', None, PAN @ Matrix.Translation(V(SX, 0, 0))); spot('MirrorPad', None, PAN @ Matrix.Translation(V(PX_, 0, 0))); bpy.context.view_layer.update()
for n, x in (('TouchLeft', -.035), ('TouchOff', 0), ('TouchRight', .035)): spot('S' + n, 'MirrorSwitch', Matrix.Translation(V(x, 0, .003 if x else .018)))
for n, x, y in (('TouchUp', 0, .025), ('TouchDown', 0, -.025), ('TouchLeft', -.025, 0), ('TouchRight', .025, 0)): spot('P' + n, 'MirrorPad', Matrix.Translation(V(x, y, .0115)))
spot('MirrorJoint', None, Matrix.Translation(V(*dn(MJ['Centre'])))); empty('Grip', (-.078, -.014, .096), 'TiltLever')
empty('Eye', EYE); empty('GearKnob', (0, .24, 0), 'GearLever'); empty('GripHandbrake', (0, .046, -.21), 'Handbrake')
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, 'celica_cockpit.glb'), export_format='GLB', export_materials='EXPORT', export_image_format='NONE', export_apply=True, export_yup=True, export_tangents=False, export_vertex_color='ACTIVE', export_all_vertex_colors=False, export_active_vertex_color_when_no_material=False)
print('GAITER follow factor', (GY - .52 + GH) / GH); print('SHADOW', tris(sh)); print('DONE')
