"""Trees, lamp column, signal head, bollard and walker. Run: Blender -b --factory-startup -P props.py -- <out_dir>
Tree atlases: bark in u 0-0.25, one branch in u 0.25-1 with its base at u = 1. Card normals point out from the crown so light rolls over the whole tree."""
import sys, os, math, random; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kit import *; import kit
OUT = sys.argv[sys.argv.index('--') + 1]; reset(); pi = math.pi
class Tree:
    def __init__(s, seed, crown): s.v = []; s.n = []; s.f = []; s.uv = []; s.r = random.Random(seed); s.c = Vector(crown)
    def tube(s, P, R, k):
        b = len(s.v); L = 0
        for i, p in enumerate(P):
            t = (P[min(i + 1, len(P) - 1)] - P[max(i - 1, 0)]).normalized(); a = t.cross(Vector((0, 0, 1)) if abs(t.z) < .9 else Vector((1, 0, 0))).normalized(); c = t.cross(a); L += (p - P[i - 1]).length if i else 0
            for j in range(k + 1): q = 2 * pi * j / k; d = a * math.cos(q) + c * math.sin(q); s.v.append(p + d * R[i]); s.n.append(d); s.uv.append((.01 + .23 * j / k, L * .45))
        for i in range(len(P) - 1):
            for j in range(k): x = b + i * (k + 1) + j; s.f.append((x, x + 1, x + k + 2, x + k + 1))
    def card(s, p, d, up, L, W, bend=0.0):
        d = d.normalized(); a = d.cross(up).normalized(); n = a.cross(d).normalized(); b = len(s.v)
        for i in range(3):
            t = i / 2; q = p + d * L * t - n * bend * L * t * t
            for j in (-1, 1): w = q + a * W * .5 * j; s.v.append(w); s.n.append(((w - s.c).normalized() + n * .25).normalized()); s.uv.append((1 - .725 * t, .5 + .495 * j))
        for i in range(2): x = b + i * 2; s.f.append((x, x + 1, x + 3, x + 2))
    def done(s, name, m):
        me = bpy.data.meshes.new(name); me.from_pydata(s.v, [], s.f); u = me.uv_layers.new(name='UVMap').data
        for l in me.loops: u[l.index].uv = s.uv[l.vertex_index]
        me.materials.append(mat(m)); me.normals_split_custom_set_from_vertices(s.n); o = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(o); print('PROP', name, sum(len(f) - 2 for f in s.f))
def bare(name, seed, H, trunk, R0, depth, spread, k0):
    T = Tree(seed, (0, 0, H * .62)); r = T.r
    def grow(p, d, L, R, lv):
        n = 4 if lv < 2 else 3; P = [p]; q = d
        for i in range(n - 1): q = (q + Vector((r.uniform(-1, 1), r.uniform(-1, 1), r.uniform(-.2, .75))) * (.07 if lv == 0 else .20)).normalized(); P.append(P[-1] + q * L / (n - 1))
        T.tube(P, [R * (1 - .45 * i / (n - 1)) * (1.45 if lv == 0 and i == 0 else 1) for i in range(n)], max(3, k0 - lv * 2))
        if lv >= depth:
            for i in range(2): a = r.uniform(0, 2 * pi); e = (q + Vector((math.cos(a), math.sin(a), r.uniform(-.1, .5))) * .55); T.card(P[-1] - q * L * .28 * i, e, Vector((r.uniform(-1, 1), r.uniform(-1, 1), .6)), L * r.uniform(1.25, 1.7), L * r.uniform(.9, 1.2), r.uniform(-.1, .1))
            return
        c = 4 if lv == 0 else 3; o = r.uniform(0, 6.28)
        for i in range(c + (1 if lv == 0 else 0)):
            a = o + i * 2.4; lead = i == 0; j = P[-1] if i < c - 1 else P[-2] + (P[-1] - P[-2]) * r.uniform(.2, .8); s = q.cross(Vector((.3, .2, 1)) if abs(q.z) < .95 else Vector((1, 0, 0))).normalized(); m = q.cross(s); e = (q * (1.1 if lead else .72) + (s * math.cos(a) + m * math.sin(a)) * spread * (.35 if lead else 1) + Vector((0, 0, .22))).normalized(); grow(j - q * .02, e, L * r.uniform(.62, .80) * (1.0 if lv else (H - trunk) / trunk * .46), R * .55 * r.uniform(.85, 1.05), lv + 1)
    grow(Vector((0, 0, -.1)), Vector((0, 0, 1)), trunk, R0, 0); T.done(name, 'bare')
bare('bareLarge', 11, 10.5, 2.9, .24, 3, .78, 9); bare('bareSmall', 5, 6.2, 1.9, .11, 2, .70, 7)
def fir():
    T = Tree(3, (0, 0, 3.0)); r = T.r; H = 8.2; T.tube([Vector((0, 0, z)) for z in (-.1, 2.5, 5.5, H)], [.17, .13, .07, .01], 7); z = .55; a = 0
    while z < H - .3:
        t = z / H; L = 2.15 * (1 - t) ** .85 + .22; n = 7 if t < .5 else 6 if t < .8 else 4
        for i in range(n): a += 2 * pi / n + r.uniform(-.2, .2); d = Vector((math.cos(a), math.sin(a), .10 + .55 * t)); T.card(Vector((0, 0, z + r.uniform(-.1, .1))), d, Vector((0, 0, 1)), L * r.uniform(.88, 1.1), L * .95, .20)
        a += .4; z += .46 * (1 - .45 * t)
    T.card(Vector((0, 0, H - .7)), Vector((0, 0, 1)), Vector((1, 0, 0)), .9, .5); T.card(Vector((0, 0, H - .7)), Vector((0, 0, 1)), Vector((0, 1, 0)), .9, .5); T.done('conifer', 'conifer')
def ever():
    T = Tree(8, (0, 0, 2.6)); r = T.r; T.tube([Vector(p) for p in ((0, 0, -.1), (.03, 0, 1.2), (-.02, .04, 2.6), (0, 0, 4.2))], [.15, .11, .07, .02], 7)
    for i in range(150):
        h = 1 - 2 * (i + .5) / 150; a = i * 2.39996; q = math.sqrt(1 - h * h); d = Vector((math.cos(a) * q, math.sin(a) * q, h)); c = Vector((0, 0, 2.75)); p = c + Vector((d.x * 1.15, d.y * 1.15, d.z * 1.55)) * r.uniform(.35, .75); e = (d + Vector((r.uniform(-.5, .5), r.uniform(-.5, .5), r.uniform(-.1, .5)))).normalized(); T.card(p, e, Vector((r.uniform(-1, 1), r.uniform(-1, 1), r.uniform(-1, 1))), r.uniform(1.0, 1.35), r.uniform(.9, 1.2), r.uniform(-.2, .2))
    T.done('evergreen', 'evergreen')
fir(); ever()
def out(name): o = join(name, name); print('PROP', name, tris(o))
g = 'lamp'      # 8 m galvanised column with a flat LED lantern over the road (+x)
lathe('col', [(.084, -.05), (.084, 1.25), (.078, 1.30), (.058, 1.34), (.036, 7.75), (.036, 7.92)], 'galv', 12, (0, 0, 0), (-90, 0, 0), g); rbox('door', (.09, .50, .012), .004, (0, .75, .082), 'galv', None, 1, g)
sweep('arm', catmull([(0, 7.85, 0), (.10, 8.0, 0), (.45, 8.05, 0), (.62, 8.06, 0)], 4), superell(.024, .024, 2, 8), ['galv'], g, up=(0, 0, 1)); rbox('head', (.62, .075, .25), .03, (.90, 8.07, 0), 'lampgrey', None, 2, g); quad('led', .40, .18, (.95, 8.031, 0), (90, 0, 0), 'led', group=g); out(g)
g = 'signal_head'   # UK 3-light head; lamp faces at y 3.05, 2.75, 2.45 on z +0.12, back plate with white edge
rbox('box', (.30, .94, .20), .03, (0, 2.75, 0), 'black', None, 2, g); rbox('plateW', (.62, 1.26, .012), .02, (0, 2.75, .02), 'white', None, 1, g); rbox('plateB', (.56, 1.20, .016), .02, (0, 2.75, .021), 'black', None, 1, g)
for y in (3.05, 2.75, 2.45): sweep('hood', [(0, y, .10), (0, y - .006, .27)], [(.122 * math.cos(math.radians(a)), .122 * math.sin(math.radians(a))) for a in range(-20, 201, 20)] + [(.116 * math.cos(math.radians(a)), .116 * math.sin(math.radians(a))) for a in range(200, -21, -20)], ['black'], g, up=(0, 1, 0))
lathe('post', [(.057, -.05), (.057, 3.42), (.05, 3.46), (.002, 3.47)], 'galv', 12, (0, 0, -.18), (-90, 0, 0), g)
for y in (2.42, 3.08): rbox('br', (.05, .05, .16), .008, (0, y, -.10), 'black', None, 1, g)
out(g)
g = 'bollard'   # traffic island bollard; the white face on +z carries the sign
rbox('base', (.40, .12, .30), .03, (0, .06, 0), 'black', None, 2, g); rbox('body', (.34, .92, .18), .05, (0, .56, 0), 'yellow', None, 3, g); rbox('face', (.30, .62, .02), .01, (0, .66, .088), 'white', None, 1, g); rbox('band', (.35, .07, .19), .05, (0, .22, 0), 'black', None, 2, g); out(g)
def person():
    """1.72 m adult facing -z. Vertex colour alpha: 0 body, .25 left leg, .5 right leg, .75 left arm, 1 right arm."""
    g = 'person'; A = {}; before = lambda: len(PARTS.get(g, []))
    def tag(a, n0):
        for o in PARTS[g][n0:]: A[o.name] = a
    def limb(P, R, m, a, k=10): n0 = before(); sweep('l', catmull([Vector(p) for p in P], 4), superell(1, 1, 2, k), [m], g, up=(0, 0, 1), scale=lambda t: (lambda x: (x, x))(R[min(int(t * (len(R) - 1)), len(R) - 2)] * (1 - (t * (len(R) - 1) - min(int(t * (len(R) - 1)), len(R) - 2))) + R[min(int(t * (len(R) - 1)), len(R) - 2) + 1] * (t * (len(R) - 1) - min(int(t * (len(R) - 1)), len(R) - 2)))); tag(a, n0)
    n0 = before(); rows = []
    for y, w, d, z in ((.80, .165, .115, 0), (.90, .175, .125, 0), (1.05, .160, .115, 0), (1.22, .185, .125, 0), (1.34, .200, .120, .005), (1.42, .170, .100, .01), (1.465, .085, .070, .012), (1.50, .060, .060, .005)): rows.append([(math.cos(q) * w * (1 - .1 * abs(math.sin(q))), y, z + math.sin(q) * d) for q in [2 * pi * i / 18 for i in range(18)]])
    grid('torso', rows, ['coat'], group=g, closed=True, caps=True); lathe('neck', [(.050, 1.44), (.050, 1.56)], 'skin', 10, (0, 0, 0), (-90, 0, 0), g); hd = [(math.sin(pi * i / 9) * .078, 1.625 - math.cos(pi * i / 9) * .118) for i in range(10)]; lathe('head', hd, 'skin', 14, (0, 0, -.012), (-90, 0, 0), g); lathe('hair', [(.086, 1.625), (.088, 1.68), (.070, 1.735), (.035, 1.757), (.002, 1.76)], 'hair', 14, (0, 0, .010), (-90, 0, 0), g); tag(0, n0)
    for s, a, b in ((-1, .25, .75), (1, .5, 1)):
        limb([(s * .085, .86, 0), (s * .088, .48, -.005), (s * .090, .10, .01)], [.088, .062, .048], 'trousers', a); n0 = before(); rbox('shoe', (.090, .085, .255), .035, (s * .092, .045, -.045), 'shoe', None, 2, g); tag(a, n0)
        limb([(s * .195, 1.375, .005), (s * .235, 1.12, .01), (s * .240, .87, -.03)], [.058, .047, .037], 'coat', b); n0 = before(); rbox('hand', (.045, .11, .07), .02, (s * .240, .81, -.035), 'skin', None, 2, g); tag(b, n0)
    C = dict(coat=(1, 1, 1), skin=(.52, .33, .24), hair=(.05, .035, .025), trousers=(.035, .042, .065), shoe=(.02, .02, .022))
    for o in PARTS[g]:
        c = o.data.color_attributes.new('Col', 'FLOAT_COLOR', 'CORNER'); nm = [m.name for m in o.data.materials]
        for p in o.data.polygons:
            for l in p.loop_indices: c.data[l].color = (*C[nm[p.material_index]], A[o.name])
        o.data.color_attributes.active_color = c
    o = join(g, g); o.data.materials.clear(); o.data.materials.append(mat('person')); print('PROP', g, tris(o))
person()
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, 'props.glb'), export_format='GLB', export_materials='EXPORT', export_image_format='NONE', export_yup=True, export_vertex_color='ACTIVE', export_all_vertex_colors=True); print('DONE')
