"""Turns points clicked on a photo.mjs picture into lat,lon for fixes.json.
python3 game/tools/trace_photo.py <lat,lon of the picture centre> <size m> x,y x,y ..."""
import sys
def ll(c, m, p): return [round(c[0] + (380 - p[1]) / 760 * m / 111132, 7), round(c[1] + (p[0] - 380) / 760 * m / 67550, 7)]
if __name__ == '__main__':
    c = tuple(map(float, sys.argv[1].split(','))); print([ll(c, float(sys.argv[2]), tuple(map(float, a.split(',')))) for a in sys.argv[3:]])
