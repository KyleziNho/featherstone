"""Small modelling kit for Blender. Every coordinate is given in GAME axes: x right, y up, z back (car faces -z), metres."""
import bpy, bmesh, math
from mathutils import Vector, Matrix, Euler
C = Matrix(((1, 0, 0), (0, 0, -1), (0, 1, 0)))          # game -> Blender
def V(x, y, z): return Vector((x, -z, y))
def G(v): return Vector((v.x, v.z, -v.y))
def rotm(rx=0, ry=0, rz=0):                              # degrees, applied x, then y, then z in game axes; returns Blender 4x4
    m = Euler((math.radians(rx), math.radians(ry), math.radians(rz)), 'XYZ').to_matrix(); return (C @ m @ C.transposed()).to_4x4()
PARTS = {}
def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True); PARTS.clear()
def mat(name):
    return bpy.data.materials.get(name) or bpy.data.materials.new(name)
def smooth(me, ang=38):
    for p in me.polygons: p.use_smooth = True
    me.set_sharp_from_angle(angle=math.radians(ang))
def boxuv(me, m=None):
    """UVMap in metres, projected along the main axis of each face."""
    uv = (me.uv_layers.get('UVMap') or me.uv_layers.new(name='UVMap')).data; vs = me.vertices
    for p in me.polygons:
        n = p.normal; a = max(range(3), key=lambda i: abs(n[i])); i, j = [(1, 2), (0, 2), (0, 1)][a]
        for l in p.loop_indices: c = vs[me.loops[l].vertex_index].co; uv[l].uv = (c[i], c[j])
def obj(name, bm_or_me, mats, group='static', loc=None, rot=None, ang=38, uv=True):
    if isinstance(bm_or_me, bmesh.types.BMesh): me = bpy.data.meshes.new(name); bm_or_me.to_mesh(me); bm_or_me.free()
    else: me = bm_or_me
    for m in ([mats] if isinstance(mats, str) else mats):
        if not me.materials.get(m): me.materials.append(mat(m))
    me.update(); smooth(me, ang)
    if uv: boxuv(me)
    o = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(o)
    M = Matrix.Identity(4)
    if rot: M = rotm(*rot)
    if loc: M = Matrix.Translation(V(*loc)) @ M
    me.transform(M); PARTS.setdefault(group, []).append(o); return o
def face_to(bm, target, away=False):
    bm.normal_update(); s = 0
    for f in bm.faces: s += f.normal.dot(V(*target) - f.calc_center_median()) * f.calc_area()
    if (s < 0) != away: bmesh.ops.reverse_faces(bm, faces=bm.faces)
def grid(name, rows, mats, to=None, away=None, group='static', mf=None, closed=False, caps=False, ang=38, loc=None, rot=None, keepuv=False):
    """rows: list of equal-length lists of game-space tuples. mf(i, j, centre) -> material index."""
    bm = bmesh.new(); vs = [[bm.verts.new(V(*p)) for p in r] for r in rows]; n = len(rows[0]); L = bm.loops.layers.uv.new('UVMap') if keepuv else None
    for i in range(len(rows) - 1):
        for j in range(n if closed else n - 1):
            k = (j + 1) % n; q = [vs[i][j], vs[i][k], vs[i + 1][k], vs[i + 1][j]]
            if len({tuple(round(c, 6) for c in v.co) for v in q}) < 3: continue
            try: f = bm.faces.new(q)
            except ValueError: continue
            if L:
                for l, (a, b) in zip(f.loops, [(i, j), (i, j + 1), (i + 1, j + 1), (i + 1, j)]): l[L].uv = (b / (n if closed else n - 1), 1 - a / (len(rows) - 1))
            if mf: f.material_index = mf(i, j, G(f.calc_center_median()))
    if caps:
        for r in (vs[0], vs[-1]):
            try: bm.faces.new(r)
            except ValueError: pass
    if closed and caps: bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    elif to: face_to(bm, to)
    elif away: face_to(bm, away, True)
    return obj(name, bm, mats, group, loc, rot, ang, uv=not keepuv)
def bevel(bm, w, seg=3, ang=30):
    bm.normal_update(); e = [x for x in bm.edges if len(x.link_faces) == 2 and x.calc_face_angle(0) > math.radians(ang)]
    if w > 0 and e: bmesh.ops.bevel(bm, geom=e, offset=w, offset_type='OFFSET', segments=seg, profile=.5, affect='EDGES', clamp_overlap=True)
def rbox(name, size, r, loc, mats, rot=None, seg=3, group='static', taper=None, div=0, fn=None, ang=38):
    """Rounded box. taper=(sx,sz) scales the top face. fn(Vector game-space local) -> Vector deforms it."""
    bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1)
    for v in bm.verts:
        g = G(v.co); g = Vector((g.x * size[0], g.y * size[1], g.z * size[2]))
        if taper and g.y > 0: g.x *= taper[0]; g.z *= taper[1]
        v.co = V(*g)
    if div: bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=div, use_grid_fill=True)
    bevel(bm, r, seg)
    if fn:
        for v in bm.verts: v.co = V(*fn(G(v.co)))
    return obj(name, bm, mats, group, loc, rot, ang)
def extrude(name, poly, x0, x1, r, mats, group='static', seg=3, loc=None, rot=None, ang=38):
    """Side profile [(z, y)...] extruded across x with rounded edges."""
    bm = bmesh.new(); a = [bm.verts.new(V(x0, y, z)) for z, y in poly]; b = [bm.verts.new(V(x1, y, z)) for z, y in poly]; n = len(poly)
    bm.faces.new(a); bm.faces.new(b[::-1])
    for i in range(n): bm.faces.new([a[i], b[i], b[(i + 1) % n], a[(i + 1) % n]])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bevel(bm, r, seg); return obj(name, bm, mats, group, loc, rot, ang)
def plate(name, outline, t, r, mats, group='static', loc=None, rot=None, seg=2, ang=38):
    """Flat outline [(x, y)...] facing +z with thickness t."""
    bm = bmesh.new(); a = [bm.verts.new(V(x, y, 0)) for x, y in outline]; b = [bm.verts.new(V(x, y, -t)) for x, y in outline]; n = len(outline)
    bm.faces.new(a); bm.faces.new(b[::-1])
    for i in range(n): bm.faces.new([a[i], b[i], b[(i + 1) % n], a[(i + 1) % n]])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bevel(bm, r, seg, 50); return obj(name, bm, mats, group, loc, rot, ang)
def superell(a, b, p=4, n=48): 
    o = []
    for i in range(n):
        t = 2 * math.pi * i / n; c, s = math.cos(t), math.sin(t); o.append((a * math.copysign(abs(c) ** (2 / p), c), b * math.copysign(abs(s) ** (2 / p), s)))
    return o
def lathe(name, prof, mats, n=48, loc=None, rot=None, group='static', mf=None, ang=30, wob=None, cap=True):
    """Profile [(radius, z)...] turned about the z axis (facing the driver)."""
    rows = [[((r + (wob(i, j) if wob else 0)) * math.cos(2 * math.pi * j / n), (r + (wob(i, j) if wob else 0)) * math.sin(2 * math.pi * j / n), z) for j in range(n)] for i, (r, z) in enumerate(prof)]
    bm = bmesh.new(); vs = [[bm.verts.new(V(*p)) for p in r] for r in rows]
    for i in range(len(rows) - 1):
        for j in range(n):
            f = bm.faces.new([vs[i][j], vs[i][(j + 1) % n], vs[i + 1][(j + 1) % n], vs[i + 1][j]])
            if mf: f.material_index = mf(i)
    for k, r in ((0, vs[0]), (-1, vs[-1])) if cap is True else ((0, vs[0]),) if cap == 'back' else ():
        f = bm.faces.new(r); f.material_index = mf(0 if k == 0 else len(prof) - 2) if mf else 0
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6); (bmesh.ops.recalc_face_normals(bm, faces=bm.faces) if cap is True else face_to(bm, (0, 0, .5))); return obj(name, bm, mats, group, loc, rot, ang)
def catmull(P, n):
    P = [Vector(p) for p in P]; Q = [2 * P[0] - P[1]] + P + [2 * P[-1] - P[-2]]; o = []
    for i in range(1, len(Q) - 2):
        for k in range(n):
            t = k / n; a, b, c, d = Q[i - 1:i + 3]; o.append(.5 * ((2 * b) + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    return o + [P[-1]]
def sweep(name, path, sec, mats, group='static', up=(0, 1, 0), scale=None, caps=True, loc=None, rot=None, mf=None, ang=38):
    """Closed section [(a, b)...] swept along a path; a runs sideways (tangent x up), b along up."""
    P = [Vector(p) for p in path]; rows = []; U = Vector(up)
    for i, p in enumerate(P):
        t = (P[min(i + 1, len(P) - 1)] - P[max(i - 1, 0)]).normalized(); s = t.cross(U).normalized(); u = s.cross(t).normalized(); k = scale(i / (len(P) - 1)) if scale else 1
        k = k if isinstance(k, tuple) else (k, k); rows.append([tuple(p + s * a * k[0] + u * b * k[1]) for a, b in sec])
    return grid(name, rows, mats, group=group, closed=True, caps=caps, loc=loc, rot=rot, mf=mf, ang=ang)
def fillet(poly, seg=4):
    """Open polyline [(a, b, radius)...] -> points with rounded corners and a constant point count."""
    o = [poly[0][:2]]
    for i in range(1, len(poly) - 1):
        p = Vector(poly[i][:2]); a = Vector(poly[i - 1][:2]) - p; b = Vector(poly[i + 1][:2]) - p; la, lb = a.length, b.length; r = min(poly[i][2], la * .48, lb * .48); a /= la; b /= lb
        for k in range(seg + 1):
            t = k / seg; o.append(tuple((p + a * r) * (1 - t) ** 2 + p * 2 * t * (1 - t) + (p + b * r) * t * t))
    return o + [poly[-1][:2]]
def ss(a, b, x):
    t = max(0, min(1, (x - a) / (b - a))); return t * t * (3 - 2 * t)
def win(x, a, b, s): return ss(a - s / 2, a + s / 2, x) * (1 - ss(b - s / 2, b + s / 2, x))
def quad(name, w, h, loc, rot, m, uv=(0, 0, 1, 1), group='static'):
    """Flat panel facing +z. uv = (u0, v0, u1, v1) with v measured from the top."""
    bm = bmesh.new(); L = bm.loops.layers.uv.new('UVMap'); q = [(-w / 2, -h / 2), (w / 2, -h / 2), (w / 2, h / 2), (-w / 2, h / 2)]; f = bm.faces.new([bm.verts.new(V(x, y, 0)) for x, y in q])
    for l, (a, b) in zip(f.loops, [(uv[0], uv[3]), (uv[2], uv[3]), (uv[2], uv[1]), (uv[0], uv[1])]): l[L].uv = (a, 1 - b)
    f.normal_update()
    if f.normal.dot(V(0, 0, 1)) < 0: f.normal_flip()
    return obj(name, bm, m, group, loc, rot, uv=False)
def join(group, name, origin=None, basis=None, keep=None):
    """Join a group into one object. origin (game) and basis (Blender 4x4 rotation) become the object's own transform."""
    os = PARTS.pop(group); bpy.ops.object.select_all(action='DESELECT')
    for o in os: o.select_set(True)
    bpy.context.view_layer.objects.active = os[0]
    if len(os) > 1: bpy.ops.object.join()
    o = os[0]; o.name = name; o.data.name = name; M = Matrix.Translation(V(*(origin or (0, 0, 0)))) @ (basis or Matrix.Identity(4)); o.data.transform(M.inverted()); o.matrix_world = M; return o
def tris(o): return sum(len(p.vertices) - 2 for p in o.data.polygons)
def emblem(name, w, m, group, t=.0010, loc=None, rot=None):
    """Three-oval maker's emblem, w wide, facing +z, as raised rings."""
    o = []
    for a, b, y, f in ((.50, .335, 0, 1.0), (.300, .118, .185, 1.0), (.125, .290, .015, 1.0)):
        P = [(a * w * math.cos(2 * math.pi * i / 40), y * w + b * w * math.sin(2 * math.pi * i / 40), 0) for i in range(41)]
        o.append(sweep(name, P, superell(.030 * w * f, t, 3, 8), [m], group, up=(0, 0, 1), caps=False, loc=loc, rot=rot))
    return o
