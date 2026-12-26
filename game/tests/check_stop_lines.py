import json,math,gzip,struct,sys
# Run from the project root. <<< means the paint and the marked stopping place differ by over 1.2 m, or no paint was recognised.
# painted stop bars (0.15-0.45 m deep, over 1.8 m wide, square across the route) against the place the game says to stop
for n in ['rio-10','rio-5','rio-8','rio-9']:
    d=json.load(open(f'game/data/{n}.json'));b=gzip.open(f'game/data/{n}.bin.gz').read();P=d['paths'][0]['P'];st={}
    S=[0]
    for i in range(1,len(P)): S.append(S[-1]+math.hypot(P[i][0]-P[i-1][0],P[i][1]-P[i-1][1]))
    want=[]
    for q in d['route']['stops']:
        i=min(range(len(S)),key=lambda k:abs(S[k]-q['s'])); j=min(i+2,len(P)-1); a=math.atan2(P[j][0]-P[i][0],P[j][1]-P[i][1]); want.append((q,P[i],a,[]))
    for p in d['mesh']['parts']:
        if p['mat']!='paint': continue
        v=struct.unpack_from('<%df'%(p['nv']*3),b,p['p'])
        for k in range(0,p['nv']-3,4):
            Q=[(v[3*(k+m)],-v[3*(k+m)+2]) for m in range(4)]
            for q,c,a,out in want:
                R=[((x-c[0])*math.sin(a)+(y-c[1])*math.cos(a),(x-c[0])*math.cos(a)-(y-c[1])*math.sin(a)) for x,y in Q]
                if any(abs(r[0])>22 or abs(r[1])>9 for r in R): continue
                al=[r[0] for r in R];la=[r[1] for r in R]
                if .12<max(al)-min(al)<.75 and max(la)-min(la)>1.8 and min(la)<0.3 and max(la)>-0.3: out.append(round(sum(al)/4,1))
    for q,c,a,out in want:
        near=sorted(set(out),key=abs)[:3]; print(n,q['s'],'crossing' if q.get('cross') else 'junction','painted at',near,'' if near and abs(near[0])<1.2 else '<<<')
