"""Bus stop sign, TSRGD diagram 970 (Crown copyright, OGL): python3 -I make_bus.py 970.svg > ../../art/src/bus970.json
Flat outlines: [colour, [[x, y, ...], ...]], x 0..1.2 to the right, y 0..1 up."""
import re, sys, json
out = []
for tag in re.findall(r'<path[^>]*>', open(sys.argv[1]).read()):
    d = re.search(r'\sd="([^"]+)"', tag)[1]; col = re.search(r'fill:(#\w+)', tag)[1]; M = re.search(r'matrix\(([^)]+)\)', tag); M = [float(v) for v in M[1].split(',')] if M else [1, 0, 0, 1, 0, 0]
    T = re.findall(r'[A-Za-z]|-?[\d.]+(?:e-?\d+)?', d); i = 0; c = ''; x = y = 0; P = []; sub = []
    def n():
        global i; i += 1; return float(T[i - 1])
    while i < len(T):
        if T[i].isalpha(): c = T[i]; i += 1
        r = c.islower(); k = c.lower(); ox, oy = (x, y) if r else (0, 0)
        if k == 'z': P.append(sub); x, y = sub[0]; sub = []; continue
        if k == 'm':
            if sub: P.append(sub)
            x, y = ox + n(), oy + n(); sub = [(x, y)]; c = 'l' if r else 'L'; continue
        if not sub: sub = [(x, y)]
        if k == 'l': x, y = ox + n(), oy + n(); sub.append((x, y))
        elif k == 'h': x = ox + n(); sub.append((x, y))
        elif k == 'v': y = oy + n(); sub.append((x, y))
        elif k == 'c':
            a = [n() for _ in range(6)]; q = [(x, y)] + [(ox + a[j], oy + a[j + 1]) for j in (0, 2, 4)]
            for s in range(1, 5):
                t = s / 4; w = ((1 - t) ** 3, 3 * t * (1 - t) ** 2, 3 * t * t * (1 - t), t ** 3); sub.append(tuple(sum(w[m] * q[m][e] for m in range(4)) for e in (0, 1)))
            x, y = q[3]
        else: raise SystemExit('unknown path command ' + c)
    if sub: P.append(sub)
    R = []
    for p in P:
        o = []
        for q in p:
            q = (M[0] * q[0] + M[2] * q[1] + M[4], M[1] * q[0] + M[3] * q[1] + M[5]); q = (round((q[0] - 1.83) / 480, 4), round((q[1] - .57) / 480, 4))
            if not o or abs(q[0] - o[-1][0]) + abs(q[1] - o[-1][1]) > .0015: o.append(q)
        if len(o) > 1 and abs(o[0][0] - o[-1][0]) + abs(o[0][1] - o[-1][1]) < .0015: o.pop()
        if len(o) > 2: R.append([v for q in o for v in q])
    out.append(['black' if col == '#000000' else 'white', R])
print(json.dumps(out, separators=(',', ':')))
