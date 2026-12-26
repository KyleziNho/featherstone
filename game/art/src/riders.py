"""Bicycle and two motorbikes with riders -> riders.glb (three detail levels each).
Blender -b --factory-startup -P riders.py -- <out folder>
Nothing is posed here. Limbs are straight tubes (y = 0 at the shoulder or hip, 1 at the joint, 2 at the wrist or ankle);
shaders/rider.gdshader bends them. COLOR.a * 32 = surface, UV2.x = moving part, UV2.y = optional kit, UV.x = twist (torso)."""
import bpy, bmesh, sys, os, math
sys.path.insert(0, os.path.dirname(__file__)); from kit import *
OUT = sys.argv[sys.argv.index('--') + 1]; pi = math.pi
PAINT, MATTE, METAL, RUBBER, COAT, FRONT, REAR, LEFT, RIGHT, GLASS, REFLECT, LEGS, HAT = range(13)
FRAME, RWHEEL, FWHEEL, STEER, CRANK, PEDL, PEDR, TORSO, HEAD, LEGL, LEGR, SHOEL, SHOER, ARML, ARMR = range(15)
M = dict(paint=(PAINT, 1, 1, 1), black=(MATTE, .022, .022, .025), grey=(MATTE, .11, .115, .12), metal=(METAL, .52, .53, .55), dark=(METAL, .09, .09, .10), tyre=(RUBBER, .020, .020, .022),
    coat=(COAT, 1, 1, 1), legs=(LEGS, 1, 1, 1), hat=(HAT, 1, 1, 1), skin=(MATTE, .50, .31, .22), hair=(MATTE, .06, .038, .025), shoe=(MATTE, .05, .05, .055), sole=(MATTE, .35, .35, .34), front=(FRONT, .85, .87, .9), rear=(REAR, .42, .012, .012),
    left=(LEFT, .75, .27, .02), right=(RIGHT, .75, .27, .02), glass=(GLASS, .015, .017, .02), band=(REFLECT, .62, .63, .60), plate=(MATTE, .72, .55, .03), glove=(MATTE, .03, .03, .033), amber=(REFLECT, .75, .30, .02), red=(REFLECT, .45, .02, .02))
g = 'x'; TAG = {}; bone = [0, 0]
def on(b, k=0): bone[0] = b; bone[1] = k
def reg(o, fix=True, w=None):
    TAG[o.name] = (bone[0], bone[1], w)
    if fix:
        bm = bmesh.new(); bm.from_mesh(o.data); bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(o.data); bm.free(); smooth(o.data, 42)
    return o
def tube(P, r, m, k=8, up=(1, 0, 0), sc=None, sm=0): return reg(sweep('t', catmull(P, sm) if sm else P, superell(1, 1, 2, k), [m], g, up=up, scale=(lambda t: r) if not sc else sc))
def ball(c, r, m, k=8, s=(1, 1, 1), mf=None, mats=None):
    n = max(3, k // 2); return reg(grid('b', [[(c[0] + s[0] * r * math.sin(pi * i / n) * math.cos(2 * pi * j / k), c[1] - s[1] * r * math.cos(pi * i / n), c[2] + s[2] * r * math.sin(pi * i / n) * math.sin(2 * pi * j / k)) for j in range(k)] for i in range(n + 1)], mats or [m], group=g, closed=True, caps=False, mf=mf))
def torus(R, r, c, m, n, k=8, flat=1.0):
    rows = [[(c[0] + r * flat * math.cos(2 * pi * j / k), c[1] + (R + r * math.sin(2 * pi * j / k)) * math.sin(2 * pi * i / n), c[2] + (R + r * math.sin(2 * pi * j / k)) * math.cos(2 * pi * i / n)) for j in range(k)] for i in range(n + 1)]; return reg(grid('o', rows, [m], group=g, closed=True))
def disc(c, r, w, m, n=16): return reg(sweep('d', [(c[0] - w / 2, c[1], c[2]), (c[0] + w / 2, c[1], c[2])], superell(r, r, 2, n), [m], g, up=(0, 1, 0)))
def box(s, r, c, m, rot=None, seg=2, **k): return reg(rbox('q', s, r, c, [m], rot, seg, g, **k), False)
def finish(name, lod):
    for o in PARTS[g]:
        b, k, w = TAG[o.name]; me = o.data; nm = [x.name for x in me.materials]; c = me.color_attributes.new('Col', 'FLOAT_COLOR', 'CORNER'); u = me.uv_layers.get('UVMap') or me.uv_layers.new(name='UVMap'); u2 = me.uv_layers.new(name='UV2')
        for p in me.polygons:
            s = M[nm[p.material_index]]
            for l in p.loop_indices:
                c.data[l].color = (*s[1:], s[0] / 32); v = G(me.vertices[me.loops[l].vertex_index].co); u.data[l].uv = (w(v) if w else 0, 1); u2.data[l].uv = (b, 1 - k)
        me.color_attributes.active_color = c
    o = join(g, '%s_%d' % (name, lod)); o.data.materials.clear(); o.data.materials.append(mat('rider')); TAG.clear(); print('RIDER', o.name, tris(o))
def limb(b, prof, k, cut, m0, m1, hand):
    """prof: [(t, r_side, r_front)...]; colour changes at t = cut."""
    on(b); rows = [[(math.cos(2 * pi * j / k) * a, t, math.sin(2 * pi * j / k) * c) for j in range(k)] for t, a, c in prof]
    o = grid('l', rows, [m0, m1], group=g, closed=True, caps=True, mf=lambda i, j, c: 1 if c.y > cut else 0); reg(o)
def human(H, S, moto, q, x):
    """H, S: middle of the hips and shoulders (y, z). q = quality 0..2. x = half width of the hips."""
    k = (14, 9, 6)[q]; A = Vector((0, S[0] - H[0], S[1] - H[1])); L = A.length; A /= L; B = Vector((1, 0, 0)).cross(A)     # B points out of the back
    if B.z < 0: B = -B
    wt = lambda v: max(0, min(1, (v - Vector((0, H[0], H[1]))).dot(A) / L)); b = 1.10 if moto else 1.0
    def ring(s, w, d, off, kk=k): c = Vector((0, H[0], H[1])) + A * L * s + B * (off + .035 * math.sin(pi * max(0, min(1, s)))); return [tuple(c + Vector((1, 0, 0)) * w * b * math.copysign(abs(math.cos(t)) ** .85, math.cos(t)) + B * d * b * math.sin(t)) for t in [2 * pi * i / kk for i in range(kk)]]
    R = [(-.12, .140, .100, .01), (.02, .160, .118, .01), (.22, .148, .108, 0), (.45, .158, .115, 0), (.72, .180, .122, 0), (.92, .180, .105, .005), (1.03, .135, .080, .008), (1.10, .062, .060, .0)]
    if q == 2: R = [R[i] for i in (0, 1, 3, 4, 6, 7)]
    def tw(s, c): i = max(j for j in range(len(R) - 1) if R[j][0] <= s); f = (s - R[i][0]) / (R[i + 1][0] - R[i][0]); return R[i][c] * (1 - f) + R[i + 1][c] * f
    on(TORSO); reg(grid('to', [ring(*r) for r in R], ['coat'], group=g, closed=True, caps=True), w=wt)
    on(FRAME + 15); ball((0, H[0] - .015, H[1] + .02), .15, 'legs', k, (1.12, .78, .92))
    if not moto:
        on(TORSO, 4)
        for s0, s1 in ((.16, .27), (.50, .61)): reg(grid('v', [ring(s, tw(s, 1) + .007, tw(s, 2) + .007, tw(s, 3)) for s in (s0, (s0 + s1) / 2, s1)], ['band'], group=g, closed=True, away=(0, H[0] + .2, H[1] - .1)), False, wt)
        on(TORSO, 5); c = Vector((0, H[0], H[1])) + A * L * .62 + B * .20; a = math.degrees(math.atan2(-A.z, A.y)); reg(rbox('bp', (.27, .42, .16), .05, tuple(c), ['grey'], (-a, 0, 0), (3, 1, 1)[q], g), False, wt)
    N = Vector((0, S[0], S[1])) + A * .06; C = N + Vector((0, .155, -.055)); on(HEAD); tube([tuple(N - A * .04), tuple(C - Vector((0, .05, -.01)))], .052, 'skin' if not moto else 'black', max(6, k - 4))
    if not moto:
        ball(tuple(C), .102, 'skin', k, (.76, 1.16, .92)); ball((C.x, C.y - .012, C.z - .098), .017, 'skin', 5, (.8, 1.3, 1)); 
        if q < 2: [ball((s * .078, C.y - .01, C.z + .01), .024, 'skin', 6, (.35, 1.2, .8)) for s in (-1, 1)]
        on(HEAD, 2); ball((C.x, C.y + .030, C.z + .018), .106, 'hair', k, (.82, 1.0, .95)); on(HEAD, 1); n = max(4, k // 2)
        rows = [[(C.x + .098 * math.cos(pi / 2 * i / n) * math.cos(2 * pi * j / (2 * n)), C.y + .040 + .098 * math.sin(pi / 2 * i / n) + .018 * math.sin(2 * pi * j / (2 * n)) * math.cos(pi / 2 * i / n) * -1, C.z + .005 + .142 * math.cos(pi / 2 * i / n) * math.sin(2 * pi * j / (2 * n))) for j in range(2 * n)] for i in range(n + 1)]
        reg(grid('he', rows, ['hat', 'black'], group=g, closed=True, caps=True, mf=lambda i, j, c: 1 if q == 0 and 0 < i < n - 1 and j % 2 and c.y > C.y + .06 else 0)); 
        if q < 2: tube([(-.082, C.y + .04, C.z - .01), (-.055, C.y - .09, C.z - .05), (.055, C.y - .09, C.z - .05), (.082, C.y + .04, C.z - .01)], .006, 'black', 4)
        if q == 0: tube([(-.070, C.y + .012, C.z - .068), (0, C.y + .012, C.z - .102), (.070, C.y + .012, C.z - .068)], .007, 'black', 5, (0, 1, 0))
    else:
        kk = (20, 14, 8)[q]; vis = lambda i, j, c: 1 if -.055 < c.y - C.y - .02 < .068 and c.z < C.z - .035 else 0
        n = (16, 10, 6)[q]; reg(grid('fh', [[(C.x + .127 * math.sin(pi * i / n) * math.cos(2 * pi * j / kk), C.y + .02 - .145 * math.cos(pi * i / n), C.z - .012 + (.158 if math.sin(2 * pi * j / kk) < 0 else .145) * math.sin(pi * i / n) * math.sin(2 * pi * j / kk)) for j in range(kk)] for i in range(n + 1)], ['hat', 'glass'], group=g, closed=True, mf=vis))
    t = 1.12 if moto else 1.0; hand = 'glove' if moto else 'skin'
    leg = [(-.16, .030, .030), (-.10, .072, .078), (.05, .086, .092), (.5, .074, .080), (.9, .060, .062), (1.0, .058, .060), (1.1, .056, .058), (1.35, .054, .060), (1.7, .044, .046), (1.90, .043, .046), (1.905, .034, .036), (2.05, .034, .036)]
    arm = [(-.20, .025, .025), (-.12, .055, .055), (.05, .062, .062), (.5, .050, .050), (.95, .044, .044), (1.05, .043, .043), (1.5, .040, .040), (1.88, .034, .034), (1.90, .029, .026), (1.98, .034, .024), (2.12, .040, .022), (2.28, .036, .018), (2.36, .016, .010)]
    if q: leg = [leg[i] for i in ((0, 1, 2, 4, 6, 7, 9, 10, 11) if q == 1 else (1, 2, 5, 7, 11))]; arm = [arm[i] for i in ((0, 1, 2, 4, 5, 7, 8, 10, 12) if q == 1 else (1, 2, 5, 7, 10, 12))]
    for l, a, s in ((LEGL, ARML, SHOEL), (LEGR, ARMR, SHOER)):
        limb(l, [(y, u * t, v * t) for y, u, v in leg], max(5, k - 4), 1.902, 'legs', 'skin' if not moto else 'black', 0); limb(a, [(y, u * t, v * t) for y, u, v in arm], max(5, k - 5), 1.89, 'coat', hand, 1)
        on(s); box((.092, .075, .27) if not moto else (.105, .10, .29), .03, (0, -.050, -.065), 'shoe' if not moto else 'black', None, (2, 1, 1)[q])
        if q == 0 and not moto: box((.096, .022, .275), .008, (0, -.082, -.065), 'sole', None, 1)
        if moto: tube([(0, -.06, .0), (0, .16, .012)], .058, 'black', max(5, k - 5))
def wheel(b, c, R, q, tyre, rim, spokes, moto):
    on(b); n = (40, 24, 14)[q]; torus(R - tyre, tyre, c, 'tyre', n, (10, 6, 4)[q], 1.0 if not moto else 1.15)
    if not moto:
        if q < 2: torus(R - tyre * 2.1, .011, c, 'metal', n, 5)
        disc(c, .024, .10, 'metal', 8)
        if q == 0:
            for i in range(spokes): a = 2 * pi * i / spokes; s = .032 * (1 if i % 2 else -1); a2 = a + .28 * (1 if i % 4 < 2 else -1); tube([(s, c[1] + .022 * math.sin(a), c[2] + .022 * math.cos(a)), (0, c[1] + (R - .045) * math.sin(a2), c[2] + (R - .045) * math.cos(a2))], .0013, 'metal', 3)
        if q < 2: a = .7; box((.012, .03, .075), .004, (.022, c[1] + .19 * math.sin(a), c[2] + .19 * math.cos(a)), 'amber', (math.degrees(-a) + 90, 0, 0), 1)
    else:
        torus(R - tyre * 2.0, .020, c, 'dark', n, 5, 2.2); disc(c, .055, .16, 'dark', 10)
        for i in range(5 if q < 2 else 3): a = 2 * pi * i / (5 if q < 2 else 3); tube([(0, c[1], c[2]), (0, c[1] + (R - tyre * 1.9) * math.sin(a), c[2] + (R - tyre * 1.9) * math.cos(a))], (.026, .016), 'dark', 5)
        if q < 2: [disc((s * .085, c[1], c[2]), .135 if b == FWHEEL else .11, .006, 'metal', 20) for s in ((-1, 1) if b == FWHEEL else (1,))]
def arc(c, R, a0, a1, w, m, n): return reg(sweep('m', [(0, c[1] + R * math.sin(a0 + (a1 - a0) * i / n), c[2] + R * math.cos(a0 + (a1 - a0) * i / n)) for i in range(n + 1)], [(-w, -.004), (w, -.004), (w * .7, .008), (-w * .7, .008)], [m], g, up=(1, 0, 0) if False else (0, .3, 1)))
def bicycle(q):
    r = .34; F = (0, r, -.52); B = (0, r, .52); bb = (0, .285, .085); k = (10, 6, 4)[q]; z = lambda y: -.473 + (y - .34) * .325; sz = lambda y: .085 + (y - .285) * .306
    wheel(FWHEEL, F, r, q, .018, 0, 24, False); wheel(RWHEEL, B, r, q, .018, 0, 24, False); on(FRAME)
    tube([(0, .86, z(.86)), (0, .79, sz(.79))], .0165, 'paint', k); tube([(0, .75, z(.75)), bb], .021, 'paint', k); tube([bb, (0, .84, sz(.84))], .0165, 'paint', k); tube([(0, .71, z(.71)), (0, .90, z(.90))], .022, 'paint', k)
    for s in (-1, 1): tube([(s * .03, .285, .11), (s * .060, r, .52)], .010, 'paint', max(4, k - 2)); tube([(s * .018, .78, sz(.78) + .01), (s * .060, r, .52)], .008, 'paint', max(4, k - 2))
    tube([(0, .82, sz(.82)), (0, .925, sz(.925))], .0135, 'metal', max(4, k - 2)); disc(bb, .030, .09, 'dark', 8)
    reg(rbox('sad', (.145, .055, .27), .025, (0, .945, .285), ['black'], (-3, 0, 0), (3, 1, 1)[q], g, div=2 if q < 2 else 1, fn=lambda v: Vector((v.x * (.32 + .68 * ss(-.10, .10, v.z)), v.y, v.z))), False)
    if q < 2:
        for s in (.052, ): tube([(s, .285 + .092, .085), (s, .34 + .035, .52)], .004, 'dark', 4); tube([(s, .285 - .092, .085), (s, .34 - .035, .52)], .004, 'dark', 4)
        disc((.052, .34, .52), .042, .02, 'dark', 12); arc(B, r + .018, -.5, 2.5, .024, 'black', (16, 10)[q])
    on(FRAME, 3); ball((0, .80, sz(.80) + .045), .026, 'rear', (10, 8, 6)[q], (.8, 1.2, .55)); on(FRAME); box((.05, .035, .012), .004, (0, .70, .44 - .02), 'red', None, 1) if q < 2 else None
    on(STEER)
    for s in (-1, 1): tube([(s * .048, .715, z(.715)), (s * .052, .55, z(.55) - .004), (s * .052, r, -.52)], .0125, 'paint', max(4, k - 2))
    tube([(-.05, .715, z(.715)), (.05, .715, z(.715))], .017, 'paint', max(4, k - 2), (0, 0, 1)); tube([(0, .90, z(.90)), (0, .985, z(.985)), (0, 1.0, -.345)], .014, 'black', max(4, k - 2))
    tube([(-.30, 1.015, -.300), (-.17, 1.012, -.335), (-.05, 1.0, -.350), (.05, 1.0, -.350), (.17, 1.012, -.335), (.30, 1.015, -.300)], .0125, 'dark', max(4, k - 2), (0, 1, 0))
    for s in (-1, 1): tube([(s * .19, 1.0125, -.330), (s * .305, 1.0155, -.299)], .017, 'black', max(5, k - 2), (0, 1, 0)); tube([(s * .16, 1.005, -.35), (s * .27, .995, -.355)], .006, 'dark', 4, (0, 1, 0)) if q < 2 else None
    if q < 2: arc(F, r + .018, .9, 2.75, .024, 'black', (12, 8)[q])
    on(STEER, 3); box((.036, .036, .06), .012, (0, 1.035, -.365), 'black', None, 1); ball((0, 1.035, -.398), .020, 'front', (10, 8, 6)[q], (1, 1, .5))
    on(CRANK); disc((.052, .285, .085), .090, .004, 'dark', (24, 14, 8)[q])
    for s in (-1, 1): tube([(s * .062, .285, .085), (s * .070, .285 - s * .17, .085)], .011, 'metal', 5)
    for s, b in ((-1, PEDL), (1, PEDR)): on(b); box((.095, .022, .085), .006, (s * .125, 0, 0), 'black', None, 1)
    human((1.03, .26), (1.44, -.03), False, q, .09); finish('bicycle', q)
def motorbike(q, big):
    r = .33 if big else .305; F = (0, r, -.77 if big else -.66); B = (0, r, .75 if big else .64); k = (12, 7, 5)[q]; ty = .055 if big else .045; hz = F[2] + .075; z = lambda y: hz + (y - r) * .488; seg = (3, 1, 1)[q]; u = .07 if big else 0
    wheel(FWHEEL, F, r, q, ty, 0, 5, True); wheel(RWHEEL, B, r, q, ty * 1.2, 0, 5, True); on(FRAME)
    # engine, frame, exhaust
    box((.30, .27, .34), .04, (0, .42 + u, -.06), 'dark', (8, 0, 0), seg); box((.20, .24, .20), .04, (0, .60 + u, -.15), 'grey', (18, 0, 0), seg); disc((0, .39 + u, .02), .085, .36, 'metal', (18, 12, 8)[q])
    for s in (-1, 1): tube([(s * .09, .90 + u, z(.90 + u) + .04), (s * .13, .62 + u, .10), (s * .11, .36, .18)], .020, 'black', max(4, k - 5)); tube([(s * .10, .36, .16), (s * .105, r, B[2])], (.018, .030), 'dark', max(4, k - 5)); tube([(s * .10, .78 + u, .42), (s * .115, .40, .50)], .024, 'dark', max(4, k - 5)) if q < 2 else None
    tube([(.10, .58 + u, -.24), (.13, .36 + u, -.30), (.14, .22 + u, -.10), (.16, .25 + u, .22), (.18, .36, .40)], .020, 'metal', max(5, k - 4), (0, 0, 1), sm=3 if q == 0 else 1); tube([(.185, .36, .36), (.20, .46, .80 if big else .72)], .050 if big else .042, 'dark', max(6, k))
    # tank, seat, tail
    def shell(rows, m, n=(14, 9, 6)[q]): return reg(grid('s', [[(w * math.copysign(abs(math.cos(t)) ** .7, math.cos(t)), y + h * math.copysign(abs(math.sin(t)) ** .8, math.sin(t)), zz) for t in [2 * pi * (i + .5) / n for i in range(n)]] for zz, y, w, h in rows], [m], group=g, closed=True, caps=True))
    if big:
        shell([(-.44, .98, .05, .05), (-.36, .97, .13, .11), (-.22, .96, .17, .14), (-.05, .95, .165, .13), (.08, .90, .11, .09), (.14, .87, .08, .05)], 'paint'); shell([(.05, .85, .10, .045), (.20, .84, .16, .05), (.42, .87, .17, .055), (.72, .90, .13, .045)], 'black'); shell([(.18, .77, .13, .04), (.55, .80, .12, .04), (.88, .86, .08, .035)], 'paint')
        for s in (-1, 1): reg(sweep('c', [(s * .16, .92, -.40), (s * .20, .74, -.36), (s * .15, .58, -.28)], [(-.10, -.015), (.10, -.015), (.07, .015), (-.07, .015)], ['paint'], g, up=(0, 0, 1))); box((.20, .34, .42), .05, (s * .33, .66, .62), 'dark', None, seg); box((.02, .05, .30), .008, (s * .435, .70, .62), 'band', None, 1)
        box((.42, .30, .38), .06, (0, 1.10, .80), 'dark', None, seg); box((.30, .05, .02), .008, (0, 1.08, .99), 'red', None, 1)
    else:
        shell([(-.32, .86, .04, .04), (-.25, .87, .11, .08), (-.12, .87, .135, .10), (.02, .85, .125, .085), (.12, .80, .08, .05)], 'paint'); shell([(.06, .785, .085, .035), (.20, .775, .13, .04), (.45, .80, .125, .04), (.68, .84, .09, .035)], 'black'); shell([(.10, .72, .10, .045), (.45, .74, .095, .04), (.78, .81, .06, .035)], 'paint')
        tube([(-.10, .82, .45), (-.10, .87, .74), (.10, .87, .74), (.10, .82, .45)], .010, 'dark', 5, (0, 1, 0)) if q < 2 else None
    ty0 = .84 if big else .80; tz = .93 if big else .80
    ball((0, ty0, tz), .036, 'rear', (12, 8, 6)[q], (2.0, .85, .5)); box((.10, .20, .02), .008, (0, ty0 - .13, tz + .03), 'black', (-18, 0, 0), 1); box((.165, .155, .008), .003, (0, ty0 - .17, tz + .055), 'plate', (-12, 0, 0), 1)
    for s, m in ((-1, 'left'), (1, 'right')): tube([(s * .04, ty0 - .06, tz), (s * .13, ty0 - .06, tz)], .007, 'black', 4, (0, 1, 0)); ball((s * .155, ty0 - .06, tz), .026, m, (10, 7, 5)[q], (1.1, .8, .9)); 
    # fork, bars, lamp, mudguard
    on(STEER); Y = 1.13 if big else 1.02; bx = .40 if big else .36
    for s in (-1, 1): tube([(s * .095, .98 + u, z(.98 + u)), (s * .095, .55, z(.55))], .026, 'black', max(5, k - 4)); tube([(s * .095, .56, z(.56)), (s * .095, r, z(r) - .02)], .021, 'metal', max(5, k - 4))
    box((.23, .035, .07), .01, (0, .98 + u, z(.98 + u)), 'dark', None, 1); gz = -.20 if not big else -.24
    tube([(-bx, Y, gz), (-bx * .5, Y + .01, gz - .055), (-.05, Y - .03, z(1.0 + u) - .02), (.05, Y - .03, z(1.0 + u) - .02), (bx * .5, Y + .01, gz - .055), (bx, Y, gz)], .012, 'dark', max(4, k - 5), (0, 1, 0))
    for s in (-1, 1):
        tube([(s * (bx - .13), Y + .003, gz - .018), (s * (bx + .01), Y, gz + .002)], .018, 'black', max(5, k - 4), (0, 1, 0)); tube([(s * (bx - .14), Y + .01, gz - .03), (s * (bx - .11), Y + .15, gz - .05)], .006, 'black', 4); reg(rbox('mi', (.135, .085, .03), .02, (s * (bx - .06), Y + .19, gz - .05), ['black'], None, seg, g), False)
        if big: box((.05, .10, .06), .02, (s * (bx - .02), Y + .005, gz - .09), 'black', None, 1)
    lz = -.52 if big else -.45; ly = .98 if big else .90; ball((0, ly, lz), .085, 'black', (14, 9, 6)[q], (1.25 if big else 1, .95, .9)); reg(lathe('hl', [(.074, -.0), (.066, .020), (.030, .034), (.001, .037)], ['front'], (18, 12, 8)[q], (0, ly, lz - .052), (0, 180, 0), g))
    for s, m in ((-1, 'left'), (1, 'right')): tube([(s * .07, ly - .02, lz), (s * .16, ly - .02, lz)], .007, 'black', 4, (0, 1, 0)); ball((s * .185, ly - .02, lz), .026, m, (10, 7, 5)[q], (1.1, .8, .9))
    reg(sweep('fm', [(0, r + (r + .035) * math.sin(a), F[2] + (r + .035) * math.cos(a)) for a in [.75 + 1.75 * i / (12, 7, 4)[q] for i in range((12, 7, 4)[q] + 1)]], [(-.062, -.03), (.062, -.03), (.045, .008), (-.045, .008)], ['paint'], g, up=(0, .3, 1)))
    if big: reg(grid('ws', [[(-.13 * w, y, zz + .05), (-.07 * w, y, zz + .01), (.07 * w, y, zz + .01), (.13 * w, y, zz + .05)] for y, zz, w in ((1.06, -.56, 1.0), (1.22, -.50, 1.05), (1.38, -.41, .85))], ['glass'], group=g, away=(0, 1.2, 0)), False); reg(sweep('bk', [(0, .90, -.50), (0, .86, -.68), (0, .80, -.86)], [(-.075, -.012), (.075, -.012), (.05, .02), (-.05, .02)], ['paint'], g, up=(0, 1, 0)))
    else: shell([(-.50, 1.0, .07, .03), (-.42, 1.02, .12, .06), (-.34, 1.0, .10, .05)], 'paint')
    human((.93, .22) if big else (.88, .24), (1.42, .12) if big else (1.37, .13), True, q, .10); finish('motorbike_large' if big else 'motorbike', q)
reset()
for q in range(3): bicycle(q); motorbike(q, False); motorbike(q, True)
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, 'riders.glb'), export_format='GLB', export_materials='EXPORT', export_image_format='NONE', export_yup=True, export_vertex_color='ACTIVE', export_all_vertex_colors=True); print('DONE')
