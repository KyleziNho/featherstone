"""House fronts and street furniture. Run: Blender -b --factory-startup -P street.py -- <out_dir>
Origin on the ground (or on the wall for house parts), front +z. One material: vertex colour rgb, alpha = surface / 8
(0 plain, 1 tinted per instance, 2 brick in the instance tint, 3 glass, 4 vertical boards, 5 metal)."""
import sys, os, math, random; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kit import *; import kit, json
from mathutils import Vector; from mathutils.geometry import tessellate_polygon
OUT = sys.argv[sys.argv.index('--') + 1]; reset(); pi = math.pi
C = dict(white=((.78, .78, .76), 0), tint=((1, 1, 1), 1), brick=((1, 1, 1), 2), cope=((.50, .48, .44), 0), glass=((.035, .045, .055), 3), dark=((.02, .02, .022), 0), wood=((.30, .19, .105), 4), post=((.42, .41, .38), 0), pole=((.10, .072, .05), 0), metal=((.42, .44, .46), 5),
    galv=((.36, .38, .40), 5), clay=((.33, .13, .07), 0), lead=((.13, .135, .145), 0), step=((.38, .37, .35), 0), yellow=((.85, .55, .02), 0), red=((.45, .02, .02), 0), green=((.03, .10, .05), 0), blue=((.012, .10, .36), 0), paper=((.62, .62, .58), 0), black=((.028, .028, .03), 0), bark=((.05, .04, .03), 0))
def finish(g):
    for o in PARTS[g]:
        ca = o.data.color_attributes.new('Col', 'FLOAT_COLOR', 'CORNER'); nm = [m.name for m in o.data.materials]
        for p in o.data.polygons:
            c, k = C[nm[p.material_index]]
            for l in p.loop_indices: ca.data[l].color = (*c, k / 8)
        o.data.color_attributes.active_color = ca
    o = join(g, g); o.data.materials.clear(); o.data.materials.append(mat('bits')); print('STREET', g, tris(o))
def B(g, m, s, at, r=0, rot=None):
    if r: return rbox('b', s, r, at, m, rot, 1, g)
    x, y, z = (q / 2 for q in s); bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1); bmesh.ops.scale(bm, vec=(s[0], s[2], s[1]), verts=bm.verts); return obj('b', bm, m, g, at, rot)
def T(g, m, r, y0, y1, at=(0, 0, 0), n=8, r1=None): return lathe('t', [(r, y0), (r if r1 is None else r1, y1)], m, n, at, (-90, 0, 0), g)
# ---- house parts: z = 0 is the wall
for k in (1, 2):
    g = 'door%d' % k; B(g, 'white', (1.08, 2.18, .10), (0, 1.19, .03)); B(g, 'tint', (.90, 2.02, .05), (0, 1.13, .075)); B(g, 'step', (1.25, .13, .42), (0, .07, .21))
    if k == 1: B(g, 'glass', (.55, .42, .02), (0, 1.80, .098)); B(g, 'white', (.03, .42, .024), (0, 1.80, .10)); [B(g, 'dark', (.30, .012, .012), (0, y, .102)) for y in (1.40, .35)]
    else: [B(g, 'glass', (.22, .95, .02), (x, 1.52, .098)) for x in (-.2, .2)]; B(g, 'white', (.42, 2.18, .10), (.76, 1.19, .03)); B(g, 'glass', (.32, 1.9, .02), (.76, 1.25, .085))
    B(g, 'metal', (.26, .045, .02), (0, 1.12, .105)); B(g, 'metal', (.03, .14, .05), (-.36, 1.10, .11))
    if k == 1: B(g, 'white', (1.55, .09, .72), (0, 2.45, .36)); B(g, 'lead', (1.60, .03, .76), (0, 2.51, .37)); [B(g, 'white', (.05, .40, .05), (x, 2.25, .12), 0, (35, 0, 0)) for x in (-.62, .62)]
    else:
        extrude('gable', [(-.02, 2.36), (.85, 2.36), (.85, 2.44), (-.02, 2.95)], -.85, .95, 0, ['clay'], g); B(g, 'white', (1.8, .10, .05), (.05, 2.36, .86)); [B(g, 'white', (.08, 2.3, .08), (x, 1.22, .78)) for x in (-.76, .86)]
    finish(g)
g = 'bay'                                                       # ground-floor bay window over a normal one
out = [(-1.02, 0), (-.72, .52), (.72, .52), (1.02, 0)]
def ring(y0, y1, k, m):
    P = [(x * k, z * (1 + (k - 1) * 2)) for x, z in out]; grid('r', [[(x, y0, z) for x, z in P], [(x, y1, z) for x, z in P]], [m], group=g, away=(0, (y0 + y1) / 2, 0))
ring(.05, .78, 1.0, 'brick'); ring(.78, .86, 1.05, 'white'); ring(.86, 2.12, .985, 'glass'); ring(2.12, 2.26, 1.05, 'white')
for x, z in out[1:3] + [(0, .52), (-.87, .26), (.87, .26)]: B(g, 'white', (.07, 1.30, .07), (x, 1.49, z * .99))
B(g, 'white', (1.44, .05, .05), (0, 1.78, .515)); grid('top', [[(x * 1.08, 2.26, z * 1.12) for x, z in out], [(x * .95, 2.62, .02) for x, z in out]], ['clay'], group=g, away=(0, 1.9, -.2)); finish(g)
g = 'chimney'; B(g, 'brick', (.95, 1.9, .55), (0, .35, 0)); B(g, 'cope', (1.05, .10, .65), (0, 1.32, 0)); [T(g, 'clay', .11, 1.36, 1.72, (x, 0, 0), 8, .09) for x in (-.24, .24)]; finish(g)
g = 'garage_door'; B(g, 'white', (2.35, 2.12, .06), (0, 1.12, .02)); [B(g, 'tint', (2.15, .46, .05), (0, .32 + i * .495, .05)) for i in range(4)]; finish(g)
g = 'fascia'; B(g, 'white', (1, .20, .04), (0, -.12, .30)); B(g, 'black', (1, .10, .11), (0, -.05, .37)); finish(g)          # 1 m, stretched along the eaves
g = 'pipe'; B(g, 'black', (.07, 1, .07), (0, .5, .05)); finish(g)                                                         # 1 m, stretched to the eaves
# ---- plots
g = 'wall_low'; B(g, 'brick', (1, .66, .20), (0, .32, 0)); B(g, 'cope', (1, .07, .28), (0, .685, 0)); finish(g)
g = 'pier'; B(g, 'brick', (.34, .92, .34), (0, .45, 0)); B(g, 'cope', (.42, .08, .42), (0, .95, 0)); finish(g)
g = 'fence_high'; B(g, 'wood', (1.76, 1.62, .03), (0, .98, 0)); B(g, 'post', (.10, 1.85, .10), (-.93, .90, 0)); B(g, 'post', (1.76, .24, .045), (0, .10, 0)); [B(g, 'wood', (1.76, .07, .06), (0, y, -.03)) for y in (.45, 1.5)]; finish(g)
g = 'fence_low'
for i in range(8): B(g, 'wood', (.095, .82, .022), (-.875 + i * .25, .48, .02))
for y in (.28, .72): B(g, 'wood', (2, .07, .035), (0, y, -.01))
B(g, 'wood', (.09, .95, .09), (-1, .45, -.03)); finish(g)
for i, (b, l) in enumerate((('black', 'tint'), ('green', 'green'))):
    g = 'bin%d' % (i + 1); extrude('body', [(-.27, .08), (.24, .08), (.31, .96), (-.31, .96)], -.25, .25, 0, [b], g); B(g, l, (.58, .07, .70), (0, 1.0, .0), .03); B(g, b, (.48, .05, .09), (0, .98, -.36)); [lathe('w', [(.10, -.03), (.10, .03)], 'dark', 10, (x, .10, -.24), (0, 90, 0), g) for x in (-.27, .27)]; finish(g)
# ---- street
g = 'pole'; T(g, 'pole', .15, -.1, 8.6, n=9, r1=.10); B(g, 'pole', (1.25, .10, .09), (0, 8.15, .11)); [T(g, 'paper', .035, 8.2, 8.34, (x, 0, .11), 6) for x in (-.52, -.2, .2, .52)]; [B(g, 'galv', (.36, .025, .025), (0, 3.2 + i * .45, .0)) for i in range(9)]; B(g, 'yellow', (.10, .14, .01), (0, 1.75, .147)); B(g, 'black', (.24, .30, .16), (0, 7.4, .17), .03); finish(g)
g = 'bus_stop'                                                   # official sign, TSRGD diagram 970, the same way round on both faces
T(g, 'galv', .045, -.05, 2.95, n=8); FW, FH = .54, .45; B(g, 'black', (FW, FH, .024), (.045 + FW / 2, 2.67, 0))
for k, (col, P) in enumerate(json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'bus970.json')))[1:]):
    L = [[(p[i], p[i + 1]) for i in range(0, len(p), 2)] for p in P]; flat = [q for l in L for q in l]; tri = tessellate_polygon([[Vector((x, y, 0)) for x, y in l] for l in L])
    for side in (1, -1):
        bm = bmesh.new(); V = [bm.verts.new((.045 + FW / 2 + side * (x - .6) * FH, -side * (.0135 + (.0015 if col == 'black' else 0)), 2.67 + (y - .5) * FH)) for x, y in flat]
        for t in tri:
            f = [V[n] for n in t]
            if len(set(f)) == 3 and abs((f[1].co - f[0].co).cross(f[2].co - f[0].co).y) > 1e-9:
                q = bm.faces.new(f); q.normal_update()
                if q.normal.y * side > 0: q.normal_flip()
        obj('b', bm, col, g, (0, 0, 0))
B(g, 'black', (.30, .44, .03), (0, 1.45, .06)); B(g, 'paper', (.26, .38, .034), (0, 1.45, .066)); finish(g)
g = 'shelter'                                                    # opens to +z
for x in (-1.75, 0, 1.75): B(g, 'dark', (.07, 2.3, .07), (x, 1.15, -.62))
for x in (-1.75, 1.75): B(g, 'dark', (.07, 2.3, .07), (x, 1.15, .30)); B(g, 'dark', (.05, .05, .9), (x, .35, -.16)); 
B(g, 'dark', (3.8, .09, 1.45), (0, 2.36, -.05), .03); B(g, 'dark', (3.5, .05, .05), (0, .35, -.62)); B(g, 'dark', (3.5, .05, .05), (0, 2.05, -.62)); B(g, 'red', (2.8, .05, .28), (0, .55, -.42)); [B(g, 'dark', (.05, .5, .05), (x, .28, -.42)) for x in (-1.1, 1.1)]; B(g, 'paper', (.65, .95, .03), (1.2, 1.4, -.60)); finish(g)
g = 'litter_bin'; lathe('b', [(.21, .08), (.23, .15), (.24, .85), (.25, .92), (.18, 1.10), (.02, 1.14)], ['black'], 12, (0, 0, 0), (-90, 0, 0), g); B(g, 'dark', (.30, .14, .06), (0, .97, .20)); B(g, 'yellow', (.20, .035, .012), (0, .80, .238)); finish(g)
g = 'grit_bin'; B(g, 'yellow', (1.0, .58, .62), (0, .33, 0), .04); B(g, 'yellow', (1.08, .14, .72), (0, .70, .0), .05); B(g, 'black', (.5, .12, .01), (0, .42, .312)); finish(g)
g = 'cabinet'; B(g, 'green', (.78, 1.18, .36), (0, .64, 0), .015); B(g, 'green', (.84, .06, .42), (0, 1.24, 0), .01); B(g, 'dark', (.008, 1.05, .008), (0, .66, .181)); B(g, 'step', (.90, .10, .46), (0, .04, 0)); finish(g)
g = 'railing'                                                    # 2 m of pedestrian guard rail
for y in (.12, 1.05): B(g, 'galv', (2, .05, .05), (0, y, 0))
for i in range(13): B(g, 'galv', (.022, .90, .022), (-.92 + i * .1533, .58, 0))
B(g, 'galv', (.06, 1.12, .06), (-1, .55, 0)); finish(g)
g = 'keepleft'                                                   # yellow island bollard behind the blue sign, which the map already draws
extrude('b', [(-.10, .10), (.055, .10), (.055, 1.12), (-.04, 1.18), (-.10, 1.12)], -.17, .17, .02, ['yellow'], g); B(g, 'black', (.38, .12, .26), (0, .06, -.02), .02); B(g, 'black', (.35, .10, .17), (0, .24, -.02)); B(g, 'black', (.35, .06, .17), (0, .42, -.02)); finish(g)
g = 'gully'; B(g, 'dark', (.45, .008, .38), (0, 0, 0)); [B(g, 'bark', (.028, .012, .34), (-.18 + i * .06, .002, 0)) for i in range(7)]; finish(g)
g = 'manhole'; B(g, 'lead', (.66, .006, .66), (0, 0, 0)); [B(g, 'black', (.56, .010, .03), (0, .001, -.24 + i * .08)) for i in range(7)]; finish(g)
g = 'flat_window'; B(g, 'white', (1, 1, .05), (0, .5, 0)); B(g, 'glass', (.86, .86, .02), (0, .5, .025)); finish(g)
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, 'street.glb'), export_format='GLB', export_materials='EXPORT', export_image_format='NONE', export_yup=True, export_vertex_color='ACTIVE', export_all_vertex_colors=True, export_texcoords=False); print('DONE')
