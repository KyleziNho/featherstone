"""Traffic vehicles, three detail levels each. Run: Blender -b --factory-startup -P vehicles.py -- <out_dir>
Vertex colour rgb = colour (white = paint, tinted in game); alpha = part id / 16 (see ID). UV = wheel centre (y, z), UV2 = (wheel centre x, 1 if front)."""
import sys, os, math; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kit import *; import kit
OUT = sys.argv[sys.argv.index('--') + 1]; reset(); pi = math.pi
ID = dict(paint=0, trim=1, glass=2, metal=3, head=4, tail=5, indL=6, indR=7, rev=8, tyre=9, rim=10, plateF=11, plateR=12, liner=13, box=14)
COL = dict(paint=(1, 1, 1), trim=(.022, .023, .025), glass=(.012, .016, .02), metal=(.55, .56, .57), head=(.8, .83, .86), tail=(.35, .008, .008), indL=(.75, .27, .03), indR=(.75, .27, .03), rev=(.75, .75, .75), tyre=(.018, .018, .019), rim=(.42, .43, .45), plateF=(.8, .8, .78), plateR=(.80, .55, .03), liner=(.008, .008, .009), box=(.75, .76, .76))
def lin(a, b, n): return [a + (b - a) * i / (n - 1) for i in range(n)]
def curve(P, z):
    """Smooth curve through (z, value) points (monotone, so it never overshoots)."""
    if z <= P[0][0]: return P[0][1]
    if z >= P[-1][0]: return P[-1][1]
    n = len(P); d = [(P[i + 1][1] - P[i][1]) / (P[i + 1][0] - P[i][0]) for i in range(n - 1)]; m = [d[0]] + [0 if d[i - 1] * d[i] <= 0 else 2 * d[i - 1] * d[i] / (d[i - 1] + d[i]) for i in range(1, n - 1)] + [d[-1]]
    for i in range(n - 1):
        if P[i][0] <= z <= P[i + 1][0]:
            h = P[i + 1][0] - P[i][0]; t = (z - P[i][0]) / h; return (1 + 2 * t) * (1 - t) ** 2 * P[i][1] + t * (1 - t) ** 2 * h * m[i] + t * t * (3 - 2 * t) * P[i + 1][1] + t * t * (t - 1) * h * m[i + 1]
def section(c, z):
    """Right half of the body at z, from the middle of the floor, round the side, to the middle of the roof."""
    L = c['L'] / 2; W = c['W'] / 2; e = min(1, (L - abs(z)) / .42); pl = 1 - c.get('plan', .16) * (1 - e) ** 2.2; w = W * pl; top = curve(c['top'], z); belt = min(curve(c['belt'], z), top - .012); sill = c['sill'] + .10 * (1 - e) ** 3; roof = W * c['roofw'] * (1 - .10 * (1 - min(1, (L - abs(z)) / 1.0)) ** 2)
    g = ss(0, .30, top - belt)                              # 0 on the bonnet, 1 through the cabin
    inx = w * (1 - g) * .86 + g * (w - (w - roof) * min(1, (top - belt) / c['gh'])); P = [(0, sill), (w * .80, sill), (w * .955, sill + .05), (w * .985, sill + .16), (w * 1.0, (sill + belt) * .53), (w * .992, belt - .10), (w * .965, belt - .012)]
    crown = .03 * g + .022 * (1 - g); P += [(w * (.965 - .06 * (1 - g)) - .012 * g, belt + .012 * (1 - g) * min(1, (top - belt) / .02))]
    for t in (.33, .66, .90): P.append(((w * .945) + (inx - w * .945) * t ** (1.0 if g > .5 else 1.0) + .018 * g * math.sin(pi * t), belt + (top - crown - belt) * (t if g > .5 else math.sin(t * pi / 2))))
    P += [(inx * .93, top - crown * .62), (inx * .62, top - crown * .22), (inx * .30, top - crown * .05), (0, top)]; return P
def body(c, nz):
    L = c['L'] / 2; zs = sorted(set([round(-L * math.cos(pi * i / nz), 4) for i in range(nz + 1)] + [round(z, 4) for z in lin(-L + .05, L - .05, nz)] + [p[0] for p in c['top'][1:-1]])); rows = []
    for z in zs:
        P = section(c, max(-L + .0005, min(L - .0005, z))); d = L - abs(z); f = c.get('nose', .10) if z < 0 else c.get('tail', .07); k = math.sqrt(max(0, 1 - max(0, 1 - d / f) ** 2)) if d < f else 1; k = max(k, .80); cy = curve(c['belt'], z) * .62
        full = [(x * k, cy + (y - cy) * k) for x, y in P]; rows.append([(x, y, z) for x, y in full] + [(-x, y, z) for x, y in full[-2:0:-1]])
    o = grid('body', rows, ['paint'], group='tmp', closed=True, caps=True, ang=32); PARTS.pop('tmp'); m = o.modifiers.new('s', 'SUBSURF'); m.levels = 1; m.render_levels = 1
    for z, r in ((c['wf'], c['wr'] + .045), (c['wb'], c['wr'] + .045)):
        bpy.ops.mesh.primitive_cylinder_add(vertices=48, radius=r, depth=3, location=V(0, c['wr'] + .01, z), rotation=(0, pi / 2, 0)); q = bpy.context.object; q.data.materials.append(mat('liner')); b = o.modifiers.new('b', 'BOOLEAN'); b.object = q; b.solver = 'EXACT'; q.hide_render = True; q.name = 'cutter'
    apply(o); [bpy.data.objects.remove(q) for q in list(bpy.data.objects) if q.name.startswith('cutter')]; return o
def apply(o):
    dg = bpy.context.evaluated_depsgraph_get(); me = bpy.data.meshes.new_from_object(o.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg); o.modifiers.clear(); o.data = me; smooth(me, 32)
def skin(target, outline, axis, name, off=.004, thick=0, n=2, both=False):
    """Lay a flat outline onto the bodywork. axis 'x': outline is (z, y) seen from the side; 'z-'/'z+': (x, y) front/back; 'y': (x, z) from above."""
    out = []
    for s in ((1, -1) if both else (1,)):
        bm = bmesh.new(); pt = {'x': lambda a, b: V(s * 3, b, a), 'z-': lambda a, b: V(s * a, b, -12), 'z+': lambda a, b: V(s * a, b, 12), 'y': lambda a, b: V(s * a, 6, b)}[axis]; dr = {'x': V(-s, 0, 0), 'z-': V(0, 0, 1), 'z+': V(0, 0, -1), 'y': V(0, -1, 0)}[axis]
        f = bm.faces.new([bm.verts.new(pt(a, b)) for a, b in outline]); bmesh.ops.triangulate(bm, faces=[f])
        small = name in ('head', 'tail', 'indL', 'indR', 'rev', 'trim')
        for _ in range(n + 3 * small): bmesh.ops.subdivide_edges(bm, edges=[e for e in bm.edges if e.calc_length() > (.035 if small else .09)], cuts=1, use_grid_fill=False); bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3])
        from mathutils.bvhtree import BVHTree
        T = TREE.setdefault(target.name, BVHTree.FromPolygons([v.co for v in target.data.vertices], [p.vertices for p in target.data.polygons])); dead = []; dep = {}
        for v in bm.verts:
            h, nn, i, d = T.ray_cast(v.co, dr); dep[v] = d
            if h is None: dead.append(v)
            else: v.co = h + (nn if nn.dot(dr) < 0 else -nn) * off
        ds = sorted(d for d in dep.values() if d is not None); md = ds[len(ds) // 4] if ds else 0; dead += [v for v, d in dep.items() if d is not None and d > md + (.45 if axis != 'x' else .6) and v not in dead and axis[0] == 'z' and name not in ('glass',)]
        bmesh.ops.delete(bm, geom=dead, context='VERTS'); bm.normal_update()
        for f in bm.faces:
            if f.normal.dot(dr) > 0: f.normal_flip()
        out.append(obj(name, bm, name.split('.')[0] if '.' in name else name, 'car', ang=40))
    return out
TREE = {}
def rr(x0, y0, x1, y1, r, n=5):
    o = []
    for cx, cy, a in ((x1 - r, y1 - r, 0), (x0 + r, y1 - r, 90), (x0 + r, y0 + r, 180), (x1 - r, y0 + r, 270)):
        for i in range(n + 1): t = math.radians(a + 90 * i / n); o.append((cx + r * math.cos(t), cy + r * math.sin(t)))
    return o
def rpoly(P, r=.04, seg=4):
    n = len(P); o = []
    for i in range(n):
        p = Vector(P[i]); a = Vector(P[i - 1]) - p; b = Vector(P[(i + 1) % n]) - p; q = min(r, a.length * .45, b.length * .45); a = a.normalized() * q; b = b.normalized() * q
        for k in range(seg + 1): t = k / seg; o.append(tuple((p + a) * (1 - t) ** 2 + p * 2 * t * (1 - t) + (p + b) * t * t))
    return o
WH = []
def wheel(x, z, r, w, lod, front, spokes=5, steel=False):
    s = 1 if x > 0 else -1; g = 'w%d' % len(WH); WH.append((g, x, r, z, front)); n = (40, 20, 12)[lod]; R = r * .665; rot = (0, s * 90, 0); at = (x, r, z)
    pr = [(R * .98, -w / 2), (r * .93, -w / 2), (r * .985, -w * .40), (r, -w * .22), (r, w * .22), (r * .985, w * .40), (r * .93, w / 2), (R * 1.01, w / 2 - .004), (R * .985, w / 2 - .012)]
    lathe('ty', pr, 'tyre', n, at, rot, g, cap=False); lathe('rm', [(R, w / 2 - .010), (R * .95, w / 2 - .012), (R * .90, w / 2 - .05), (.01, w / 2 - .075)], ['rim', 'liner'], n, at, rot, g, mf=lambda i: 0 if i < 1 else 1, cap=False)
    if lod == 2 or steel: lathe('cp', [(R * .93, w / 2 - .022), (R * .5, w / 2 - .010), (.01, w / 2 - .008)], 'rim', n, at, rot, g, cap=False); return
    lathe('hb', [(.055, w / 2 - .05), (.052, w / 2 - .012), (.030, w / 2 - .006), (.002, w / 2 - .006)], 'rim', 16, at, rot, g, cap=False)
    for k in range(spokes):
        a = 2 * pi * k / spokes; c, q = math.cos(a), math.sin(a); o = sweep('sp', [(c * t, q * t, w / 2 - z0) for t, z0 in ((.035, .016), (R * .55, .012), (R * .97, .016))], superell(.022, .010, 4, 8), ['rim'], g, up=(0, 0, 1), scale=lambda t: (1.25 - .35 * t, 1)); o.data.transform(Matrix.Translation(V(*at)) @ rotm(*rot))
def finish(name, lod):
    target = (15000, 4200, 1100)[lod]; ps = [o for k in list(PARTS) if k == 'car' or k in [w[0] for w in WH] for o in PARTS[k]]; big = [o for o in ps if tris(o) > 40 and not (lod < 2 and o.name[:2] == 'ty')]; tot = sum(tris(o) for o in big); small = sum(tris(o) for o in ps) - tot; q = max(.03, (target - small) / tot)
    if q < 1:
        for o in big: m = o.modifiers.new('d', 'DECIMATE'); m.ratio = q; m.use_collapse_triangulate = True; dg = bpy.context.evaluated_depsgraph_get(); me = bpy.data.meshes.new_from_object(o.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg); o.modifiers.clear(); o.data = me; smooth(me, (34, 50, 70)[lod])
    for g, x, y, z, fr in WH:
        o = join(g, g); u = o.data.uv_layers['UVMap'].data; u2 = o.data.uv_layers.new(name='UV2').data
        for i in range(len(u)): u[i].uv = (y, 1 - z); u2[i].uv = (x, 0 if fr else 1)
        PARTS.setdefault('all', []).append(o)
    WH.clear()
    for o in PARTS.pop('car'):
        u = o.data.uv_layers['UVMap'].data; u2 = o.data.uv_layers.new(name='UV2').data
        for i in range(len(u)): u[i].uv = (0, 1); u2[i].uv = (0, 1)
        PARTS.setdefault('all', []).append(o)
    for o in PARTS['all']:
        ca = o.data.color_attributes.new('Col', 'FLOAT_COLOR', 'CORNER'); names = [m.name for m in o.data.materials]
        for p in o.data.polygons:
            k = names[p.material_index]; c = COL[k]
            for l in p.loop_indices: ca.data[l].color = (*c, ID[k] / 16)
        o.data.color_attributes.active_color = ca
    o = join('all', f'{name}_{lod}'); o.data.materials.clear(); o.data.materials.append(mat('vehicle')); TREE.clear(); print('VEH', o.name, tris(o)); return o
def lights(c, b, lod):
    L = c['L'] / 2; H = c['lamps']
    skin(b, rpoly(H['head'], .03), 'z-', 'head', .008, both=True); skin(b, rpoly(H['tail'], .03), 'z+', 'tail', .008, both=True)
    for s, k in ((1, 'indR'), (-1, 'indL')):
        for ax, P in (('z-', H['indF']), ('z+', H['indB'])): skin(b, [(s * x, y) for x, y in rpoly(P, .012)], ax, k, .013)
    skin(b, rpoly(H['rev'], .012), 'z+', 'rev', .013, both=True)
    for ax, k, y in (('z-', 'plateF', c['plF']), ('z+', 'plateR', c['plR'])): skin(b, rr(-.26, y - .056, .26, y + .056, .008, 2), ax, k, .014, n=1)
def car(name, c, lod):
    b = body(c, (30, 18, 10)[lod]); PARTS.setdefault('car', []).append(b); L = c['L'] / 2; W = c['W'] / 2; wr = c['wr']
    for z, fr in ((c['wf'], True), (c['wb'], False)):
        for s in (-1, 1): wheel(s * (W - .115), z, wr, .205, lod, fr, c.get('spokes', 5), c.get('steel', False))
    for P in c['win']: skin(b, rpoly(P, .045), 'x', 'glass', .008, both=True, n=3 if lod < 2 else 2)
    skin(b, rpoly(c['ws'], .06), 'z-', 'glass', .008, n=4 if lod < 2 else 3)
    if c.get('rw'): skin(b, rpoly(c['rw'], .06), 'z+', 'glass', .008, n=4 if lod < 2 else 3)
    lights(c, b, lod)
    for P in c['grille']: skin(b, rpoly(P, .03), 'z-', 'trim', .009)
    for P in c.get('rtrim', []): skin(b, rpoly(P, .03), 'z+', 'trim', .009)
    skin(b, [(c['wf'] + wr + .06, c['sill'] + .01), (c['wb'] - wr - .06, c['sill'] + .01), (c['wb'] - wr - .06, c['sill'] + .085), (c['wf'] + wr + .06, c['sill'] + .085)], 'x', 'trim', .005, both=True)
    y = curve(c['belt'], c['mz']) + .055
    for s in (-1, 1):
        rbox('mir', (.18, .115, .085), .035, (s * (W + .075), y, c['mz']), 'paint', None, (3, 2, 1)[lod], 'car'); rbox('mirg', (.150, .088, .004), .001, (s * (W + .078), y, c['mz'] + .043), 'glass', None, 1, 'car')
        if lod < 2: rbox('mira', (.10, .03, .05), .01, (s * (W - .005), y - .05, c['mz']), 'trim', None, 1, 'car')
    if lod < 2:
        for z in c['doors']: 
            for s in (-1, 1):
                P = [(z + dz, y) for dz, y in ((0, c['sill'] + .10), (0, (c['sill'] + c['by']) * .5), (0, c['by'] - .01))]; w = .004; skin(b, [(z - w, P[0][1]), (z + w, P[0][1]), (z + w, P[-1][1]), (z - w, P[-1][1])], 'x', 'liner', .0025, both=False, n=4) if s > 0 else [o.data.transform(Matrix.Diagonal((-1, 1, 1, 1))) or o.data.flip_normals() for o in skin(b, [(z - w, P[0][1]), (z + w, P[0][1]), (z + w, P[-1][1]), (z - w, P[-1][1])], 'x', 'liner', .0025, n=4)]
        for z in c['handles']: skin(b, rr(z - .085, c['by'] - .135, z + .085, c['by'] - .108, .012, 3), 'x', 'paint', .022, both=True, n=1)
        for z0 in (c['wsz'],): skin(b, [(-W * .72, z0 - .012), (W * .72, z0 - .012), (W * .72, z0 + .02), (-W * .72, z0 + .02)], 'y', 'trim', .004)
    rbox('under', (W * 1.7, .10, c['L'] * .86), .03, (0, c['sill'] + .05, 0), 'liner', None, 1, 'car'); return finish(name, lod)
hatch = dict(L=4.08, W=1.76, sill=.20, wr=.315, wf=-1.28, wb=1.27, roofw=.66, gh=.50, by=.93, mz=-.60, wsz=-1.03, spokes=5,
    top=[(-2.04, .66), (-1.95, .735), (-1.60, .855), (-1.05, .965), (-.62, 1.215), (-.22, 1.405), (.15, 1.465), (.75, 1.455), (1.35, 1.385), (1.62, 1.27), (1.92, .95), (2.00, .86), (2.04, .74)], belt=[(-2.04, .60), (-1.9, .70), (-1.05, .885), (0, .925), (1.2, .965), (1.75, .95), (2.04, .72)],
    win=[[(-.86, .955), (-.46, 1.215), (-.17, 1.335), (.13, 1.36), (.13, .955)], [(.19, .955), (.19, 1.36), (.80, 1.345), (1.04, 1.28), (1.10, .985)], [(1.17, .995), (1.13, 1.265), (1.32, 1.215), (1.45, 1.02)]], ws=[(-.655, .985), (.655, .985), (.50, 1.385), (-.50, 1.385)], rw=[(-.56, 1.02), (.56, 1.02), (.47, 1.33), (-.47, 1.33)],
    lamps=dict(head=[(.40, .615), (.84, .665), (.82, .765), (.50, .700)], tail=[(.60, .73), (.86, .74), (.86, .95), (.66, .93)], indF=[(.62, .655), (.80, .675), (.80, .700), (.62, .682)], indB=[(.63, .84), (.85, .845), (.85, .885), (.645, .88)], rev=[(.63, .75), (.72, .752), (.72, .785), (.635, .782)]), plF=.42, plR=.62, grille=[[(-.62, .27), (.62, .27), (.52, .47), (-.52, .47)], [(-.34, .60), (.34, .60), (.36, .665), (-.36, .665)]], rtrim=[[(-.68, .25), (.68, .25), (.62, .40), (-.62, .40)]], doors=(-.90, .16, 1.13), handles=(.01, .98))
saloon = dict(hatch, L=4.62, W=1.80, wr=.325, wf=-1.42, wb=1.36, gh=.46, mz=-.66, wsz=-1.13, spokes=10, by=.92,
    top=[(-2.31, .64), (-2.2, .72), (-1.8, .845), (-1.15, .945), (-.70, 1.19), (-.28, 1.38), (.12, 1.435), (.62, 1.42), (1.10, 1.30), (1.55, 1.075), (1.72, 1.03), (2.18, 1.005), (2.27, .93), (2.31, .74)], belt=[(-2.31, .58), (-2.1, .70), (-1.15, .875), (0, .915), (1.3, .955), (2.0, .95), (2.31, .72)],
    win=[[(-.94, .945), (-.52, 1.20), (-.22, 1.315), (.10, 1.335), (.10, .945)], [(.16, .945), (.16, 1.335), (.60, 1.32), (.98, 1.205), (1.12, 1.10), (1.12, .98)]], rw=[(-.60, 1.085), (.60, 1.085), (.47, 1.345), (-.47, 1.345)],
    lamps=dict(head=[(.42, .60), (.86, .655), (.85, .745), (.50, .69)], tail=[(.48, .78), (.88, .77), (.88, .90), (.50, .90)], indF=[(.63, .64), (.82, .665), (.82, .688), (.63, .668)], indB=[(.67, .785), (.87, .78), (.87, .825), (.67, .83)], rev=[(.50, .79), (.64, .787), (.64, .825), (.50, .828)]), plF=.42, plR=.66, doors=(-1.0, .13, 1.06), handles=(-.02, .92))
suv = dict(hatch, L=4.42, W=1.84, sill=.27, wr=.355, wf=-1.33, wb=1.33, gh=.56, by=1.06, mz=-.64, wsz=-1.08, roofw=.70, spokes=5,
    top=[(-2.21, .78), (-2.13, .90), (-1.75, 1.00), (-1.10, 1.085), (-.68, 1.36), (-.28, 1.565), (.10, 1.635), (.85, 1.63), (1.60, 1.565), (1.82, 1.45), (2.08, 1.10), (2.17, .98), (2.21, .82)], belt=[(-2.21, .72), (-2.0, .86), (-1.1, 1.01), (0, 1.05), (1.3, 1.09), (1.9, 1.07), (2.21, .82)],
    win=[[(-.90, 1.085), (-.52, 1.365), (-.22, 1.495), (.12, 1.525), (.12, 1.085)], [(.18, 1.085), (.18, 1.525), (.92, 1.51), (1.10, 1.46), (1.15, 1.105)], [(1.22, 1.115), (1.18, 1.455), (1.50, 1.42), (1.68, 1.14)]], ws=[(-.68, 1.105), (.68, 1.105), (.54, 1.55), (-.54, 1.55)], rw=[(-.60, 1.16), (.60, 1.16), (.51, 1.50), (-.51, 1.50)],
    lamps=dict(head=[(.42, .77), (.88, .80), (.87, .895), (.50, .845)], tail=[(.62, .86), (.90, .86), (.90, 1.07), (.70, 1.05)], indF=[(.64, .795), (.84, .812), (.84, .838), (.64, .822)], indB=[(.67, .97), (.89, .975), (.89, 1.015), (.685, 1.01)], rev=[(.65, .875), (.75, .877), (.75, .912), (.655, .91)]), plF=.52, plR=.76, grille=[[(-.70, .34), (.70, .34), (.60, .58), (-.60, .58)], [(-.36, .70), (.36, .70), (.38, .83), (-.38, .83)]], rtrim=[[(-.76, .32), (.76, .32), (.70, .52), (-.70, .52)]], doors=(-.96, .15, 1.18), handles=(0, 1.0))
van = dict(hatch, L=5.30, W=1.98, sill=.27, wr=.345, wf=-1.65, wb=1.55, gh=1.05, by=1.16, mz=-1.24, wsz=-1.80, roofw=.82, plan=.10, nose=.09, tail=.03, steel=True,
    top=[(-2.65, .84), (-2.58, .98), (-2.30, 1.10), (-1.85, 1.24), (-1.42, 1.72), (-1.05, 2.08), (-.72, 2.22), (-.2, 2.27), (2.45, 2.27), (2.61, 2.22), (2.65, 2.10)], belt=[(-2.65, .78), (-2.4, .96), (-1.85, 1.10), (-1.2, 1.15), (2.65, 1.16)],
    win=[[(-1.62, 1.19), (-1.27, 1.62), (-1.10, 1.76), (-.62, 1.78), (-.62, 1.19)]], ws=[(-.80, 1.27), (.80, 1.27), (.70, 2.05), (-.70, 2.05)], rw=None,
    lamps=dict(head=[(.55, .82), (.93, .86), (.92, 1.04), (.62, .98)], tail=[(.83, .95), (.93, .95), (.93, 1.42), (.83, 1.42)], indF=[(.74, .99), (.90, 1.015), (.90, 1.045), (.74, 1.02)], indB=[(.835, 1.20), (.925, 1.20), (.925, 1.28), (.835, 1.28)], rev=[(.835, .97), (.925, .97), (.925, 1.05), (.835, 1.05)]), plF=.50, plR=.62, grille=[[(-.74, .34), (.74, .34), (.66, .62), (-.66, .62)], [(-.46, .74), (.46, .74), (.50, .90), (-.50, .90)]], rtrim=[[(-.90, .30), (.90, .30), (.90, .47), (-.90, .47)], [(-.005, .62), (.005, .62), (.005, 2.1), (-.005, 2.1)]], doors=(-1.72, -.52, .62), handles=(-.68, .48))
def bigbox(name, L, W, H, lod, parts):
    """Slab-sided body with rounded corners, used for the bus and the lorry."""
    y0, z0, z1, r, m = parts; b = rbox('bx', (W, H - y0, z1 - z0), r, (0, (H + y0) / 2, (z0 + z1) / 2), m, None, (5, 3, 2)[lod], 'car', div=0); return b
def bus(lod):
    L, W, H = 10.8, 2.50, 3.02; b = bigbox('bus', L, W, H, lod, (.32, -5.4, 5.4, .14, 'paint')); wr = .48
    for z, fr in ((-2.72, True), (3.05, False)):
        for s in (-1, 1): wheel(s * 1.135, z, wr, .28, lod, fr, 8, True); lathe('arch', [(wr + .07, 0), (.01, .001)], 'liner', (32, 20, 12)[lod], (s * 1.2535, wr, z), (0, s * 90, 0), 'car', cap=False)
    zz = [-4.55, -3.35, -2.05, -.75, .55, 1.85, 3.15, 4.30, 5.20]
    for a, q in zip(zz, zz[1:]): skin(b, rr(a + .03, 1.30, q - .03, 2.42, .06), 'x', 'glass', .004, both=True, n=1)
    skin(b, rr(-5.22, .55, -4.62, 2.55, .06), 'x', 'glass', .004, n=1)                       # off side, driver's window
    for q in (-5.20, -4.62): [o.data.transform(Matrix.Diagonal((-1, 1, 1, 1))) or o.data.flip_normals() for o in skin(b, rr(q + .03, .42, q + .56, 2.45, .05), 'x', 'glass', .004, n=1)]   # doors on the near side (left)
    skin(b, rr(-1.12, 1.02, 1.12, 2.46, .12), 'z-', 'glass', .006, n=2); skin(b, rr(-1.0, 2.56, 1.0, 2.88, .05), 'z-', 'liner', .006, n=1); skin(b, rr(-.98, 1.55, .98, 2.45, .10), 'z+', 'glass', .006, n=1); skin(b, rr(-1.15, .36, 1.15, .62, .04), 'z-', 'trim', .005, n=1); skin(b, rr(-1.15, .36, 1.15, .62, .04), 'z+', 'trim', .005, n=1)
    lights(dict(L=L, lamps=dict(head=rr(.72, .70, 1.08, .88, .05), tail=rr(.95, .95, 1.12, 1.22, .03), indF=rr(.92, .90, 1.08, .97, .02), indB=rr(.95, 1.25, 1.12, 1.40, .03), rev=rr(.95, .80, 1.12, .92, .02)), plF=.48, plR=.78), b, lod)
    for s in (-1, 1): rbox('bm', (.05, .36, .20), .02, (s * 1.43, 2.08, -5.52), 'trim', None, 2, 'car'); sweep('ba', catmull([(s * 1.18, 2.72, -5.36), (s * 1.38, 2.62, -5.55), (s * 1.43, 2.24, -5.55)], 4), superell(.018, .018, 2, 8), ['trim'], 'car', up=(0, 0, 1))
    return finish('bus', lod)
def lorry(lod):
    L, W = 7.6, 2.45; b = rbox('cab', (2.34, 2.02, 1.72), .13, (0, 1.63, -2.90), 'paint', None, (5, 3, 2)[lod], 'car', fn=lambda v: Vector((v.x, v.y, v.z + (.20 * ss(-.05, 1.0, v.y) if v.z < 0 else 0)))); rbox('crate', (W, 2.45, 5.35), .02, (0, 2.27, 1.12), 'box', None, 1, 'car')
    rbox('chas', (.95, .24, 7.2), .02, (0, .80, 0), 'trim', None, 1, 'car'); rbox('bump', (2.36, .34, .30), .06, (0, .55, -3.66), 'trim', None, 2, 'car'); wr = .47; back = rbox('back', (2.36, .16, .10), .02, (0, .74, 3.76), 'trim', None, 1, 'car')
    for z, fr in ((-2.75, True), (1.95, False)):
        for s in (-1, 1): wheel(s * 1.06, z, wr, .27, lod, fr, 8, True); fr and lathe('arch', [(wr + .08, 0), (.01, .001)], 'liner', (32, 20, 12)[lod], (s * 1.1735, wr + .02, z), (0, s * 90, 0), 'car', cap=False)
    for s in (-1, 1): rbox('guard', (.03, .30, 2.6), .01, (s * 1.18, .72, -.25), 'metal', None, 1, 'car'); rbox('lm', (.10, .42, .20), .03, (s * 1.33, 2.02, -3.62), 'trim', None, 2, 'car')
    skin(b, rr(-3.58, 1.62, -2.35, 2.36, .08), 'x', 'glass', .005, both=True, n=1); skin(b, rr(-1.02, 1.60, 1.02, 2.38, .10), 'z-', 'glass', .006, n=2); skin(b, rr(-.72, .86, .72, 1.36, .05), 'z-', 'trim', .006, n=1); TREE.clear()
    H = dict(head=rr(.80, .74, 1.10, .90, .04), indF=rr(.96, .92, 1.10, .99, .02)); skin(b, H['head'], 'z-', 'head', .006, both=True)
    for s, k in ((1, 'indR'), (-1, 'indL')): skin(b, [(s * x, y) for x, y in H['indF']], 'z-', k, .008); skin(back, [(s * x, y) for x, y in rr(.98, .69, 1.12, .79, .01)], 'z+', k, .006)
    skin(back, rr(.62, .69, .92, .79, .01), 'z+', 'tail', .006, both=True); skin(back, rr(.48, .69, .58, .79, .01), 'z+', 'rev', .006, both=True); skin(back, rr(-.26, .685, .26, .795, .005), 'z+', 'plateR', .008, n=1); quad('pf', .52, .112, (0, .55, -3.815), (0, 180, 0), 'plateF', group='car'); return finish('lorry', lod)
for lod in (0, 1, 2):
    for n, c in (('hatchback', hatch), ('saloon', saloon), ('suv', suv), ('van', van)): car(n, c, lod)
    bus(lod); lorry(lod)
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, 'vehicles.glb'), export_format='GLB', export_materials='EXPORT', export_image_format='NONE', export_yup=True, export_vertex_color='ACTIVE', export_all_vertex_colors=True, export_tangents=False)
print('DONE')
