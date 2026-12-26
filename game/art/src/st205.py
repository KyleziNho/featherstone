"""The learner's car from outside, cut down from "Toyota Celica ST205 GT4" by Rtag63 (see vendor/CREDITS.md: origin unconfirmed, private use only, take it out before
sharing the project). Writes celica_out.glb (three detail levels in the format of vehicles.py) and celica_shell.glb (what the driver sees: bonnet, mirror housings, wing).
Run: Blender -b --factory-startup -P st205.py -- <out_dir> <folder with scene.gltf>"""
import sys, os; HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
SRC = open(os.path.join(HERE, 'vehicles.py')).read(); exec(compile(SRC[:SRC.index('for lod in (0, 1, 2):')], 'vehicles.py', 'exec'))
bpy.ops.import_scene.gltf(filepath=os.path.join(sys.argv[sys.argv.index('--') + 2], 'scene.gltf'))
K = 100.1096; RAW = []; DROP = .020                        # 4.42 m long; the body then stands 1.302 m high (real car 1.305)
for o in [o for o in bpy.data.objects if o.type == 'MESH']:
    me = o.data.copy(); me.transform(Matrix.Rotation(pi, 4, 'Z') @ Matrix.Scale(K, 4) @ o.matrix_world); RAW.append((o.name.replace('toy_celicast205_94_', ''), o.data.materials[0].name.split('.')[0], me))
for o in list(bpy.data.objects): bpy.data.objects.remove(o)
INSIDE = ('cockpit_interior', 'cockpit_steering', 'cockpit_tach', 'cockpit_speed', 'cockpit_boost', 'cockpit_fuel', 'cockpit_seat', 'interior_pedal')
def ctr(me): P = [G(v.co) for v in me.vertices]; return [(min(p[i] for p in P) + max(p[i] for p in P)) / 2 for i in range(3)]
def new(name, me, mats, grp, weld=.0003, ang=38):
    """Clean copy: welded, no stray faces, normals kept as built (they all face outwards in the source)."""
    me = me.copy(); me.materials.clear()
    for l in list(me.uv_layers): me.uv_layers.remove(l)
    for a in list(me.color_attributes): me.color_attributes.remove(a)
    if me.has_custom_normals: me.free_normals_split() if hasattr(me, 'free_normals_split') else None
    for a in ('custom_normal', 'sharp_edge', 'sharp_face'):
        if a in me.attributes: me.attributes.remove(me.attributes[a])
    bm = bmesh.new(); bm.from_mesh(me); bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=weld); bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=.0001)
    for f in bm.faces: f.material_index = 0
    bm.to_mesh(me); bm.free(); return obj(name, me, mats, grp, ang=ang)
def thin(o, q, ang=38):
    if q >= 1 or tris(o) < 12: return o
    m = o.modifiers.new('d', 'DECIMATE'); m.ratio = q; m.use_collapse_triangulate = True; dg = bpy.context.evaluated_depsgraph_get(); me = bpy.data.meshes.new_from_object(o.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg); o.modifiers.clear(); o.data = me; smooth(me, ang); return o
def part(n, m, me):
    """Which light, trim or paint a piece of the source is; None leaves it out."""
    if n.startswith(INSIDE) or n.startswith(('RIM', 'TYRE', 'SUPRA_DISC')) or 'caliper' in n: return None
    if n.startswith(('headlight', 'taillight', 'signal_light', 'fog_lamp')) or m in ('defrost_lines', 'weatherstrip', 'reflector', 'textured_reflector', 'lights_glass') and not n.startswith('lod0_trunk_lights'): return None
    if m in ('body', 'body_2'): return 'paint'
    if m == 'detail_glass_amber': return 'amber'
    if m == 'detail_glass_red' or n.startswith('lod0_trunk_lights') : return 'tail'
    if m == 'detail_glass_clear': return 'rev' if n.startswith('lod0_glass') else None
    if n.startswith(('lod0_glassLHL', 'lod0_glassRHL')) or n.startswith('lod0_bumperFa_glass'): return 'head'
    if m in ('window', 'black_glass', 'glass'): return 'glass'
    if m in ('emblem_chrome', 'chrome', 'exhaust_pipe') or m.startswith('mirror'): return 'metal'
    if m in ('bottom', 'undercarriage'): return 'liner'
    return 'trim'
down = Matrix.Translation(V(0, -DROP, 0))
REG = 'CE11 ICA'                                           # made up: the letter I is never issued in this place
def plate(b, ax, k, y, lod):
    """A flat plate standing just clear of the bodywork, with the letters on it."""
    from mathutils.bvhtree import BVHTree
    T = BVHTree.FromPolygons([v.co for v in b.data.vertices], [f.vertices for f in b.data.polygons]); s = 1 if ax == 'z+' else -1; hit = [G(h).z * s for x in (-.25, -.12, 0, .12, .25) for d in (-.05, 0, .05) for h in [T.ray_cast(V(x, y + d, s * 12), V(0, 0, -s))[0]] if h is not None]; z = s * (max(hit) + .006); turn = 0 if s > 0 else 180
    print('PLATE', k, round(z, 3), len(hit)); quad('pl', .52, .111, (0, y, z), (0, turn, 0), k, group='car')
    if lod: return
    c = bpy.data.curves.new('t', 'FONT'); c.body = REG; c.size = .105; c.offset = .0022; c.resolution_u = 4; c.align_x = 'CENTER'; c.align_y = 'CENTER'; o = bpy.data.objects.new('t', c); bpy.context.scene.collection.objects.link(o); bpy.context.view_layer.update(); me = bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get())); bpy.data.objects.remove(o); me.materials.clear()
    w = max(v.co.x for v in me.vertices); h = max(v.co.y for v in me.vertices)
    for v in me.vertices: v.co = V(v.co.x * .235 / w, v.co.y * .039 / h, 0)
    me.update(); q = obj('reg', me, 'trim', 'car', (0, y, z + s * .002), (0, turn, 0))
    if sum(G(f.normal).z * f.area for f in q.data.polygons) * s < 0: q.data.flip_normals()
def outside(lod):
    tot = {}
    for n, m, me in RAW:
        k = part(n, m, me)
        if k is None or lod == 2 and (k == 'metal' or k == 'trim' and len(me.polygons) < 1300 and 'plastic2' not in n and 'black' not in m) or lod == 1 and n.startswith(('lod0_trunk_emblem', 'lod0_bumperFa_rubber')): continue
        if k == 'amber':
            bm = bmesh.new(); bm.from_mesh(me)
            for s, q in ((1, 'indR'), (-1, 'indL')):
                b2 = bm.copy(); bmesh.ops.delete(b2, geom=[f for f in b2.faces if G(f.calc_center_median()).x * s < 0], context='FACES')
                if b2.faces: t = bpy.data.meshes.new('a'); b2.to_mesh(t); tot.setdefault(q, []).append(t)
                b2.free()
            bm.free()
        else: tot.setdefault('emblem' if m == 'emblem_chrome' else 'post' if k == 'trim' and 'winga_plastic2' in n else k, []).append(me)
    BUD = {'paint': (13500, 4200, 1150), 'glass': (900, 350, 120), 'trim': (3300, 1100, 260), 'metal': (300, 120, 40), 'emblem': (2600, 160, 0), 'post': (900, 700, 150), 'liner': (700, 250, 60), 'tail': (640, 200, 60), 'indL': (420, 120, 24), 'indR': (420, 120, 24), 'head': (900, 300, 60), 'rev': (56, 40, 16)}
    for k, L in tot.items():
        for i, me in enumerate(L):
            o = new(k, me, {'emblem': 'metal', 'post': 'trim'}.get(k, k), 'car', (.0003, .0008, .002)[lod], (38, 45, 60)[lod]); o.data.transform(down)
        os_ = PARTS['car'][-len(L):]; bpy.ops.object.select_all(action='DESELECT'); [o.select_set(True) for o in os_]; bpy.context.view_layer.objects.active = os_[0]; len(os_) > 1 and bpy.ops.object.join(); PARTS['car'][-len(L):] = [os_[0]]; o = os_[0]
        if lod: bm = bmesh.new(); bm.from_mesh(o.data); bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=(0, .003, .006)[lod]); bm.to_mesh(o.data); bm.free()
        thin(o, BUD[k][lod] / max(1, tris(o)), (38, 45, 60)[lod])
        for v in o.data.vertices: v.co.z = max(v.co.z, .12)          # thinning can throw a stray corner below the road
    for sx in ('L', 'R'):
        for e in ('F', 'R'):
            code = sx + e; T = next(me for n, m, me in RAW if n.startswith('TYRE_' + code)); c = ctr(T); r = max(G(v.co).y for v in T.vertices) - c[1]; lift = Matrix.Translation(V(0, r - c[1], 0))
            if lod == 2: wheel(c[0], c[2], r, .22, 2, e == 'F'); continue
            g = 'w%d' % len(WH); WH.append((g, c[0], r, c[2], e == 'F'))
            for n, m, me in RAW:
                k = 'tyre' if n.startswith('TYRE_' + code) else 'rim' if n.startswith('RIM_' + code) else 'metal' if n.startswith('SUPRA_DISC_' + code) else None
                if k is None or (k == 'metal' and lod): continue
                o = new(k[:2], me, 'rim' if k == 'metal' else k, g, .0003); o.data.transform(lift); thin(o, {'tyre': (520, 160, 60), 'rim': (1500, 320, 70), 'metal': (120, 0, 0)}[k][lod] / tris(o), 40)
    b = max((o for o in PARTS['car'] if o.data.materials[0].name == 'paint'), key=tris)
    for ax, k, y in (('z-', 'plateF', .468), ('z+', 'plateR', .752)): plate(b, ax, k, y, lod)
    o = finish('celica', lod); P = [G(v.co) for v in o.data.vertices]; print('OUT', lod, tris(o), [(round(min(p[i] for p in P), 3), round(max(p[i] for p in P), 3)) for i in range(3)])
FIN = SRC[SRC.index('def finish('):SRC.index('def lights(')].split('\n'); a = next(i for i, l in enumerate(FIN) if 'for g, x, y, z, fr in WH' in l); exec('\n'.join([FIN[0]] + FIN[a:]))      # same joining and colouring, no second thinning
for lod in (0, 1, 2): outside(lod)
def export(name, objs, vc):
    bpy.ops.object.select_all(action='DESELECT'); [o.select_set(True) for o in objs]
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name), export_format='GLB', use_selection=True, export_materials='EXPORT', export_image_format='NONE', export_yup=True, export_tangents=False, **(dict(export_vertex_color='ACTIVE', export_all_vertex_colors=True) if vc else {}))
export('celica_out.glb', [o for o in bpy.data.objects if o.name.startswith('celica_')], True)

# ---------------------------------------------------------------- what the driver sees, in the cockpit's own materials
CM = {'paint': 'paint', 'trim': 'black', 'metal': 'black', 'liner': 'black', 'glass': 'gloss', 'indL': 'lamp', 'indR': 'lamp', 'amber': 'lamp'}
def clip(o, keep):
    bm = bmesh.new(); bm.from_mesh(o.data); bmesh.ops.delete(bm, geom=[f for f in bm.faces if not keep(G(f.calc_center_median()))], context='FACES'); bm.to_mesh(o.data); bm.free(); return o
PARTS_ = 0
def take(pre, grp, budget, keep=None, mats=None):
    for n, m, me in RAW:
        k = part(n, m, me)
        if not n.startswith(pre) or k not in CM or (mats and m not in mats): continue
        o = new(k, me, CM[k], grp); o.data.transform(down)
        if keep: clip(o, keep)
        if tris(o) == 0: PARTS[grp].remove(o); bpy.data.objects.remove(o)
        else: o['q'] = 1
    L = PARTS[grp]; t = sum(tris(o) for o in L)
    for o in L: thin(o, budget / t)
E_ = (.37, 1.085, .10)
def seen(p): return p.z < -1.02 and p.y > .60                  # behind this the dashboard hides it
take('cockpit_hooda', 'hood', 4200, seen); take('lod0_body_body', 'wings', 1300, lambda p: -2.05 < p.z < -1.02 and p.y > .66)
take('lod0_winga', 'wing', 1500)
def frame(me):
    P = [G(v.co) for v in me.vertices]; n = sum((G(f.normal) * f.area for f in me.polygons), Vector()); n.normalize(); n = n if n.z > 0 else -n; c = Vector(ctr(me)); x = Vector((0, 1, 0)).cross(n).normalized(); y = n.cross(x); w = [(p - c).dot(x) for p in P]; h = [(p - c).dot(y) for p in P]; c = c + x * (max(w) + min(w)) / 2 + y * (max(h) + min(h)) / 2; return c, x, y, n, max(w) - min(w), max(h) - min(h)
for side, pre, gl, pos, view in ((1, 'cockpit_mirrorR', 'mirrorRight', (.925, .880, -.575), (.104, -.012, .99)), (-1, 'cockpit_mirrorL', 'mirrorLeft', (-.925, .880, -.560), (-.057, -.012, .99))):
    ms = [(n, m, me) for n, m, me in RAW if n.startswith('cockpit_mirror') and m == gl]; me = ms[0][2]; c, x, y, n, w, h = frame(me); on_side = c.x * side > 0; print('GLASS', gl, [round(q, 3) for q in c], 'normal', [round(q, 3) for q in n], round(w, 3), round(h, 3), on_side)
    if not on_side: pre = pre[:-1] + ('L' if side > 0 else 'R'); me = [me for nn, m, me in RAW if nn.startswith(pre) and m.startswith('mirror')][0]; c, x, y, n, w, h = frame(me)
    N = ((Vector(E_) - Vector(pos)).normalized() + Vector(view).normalized()).normalized(); X = Vector((0, 1, 0)).cross(N).normalized(); Y = N.cross(X); s = (.180 / w, .107 / h); print('SCALE', s)      # N: square to the glass when it is set for the eye point
    grp = 'mh%d' % side; take(pre, grp, 700, mats=('body', 'frame'))
    for o in PARTS[grp]:
        for v in o.data.vertices:
            d = G(v.co) + Vector((0, DROP, 0)) - c; q = Vector(pos) + X * d.dot(x) * s[0] + Y * d.dot(y) * s[1] + N * (d.dot(n) + .0075) * s[0]; v.co = V(*q)
        o.data.update()
# our own side as the door mirrors see it: doors with handles, side windows, rear wings and the end of the bumper, both sides
side = lambda p: p.z > -.42 and p.y > .22
take('lod0_body_body', 'flank', 6500, side); take('lod0_body_frame', 'flank2', 500, side); take('lod0_body_rubber', 'flank3', 700, side); take('lod0_bumperRa_body', 'flank4', 260, side); take(('cockpit_glassLF', 'cockpit_glassRF', 'lod0_glassLR', 'lod0_glassRR'), 'flank5', 460); take('lod0_body_detail_glass_amber', 'flank6', 200)
for k, gs in (('Flank', ('flank', 'flank2', 'flank3', 'flank4', 'flank5', 'flank6')), ('Hood', ('hood', 'wings')), ('RearWing', ('wing',)), ('MirrorHousings', ('mh1', 'mh-1'))):
    PARTS[k] = [o for g in gs for o in PARTS.pop(g)]; o = join(k, k); print('SHELL', k, tris(o), [m.name for m in o.data.materials])
export('celica_shell.glb', [bpy.data.objects[k] for k in ('Hood', 'RearWing', 'MirrorHousings', 'Flank')], False); print('DONE')
