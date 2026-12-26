# Takes the letter outlines and tile widths out of the official Transport alphabet drawings, once.   python3 make_transport.py <folder>
# <folder> holds TM1-3 and TH1-3 (Medium, Heavy) as tm1.pdf .. th3.pdf, from gov.uk "Traffic signs working drawings, Schedule 17"
# (Crown copyright, Open Government Licence v3.0). Output: transport.json, {m|h: {letter: [tile width, [outline x,y,...]]}} in stroke widths; a tile is 8 high.
import os, sys, re, zlib, json
def paths(fn):
    d=open(fn,'rb').read(); T=b''
    for m in re.finditer(rb'stream\r?\n',d):
        e=d.find(b'endstream',m.end())
        try: t=zlib.decompress(d[m.end():e])
        except Exception: continue
        if b'BDC' in t[:60]: break
        if re.search(rb'\d l\n',t): T+=t
    P=[];cur=None;st=[]
    for tok in T.split():
        try: st.append(float(tok)); continue
        except ValueError: pass
        o=tok.decode('latin1')
        if o=='m': cur=[tuple(st[-2:])]; P.append(cur)
        elif o=='l': cur.append(tuple(st[-2:]))
        elif o=='c':
            a=cur[-1];b,c,e=[tuple(st[-6:][i:i+2]) for i in (0,2,4)]
            for k in range(1,9):
                t=k/8;u=1-t;cur.append(tuple(u**3*a[i]+3*u*u*t*b[i]+3*u*t*t*c[i]+t**3*e[i] for i in(0,1)))
        elif o=='re':
            x,y,w,h=st[-4:];cur=[(x,y),(x+w,y),(x+w,y+h),(x,y+h),(x,y)];P.append(cur)
        elif o in('h','s'): 
            if cur: cur.append(cur[0])
        st=[]
    return P
# An outline comes in several pieces: join them end to end, and drop anything that never closes (dimension marks).
def join(L):
    seen=set(); M=[]
    for p in L: # some rows are drawn twice
        for a,b in zip(p,p[1:]):
            k=tuple(sorted([(round(a[0],1),round(a[1],1)),(round(b[0],1),round(b[1],1))]))
            if k not in seen and k[0]!=k[1]: seen.add(k); M.append([a,b])
    L=M; out=[]; gap=lambda a,b: abs(a[0]-b[0])+abs(a[1]-b[1])
    while L:
        c=L.pop(0)
        while True: # follow the nearest free end; the drawing leaves gaps of up to half a unit
            best=(gap(c[0],c[-1]) if len(c)>2 else 9,-1,0)
            for k,p in enumerate(L):
                for z in (0,1): best=min(best,(gap(p[-z],c[-1]),k,z))
            if best[0]>.9: break
            if best[1]<0: out.append(c); break
            p=L.pop(best[1]); c+=p[::-1] if best[2] else p
    return [[q for i,q in enumerate(c) if i==0 or gap(q,c[i-1])>.02] for c in out if len(c)>3]
ROW={'1':['ABCDEF','GHIJKLM','NOPQRST','UVWXYZ'],'2':['abcdefghi','jklmnopqr','stuvwxyz',"()&?.·:,’-′″/"],'3':['123456','7890£%']}
out={}
for w in 'mh':
    G={}
    for n in '123':
        P=[[(q[1],q[0]) for q in p] for p in paths(f'{sys.argv[1]}/t{w}{n}.pdf')]
        dotset=[p for p in P if len(p)==2 and abs(p[0][0]-p[1][0])+abs(p[0][1]-p[1][1])<1.2]
        dots=[((p[0][0]+p[1][0])/2,(p[0][1]+p[1][1])/2) for p in P if len(p)==2 and abs(p[0][0]-p[1][0])+abs(p[0][1]-p[1][1])<1.2]
        ys={}
        for x,y in dots: ys.setdefault(round(y*2)/2,[]).append(x)
        lines=sorted(y for y,v in ys.items() if len(v)>70)
        L=[]
        for y in lines:
            if not L or y-L[-1]>3: L.append(y)
        rows=[(a,b) for a in L for b in L if abs(b-a-68)<1.6]
        for (t,b),chars in zip(rows,ROW[n]):
            sw=(b-t)/8;col={}
            for x,y in dots:
                if t+3<y<b-3: col[round(x*2)/2]=col.get(round(x*2)/2,0)+1
            xs=[];
            for x in sorted(col):
                if sum(v for k,v in col.items() if abs(k-x)<=.6)>=12 and (not xs or x-xs[-1]>2): xs.append(x)
            tiles=list(zip(xs[::2],xs[1::2]))
            print(w+n,chars,len(tiles),[round((c-a)/sw,2) for a,c in tiles])
            for ch,(a,c) in zip(chars,tiles):
                g=join([p for p in P if p not in dotset and all(a-1.2*sw<q[0]<c+.6*sw and t-1.1*sw<q[1]<b+.5*sw for q in p) and a-.3*sw<=sum(q[0] for q in p)/len(p)<=c+.3*sw])
                G[ch]=[round((c-a)/sw,2),[[round(v,2) for q in p for v in ((q[0]-a)/sw,(q[1]-t)/sw)] for p in g]]
    out[w]=G; print(w,len(G),'empty',[k for k,v in G.items() if not v[1]])
json.dump(out,open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'transport.json'),'w'),ensure_ascii=False,separators=(',',':'))
