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
def bare(name, seed, H, R0, limbs, reach, k0):
    """Winter tree: one leader to the top, limbs from a fifth of the way up, fans of twigs at every end."""
    T = Tree(seed, (0, 0, H * .55)); r = T.r; ax = [Vector((0, 0, -.1))]; d = Vector((0, 0, 1)); n = 8
    for i in range(n): d = (d + Vector((r.uniform(-1, 1), r.uniform(-1, 1), .5)) * .09).normalized(); ax.append(ax[-1] + d * H * .92 / n)
    T.tube(ax, [R0 * (1.35 if i == 0 else 1) * (1 - i / n) ** .8 + .012 for i in range(n + 1)], k0)
    def twigs(p, e, L, c):
        for i in range(c): a = r.uniform(0, 6.28); T.card(p - e * L * .12 * i, (e + Vector((math.cos(a), math.sin(a), r.uniform(0, .6))) * .5), Vector((r.uniform(-1, 1), r.uniform(-1, 1), .5)), L * r.uniform(.9, 1.2), L * r.uniform(.7, .95), r.uniform(-.1, .1))
    for i in range(limbs):
        t = .20 + .74 * (i + r.random() * .6) / limbs; f = t * n; j = int(f); p = ax[j].lerp(ax[j + 1], f - j); a = i * 2.39996 + r.uniform(-.4, .4); L = reach * (math.sin(pi * min(1, (t - .08) / .92) ** .75) * .85 + .22); up = .55 + .9 * t; e = Vector((math.cos(a), math.sin(a), up)).normalized(); q = [p]
        for m in range(3): e = (e + Vector((r.uniform(-1, 1), r.uniform(-1, 1), .45)) * .16).normalized(); q.append(q[-1] + e * L / 3)
        rr0 = R0 * (1 - t) ** .8 * .55 + .012; T.tube(q, [rr0, rr0 * .7, rr0 * .45, .010], max(3, k0 - 4)); twigs(q[3], e, L * .62, 2); 
        for m, k in ((1, 1), (2, -1), (2, 1)):
            sd = e.cross(Vector((0, 0, 1))).normalized() * k; e2 = (e * .7 + sd * .7 + Vector((0, 0, .35))).normalized(); q2 = [q[m], q[m] + e2 * L * .22, q[m] + (e2 + Vector((0, 0, .2))).normalized() * L * .42]
            if H > 8: T.tube(q2, [rr0 * .45, rr0 * .3, .008], 3)
            twigs(q2[2] - e2 * L * .1, e2, L * .60, 1)
    twigs(ax[-1] - d * .6, d, H * .13, 2); T.done(name, 'bare')
bare('bareLarge', 11, 12.0, .24, 17, 3.9, 8); bare('bareSmall', 5, 6.4, .10, 10, 1.9, 6)
def clump(name, seed, W, H, D, n, m):
    """A bulge of leafy twigs to break up a flat hedge; back at z = 0, 1 m of hedge at a time."""
    T = Tree(seed, (0, D * .8, H * .3)); r = T.r
    for i in range(n):
        x = r.uniform(-W / 2, W / 2); h = r.random() ** .8 * H; face = r.random() < .72; p = Vector((x, -r.uniform(-.06, .06), h)) if face else Vector((x, r.uniform(0, D), H - .12)); e = Vector((r.uniform(-.8, .8), -1 if face else r.uniform(-.7, .4), r.uniform(-.1, .9) if face else 1.1)); T.card(p - e.normalized() * .16, e, Vector((r.uniform(-1, 1), r.uniform(-.4, .4), r.uniform(-1, 1))), r.uniform(.32, .50), r.uniform(.32, .46))
    T.done(name, m)
clump('hedge_clump', 21, 1.1, 1.62, .8, 19, 'hedgeleaf')
def garden():
    T = Tree(31, (0, 0, .3)); r = T.r
    for i in range(26):
        x = r.uniform(-.52, .52); a = r.uniform(0, 6.28); h = r.uniform(.08, .78); T.card(Vector((x, math.sin(a) * .12, h)), Vector((r.uniform(-.5, .5), math.sin(a), .15 + h * .7)), Vector((r.uniform(-1, 1), .3, r.uniform(-1, 1))), .40, .42)
    T.done('garden_hedge', 'hedgeleaf')
garden()
def shrub():
    T = Tree(33, (0, 0, .4)); r = T.r
    for i in range(20): a = i * 2.4; h = r.random(); T.card(Vector((0, 0, .15 + h * .35)), Vector((math.cos(a), math.sin(a), .2 + h)), Vector((r.uniform(-1, 1), r.uniform(-1, 1), .4)), r.uniform(.5, .75), .6)
    T.done('shrub', 'evergreen')
shrub()
def field_hedge():
    """8 m of field boundary for the middle distance: a lumpy body with ragged twigs along the top."""
    T = Tree(41, (0, 0, 0)); r = T.r; nx = 9; prof = [(-.75, 0), (-.9, .7), (-.55, 1.5), (0, 1.8), (.55, 1.5), (.9, .7), (.75, 0)]; b = len(T.v)
    for i in range(nx):
        for j, (y, z) in enumerate(prof): k = 1 if i in (0, nx - 1) else r.uniform(.78, 1.2); T.v.append(Vector((-4 + 8 * i / (nx - 1), y * k, z * k))); T.n.append(Vector((r.uniform(-.2, .2), y, z * .6 + .1)).normalized()); T.uv.append((.30 + .62 * ((i * .37) % 1), .30 + .4 * j / 6))
    for i in range(nx - 1):
        for j in range(6): q = b + i * 7 + j; T.f.append((q, q + 7, q + 8, q + 1))
    T.done('field_hedge_body', 'hedgesolid')
    T = Tree(42, (0, 0, 0)); r = T.r
    for i in range(13): x = -3.9 + i * .65; T.card(Vector((x, r.uniform(-.4, .4), 1.25)), Vector((r.uniform(-.4, .4), r.uniform(-.5, .5), 1)), Vector((r.uniform(-.3, .3), 1, 0)), r.uniform(.8, 1.5), 1.0)
    T.done('field_hedge_top', 'bare')
field_hedge()
def treeline():
    """60 m of far wood as a gently curved picture."""
    me = bpy.data.meshes.new('treeline'); v = []; u = []; f = []
    for i in range(7): x = -30 + 10 * i; y = (x / 30) ** 2 * 5; v += [(x, y, -.3), (x, y, 14)]; u += [(.004 + .992 * i / 6, .02), (.004 + .992 * i / 6, .97)]
    f = [(i * 2, i * 2 + 2, i * 2 + 3, i * 2 + 1) for i in range(6)]; me.from_pydata(v, [], f); L = me.uv_layers.new(name='UVMap').data
    for l in me.loops: L[l.index].uv = u[l.vertex_index]
    me.materials.append(mat('treeline')); me.normals_split_custom_set_from_vertices([(0, -.5, .87)] * len(v)); o = bpy.data.objects.new('treeline', me); bpy.context.scene.collection.objects.link(o)
treeline()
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
