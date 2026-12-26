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
# give-way lines: short dashes across the lane, against the give-way points in the data
for n in ['rio-10','rio-5','rio-8','rio-9']:
    d=json.load(open(f'game/data/{n}.json'));b=gzip.open(f'game/data/{n}.bin.gz').read();P=d['paths'][0]['P'];S=[0]
    for i in range(1,len(P)): S.append(S[-1]+math.hypot(P[i][0]-P[i-1][0],P[i][1]-P[i-1][1]))
    G=[]
    for q in d['route']['gives']:
        if q['kind']=='oncoming': continue
        i=min(range(len(S)),key=lambda k:abs(S[k]-q['s']));j=min(i+2,len(P)-1);G.append((q,P[i],math.atan2(P[j][0]-P[i][0],P[j][1]-P[i][1]),[]))
    for p in d['mesh']['parts']:
        if p['mat']!='paint': continue
        v=struct.unpack_from('<%df'%(p['nv']*3),b,p['p']);ix=struct.unpack_from('<%di'%p['ni'],b,p['i'])
        for q,c,a,out in G:
            for t in range(0,len(ix),3):
                x=sum(v[3*k] for k in ix[t:t+3])/3-c[0];y=sum(-v[3*k+2] for k in ix[t:t+3])/3-c[1]
                if abs(x)>8 or abs(y)>8: continue
                al=x*math.sin(a)+y*math.cos(a);la=x*math.cos(a)-y*math.sin(a)
                R=[((v[3*k]-c[0])*math.sin(a)+(-v[3*k+2]-c[1])*math.cos(a),(v[3*k]-c[0])*math.cos(a)-(-v[3*k+2]-c[1])*math.sin(a)) for k in ix[t:t+3]]
                D=max(math.dist(R[0],R[1]),math.dist(R[1],R[2]),math.dist(R[0],R[2]))
                if abs(al)<6 and abs(la)<1.2 and D<.75: out.append(round(al,2)) # a give-way dash is 0.6 by 0.2 m
    bad=[(q['s'],q['kind'],round(min(o,key=abs),1) if o else None) for q,c,a,o in G if not o or abs(min(o,key=abs))>0.8]
    print(n,'give-way lines:',len(G),'checked, not matching the paint:',bad)
