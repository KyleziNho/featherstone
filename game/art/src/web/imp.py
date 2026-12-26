# sets import options for every texture in art/tex, then the caller reimports
import glob,re,os
for f in glob.glob('/Users/kyle.osullivan/Featherstone/game/art/tex/*.import'):
    s=open(f).read(); n=os.path.basename(f); nor='_n.' in n; big='cluster' in n or 'decals' in n or 'screen' in n
    s=re.sub(r'compress/mode=\d','compress/mode='+('0' if big else '2'),s); s=re.sub(r'compress/high_quality=\w+','compress/high_quality=true' if '_ao' in n else 'compress/high_quality=false',s); s=re.sub(r'compress/normal_map=\d','compress/normal_map='+('1' if nor else '2'),s); s=re.sub(r'mipmaps/generate=\w+','mipmaps/generate=true',s); s=re.sub(r'detect_3d/compress_to=\d','detect_3d/compress_to=0',s); open(f,'w').write(s)
