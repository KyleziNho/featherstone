#!/usr/bin/env python3
"""The little map on each mock test card, from the routes the game drives. Run after a route is exported again.
   python3 tools/route_cards.py            writes game/data/route-cards.json
   python3 tools/route_cards.py --check    only says whether it is up to date"""
import json, os, sys

DATA = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "game", "data")
OUT = os.path.join(DATA, "route-cards.json")


def thin(p, eps):
    """Douglas-Peucker without recursion."""
    keep, todo = {0, len(p) - 1}, [(0, len(p) - 1)]
    while todo:
        a, b = todo.pop()
        (ax, ay), (bx, by) = p[a], p[b]
        n = ((bx - ax) ** 2 + (by - ay) ** 2) ** 0.5
        far, at = 0.0, -1
        for i in range(a + 1, b):
            x, y = p[i]
            d = abs((bx - ax) * (y - ay) - (by - ay) * (x - ax)) / n if n > 1e-6 else ((x - ax) ** 2 + (y - ay) ** 2) ** 0.5
            if d > far: far, at = d, i
        if far > eps:
            keep.add(at)
            todo += [(a, at), (at, b)]
    return [p[i] for i in sorted(keep)]


def card(name):
    d = json.load(open(os.path.join(DATA, name + ".json")))
    p = [(q[0], q[1]) for q in d["paths"][0]["P"]]
    xs, ys = [q[0] for q in p], [q[1] for q in p]
    size = max(max(xs) - min(xs), max(ys) - min(ys))
    cx, cy = (max(xs) + min(xs)) / 2, (max(ys) + min(ys)) / 2
    pts = thin([((x - cx) / size, (y - cy) / size) for x, y in p], 0.012)
    return {"title": d["title"], "km": round(d["route"]["L"] / 1000, 1), "pts": [[round(x, 3), round(y, 3)] for x, y in pts]}


routes = json.load(open(os.path.join(DATA, "profile.json")))["routes"]
text = json.dumps({r: card(r) for r in routes}, separators=(",", ":")) + "\n"
if "--check" in sys.argv:
    same = os.path.exists(OUT) and open(OUT).read() == text
    print("ok   route cards" if same else "FAIL route cards are out of date: python3 tools/route_cards.py")
    sys.exit(0 if same else 1)
open(OUT, "w").write(text)
print(len(text), "bytes")
