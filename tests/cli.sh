#!/bin/sh
# usage: tests/cli.sh [binary]
export TERROIR_TELEMETRY=0
HERE=$(realpath "$(dirname "$0")")
B=$(realpath "${1:-./terroir}"); T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; cd "$T"; fail=0
ok() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
code() { "$B" "$@" >o 2>&1; echo $?; }
for a in highlands coast steppe; do
  "$B" gen --archetype $a --size 6 --iterations 12 --out w_$a --look >o_$a
  ok "$a makes a world" 'grep -q "\"ok\":true" o_'$a' && [ -s w_'$a'/world.json ] && [ -s w_'$a'/layers/height.u16.z ] && [ -s w_'$a'/vectors/rivers.json ] && [ -s w_'$a'/preview.png ]'
done
ok "preview is an RGB png" 'python3 -c "
import struct;b=open(\"w_highlands/preview.png\",\"rb\").read();assert b[:8]==bytes([137,80,78,71,13,10,26,10]);w,h,bd,ct=struct.unpack(\">IIBB\",b[16:26]);assert ct==2 and bd==8 and w==h==188,(w,h,ct)"'
ok "rivers.json parses and has widths" 'python3 -c "
import json;d=json.load(open(\"w_highlands/vectors/rivers.json\"));r=d[\"rivers\"];assert len(r)>0 and all(len(p)==4 for x in r for p in x[\"pts\"]) and all(1<=x[\"order\"]<=9 for x in r)"'
ok "heights stay in the declared range" 'python3 -c "
import json,zlib,struct;w=json.load(open(\"w_highlands/world.json\"));b=zlib.decompress(open(\"w_highlands/layers/height.u16.z\",\"rb\").read());n=w[\"n\"];assert len(b)==n*n*2;v=struct.unpack(\"<%dH\"%(n*n),b);assert min(v)==0 and max(v)<=65535 and abs((w[\"h_max\"]-w[\"h_min\"])/65535-w[\"h_step\"])<1e-6 and w[\"h_step\"]>=0.25-1e-9,(min(v),max(v));assert w[\"height_max\"]>w[\"h_min\"]+50 and w[\"h_max\"]>=w[\"height_max\"]"'
"$B" gen --archetype highlands --size 6 --iterations 12 --out w_again >/dev/null
ok "deterministic (same seed, same bytes)" 'cmp -s w_highlands/layers/height.u16.z w_again/layers/height.u16.z && cmp -s w_highlands/vectors/rivers.json w_again/vectors/rivers.json && cmp -s w_highlands/layers/lakes.u8.z w_again/layers/lakes.u8.z'
"$B" gen --archetype highlands --size 6 --iterations 12 --seed 8 --out w_seed >/dev/null
ok "another seed, another world" '! cmp -s w_highlands/layers/height.u16.z w_seed/layers/height.u16.z'
ok "stats reload matches gen" 'python3 -c "
import json
g=json.load(open(\"o_highlands\"))[\"data\"][\"stats\"]
import subprocess,os
s=json.loads(subprocess.run([\"$B\",\"stats\",\"w_highlands\"],capture_output=True,text=True).stdout)[\"data\"][\"stats\"]
assert g[\"lakes\"]==s[\"lakes\"] and g[\"rivers\"][\"segments\"]>0 and abs(g[\"slope_deg\"][\"mean\"]-s[\"slope_deg\"][\"mean\"])<0.3 and abs(g[\"rivers\"][\"segments\"]-s[\"rivers\"][\"segments\"])<=max(3,g[\"rivers\"][\"segments\"]//20),(g[\"rivers\"][\"segments\"],s[\"rivers\"][\"segments\"])"'
ok "look rewrites the preview" '"$B" look w_highlands --out p2.png | grep -q "\"ok\":true" && [ -s p2.png ]'
ok "coast has a sea" 'python3 -c "
import json;s=json.load(open(\"o_coast\"))[\"data\"][\"stats\"];assert s[\"land_fraction\"]<0.95,s[\"land_fraction\"]"'
# climate and cover
ok "climate layers exist and have the right sizes" 'python3 -c "
import json,zlib
w=json.load(open(\"w_highlands/world.json\"));n=w[\"n\"]
def sz(f): return len(zlib.decompress(open(\"w_highlands/layers/\"+f,\"rb\").read()))
assert sz(\"landcover.u8.z\")==n*n and sz(\"climate_temp.u8.z\")==(n//4)**2 and sz(\"climate_precip.u8.z\")==(n//4)**2
assert sz(\"tree_conifer.u8.z\")==(n//2)**2 and sz(\"tree_broadleaf.u8.z\")==(n//2)**2
lc=zlib.decompress(open(\"w_highlands/layers/landcover.u8.z\",\"rb\").read());assert max(lc)<=11
assert w[\"climate\"][\"preset\"]==\"temperate\" and \"land_cover_percent\" in w[\"climate_stats\"]"'
ok "gen prints climate statistics" 'python3 -c "
import json;d=json.load(open(\"o_highlands\"))[\"data\"][\"climate\"];s=d[\"stats\"];assert 0<=s[\"forest_percent_of_land\"]<=100 and s[\"precipitation_mm\"][\"max\"]>s[\"precipitation_mm\"][\"min\"]"'
for l in landcover temp precip trees; do ok "look --layer $l" '"$B" look w_highlands --layer '$l' --out l_'$l'.png | grep -q "\"ok\":true" && [ -s l_'$l'.png ]'; done
"$B" gen --archetype highlands --size 6 --iterations 12 --climate arid --out w_arid >o_arid
ok "arid is drier than temperate" 'python3 -c "
import json;a=json.load(open(\"o_arid\"))[\"data\"][\"climate\"][\"stats\"][\"precipitation_mm\"][\"mean\"];t=json.load(open(\"o_highlands\"))[\"data\"][\"climate\"][\"stats\"][\"precipitation_mm\"][\"mean\"];assert a<t*0.5,(a,t)"'
"$B" gen --archetype highlands --size 6 --iterations 12 --climate boreal --out w_boreal >o_boreal
ok "boreal is colder than temperate" 'python3 -c "
import json;b=json.load(open(\"o_boreal\"))[\"data\"][\"climate\"][\"stats\"][\"temperature_c\"][\"mean\"];t=json.load(open(\"o_highlands\"))[\"data\"][\"climate\"][\"stats\"][\"temperature_c\"][\"mean\"];assert b<t-5,(b,t)"'
ok "unknown climate" '[ $(code gen --out x --climate moon) = 85 ]'
ok "bad wind" '[ $(code gen --out x --wind Q) = 85 ]'
ok "bad layer" '[ $(code look w_highlands --layer fog) = 85 ]'
# settlements and roads
ok "the same seed gives the same settlements and roads" 'cmp -s w_highlands/vectors/settlements.json w_again/vectors/settlements.json && cmp -s w_highlands/vectors/roads.json w_again/vectors/roads.json'
"$B" gen --archetype steppe --size 12 --iterations 12 --settlements dense --out w_dense >o_dense
"$B" gen --archetype steppe --size 12 --iterations 12 --settlements sparse --out w_sparse >o_sparse
ok "settlements, roads and bridges are written and consistent" 'python3 -c "
import json,zlib
w=json.load(open(\"w_dense/world.json\"));size=w[\"size_m\"]
s=json.load(open(\"w_dense/vectors/settlements.json\"))[\"settlements\"]
assert len(s)>=3 and all(0<=x[\"x\"]<=size and 0<=x[\"y\"]<=size for x in s) and all(x[\"kind\"] in (\"city\",\"town\",\"village\",\"hamlet\") for x in s)
assert len({x[\"name\"]+x[\"kind\"]+str(x[\"x\"]) for x in s})==len(s)
r=json.load(open(\"w_dense/vectors/roads.json\"))[\"roads\"]
assert len(r)>=1 and all(x[\"class\"] in (\"highway\",\"main\",\"secondary\",\"local\") and len(x[\"pts\"])>=2 and all(len(p)==3 for p in x[\"pts\"]) for x in r)
b=json.load(open(\"w_dense/vectors/bridges.json\"))[\"bridges\"]
assert all(0<=x[\"x\"]<=size and x[\"span\"]>0 and 0<=x[\"heading\"]<=360 for x in b)
n4=w[\"n\"]//4;m=zlib.decompress(open(\"w_dense/layers/roads.u8.z\",\"rb\").read());assert len(m)==n4*n4 and max(m)<=4"'
ok "settlement statistics are printed and stored" 'python3 -c "
import json;d=json.load(open(\"o_dense\"))[\"data\"][\"settlements\"];assert d[\"settlements\"][\"hamlet\"]>=0 and d[\"roads\"][\"count\"]>=1
w=json.load(open(\"w_dense/world.json\"));assert w[\"settlement_stats\"][\"roads\"][\"count\"]==d[\"roads\"][\"count\"]"'
# nav layer and candidates
ok "nav layer and candidates are written and consistent" 'python3 -c "
import json,zlib
w=json.load(open(\"w_dense/world.json\"));n=w[\"n\"];size=w[\"size_m\"]
nav=zlib.decompress(open(\"w_dense/layers/nav.u8.z\",\"rb\").read());assert len(nav)==n*n
assert all(not(v&2) or v&1 for v in nav[::97]), \"wheels implies foot\"
assert all(not(v&4) or v&1 for v in nav[::97])
c=json.load(open(\"w_dense/candidates.json\"));assert c[\"format\"]==\"terroir-candidates-0\" and \"nav_flags\" in c
for k in (\"chokepoints\",\"airfields\",\"resources\",\"starts\"): assert isinstance(c[k],list)
assert all(0<=x[\"x\"]<=size and 0<=x[\"y\"]<=size for k in (\"chokepoints\",\"airfields\",\"resources\") for x in c[k])
assert all(x[\"type\"] in (\"bridge\",\"junction\",\"pass\") for x in c[\"chokepoints\"])
assert all(x[\"width_class\"] in (\"narrow\",\"medium\",\"wide\") for x in c[\"chokepoints\"] if \"width_class\" in x)
assert w[\"candidates_summary\"][\"starts\"]==len(c[\"starts\"]) and w[\"nav_stats\"][\"foot_percent\"]>0"'
ok "same seed, same candidates" 'cmp -s w_highlands/candidates.json w_again/candidates.json && cmp -s w_highlands/layers/nav.u8.z w_again/layers/nav.u8.z'
# building lots
ok "lots are written, valid and consistent with the settlements" 'python3 -c "
import json,math
w=json.load(open(\"w_dense/world.json\"));size=w[\"size_m\"]
L=json.load(open(\"w_dense/vectors/lots.json\"))
assert L[\"format\"]==\"terroir-lots-0\" and L[\"units\"]==\"decimetres\" and len(L[\"programmes\"])==10
S={s[\"id\"]:s for s in json.load(open(\"w_dense/vectors/settlements.json\"))[\"settlements\"]}
tot=0
for e in L[\"settlements\"]:
    s=S[e[\"id\"]];assert e[\"kind\"]==s[\"kind\"]
    for x,y,wd,dp,rot,fl,pg in e[\"lots\"]:
        tot+=1;assert 0<=pg<=9 and fl>=1 and wd>0 and dp>0 and 0<=rot<360
        assert math.hypot(x/10-s[\"x\"],y/10-s[\"y\"])<=s[\"r\"]*1.25+60,(e[\"id\"],x/10,y/10)
        assert 0<=x/10<=size and 0<=y/10<=size
assert tot==w[\"lots_stats\"][\"lots\"] and tot>0"'
ok "main streets bend and links reach the roads (0.16.0)" 'python3 -c "
import json
L=json.load(open(\"w_dense/vectors/lots.json\"))
S=L[\"settlements\"]
assert all(\"main_streets\" in e and \"links\" in e for e in S)
big=[e for e in S if e[\"kind\"]!=\"hamlet\"]
assert big and all(len(e[\"main_streets\"])>=1 for e in big)
assert all(e[\"main_streets\"]==[] and e[\"links\"]==[] for e in S if e[\"kind\"]==\"hamlet\")
assert sum(len(e[\"links\"]) for e in big)>0
assert all(len(p)>=3 and all(len(q)==2 for q in p) for e in big for p in e[\"main_streets\"]+e[\"links\"])
"'
ok "same seed, same lots" 'cmp -s w_highlands/vectors/lots.json w_again/vectors/lots.json'
ok "every town has a church" 'python3 -c "
import json
L=json.load(open(\"w_dense/vectors/lots.json\"))[\"settlements\"]
for e in L:
    if e[\"kind\"] in (\"town\",\"city\",\"village\") and e[\"lots\"]: assert any(l[6]==8 for l in e[\"lots\"]),(e[\"id\"],e[\"kind\"])"'
# generic export
"$B" export w_dense --out x_dense --tile 65 >o_export
ok "export writes tiles, masks, geojson and a manifest" 'grep -q "\"ok\":true" o_export && [ -s x_dense/export.json ] && [ -s x_dense/geojson/rivers.geojson ] && [ -s x_dense/masks/landcover.png ] && ls x_dense/heightmaps/*.png >/dev/null'
ok "heightmap tiles are 16-bit, share their edges bit for bit, and equal the stored heights" 'python3 -c "
import struct,zlib,json,glob
def rd(p):
    b=open(p,\"rb\").read();assert b[:8]==bytes([137,80,78,71,13,10,26,10]);w,h,bd,ct=struct.unpack(\">IIBB\",b[16:26]);assert (bd,ct)==(16,0)
    i=8;idat=b\"\"
    while i<len(b):
        L,=struct.unpack(\">I\",b[i:i+4]);t=b[i+4:i+8]
        if t==b\"IDAT\":idat+=b[i+8:i+8+L]
        i+=12+L
    raw=zlib.decompress(idat);return w,h,[struct.unpack(\">%dH\"%w,raw[y*(w*2+1)+1:(y+1)*(w*2+1)]) for y in range(h)]
m=json.load(open(\"x_dense/export.json\"));T=m[\"heightmaps\"];assert T[\"tile_cells\"]==65 and T[\"bits\"]==16
w=json.load(open(\"w_dense/world.json\"));n=w[\"n\"];full=struct.unpack(\"<%dH\"%(n*n),zlib.decompress(open(\"w_dense/layers/height.u16.z\",\"rb\").read()))
_,_,a=rd(\"x_dense/heightmaps/height_0_0.png\");_,_,b=rd(\"x_dense/heightmaps/height_0_1.png\");_,_,c=rd(\"x_dense/heightmaps/height_1_0.png\")
assert all(a[y][-1]==b[y][0] for y in range(65)) and a[-1]==c[0]
assert all(a[y][x]==full[y*n+x] for y in range(0,65,7) for x in range(0,65,7))
assert T[\"metres_at_65535\"]>T[\"metres_at_0\"]"'
ok "geojson is valid and north-up" 'python3 -c "
import json
w=json.load(open(\"w_dense/world.json\"));size=w[\"size_m\"]
for f in (\"rivers\",\"roads\",\"settlements\",\"bridges\"):
    d=json.load(open(\"x_dense/geojson/\"+f+\".geojson\"));assert d[\"type\"]==\"FeatureCollection\" and len(d[\"features\"])>=0
s=json.load(open(\"w_dense/vectors/settlements.json\"))[\"settlements\"];g=json.load(open(\"x_dense/geojson/settlements.geojson\"))[\"features\"]
assert len(s)==len(g) and abs(g[0][\"geometry\"][\"coordinates\"][1]-(size-s[0][\"y\"]))<0.2"'
ok "export refuses a bad tile size and a missing world" '[ $(code export w_dense --out y --tile 8) = 85 ] && [ $(code export nothing --out y) = 92 ] && [ $(code export w_dense) = 80 ]'
# pack and unpack
"$B" pack w_dense --out p_dense.trk >o_pack
"$B" unpack p_dense.trk --out u_dense >o_unpack
ok "pack then unpack restores every file byte for byte" 'grep -q "\"ok\":true" o_pack && grep -q "\"ok\":true" o_unpack && for f in $(cd w_dense && find . -type f ! -name preview.png | sort); do cmp -s w_dense/$f u_dense/$f || exit 1; done'
ok "a pack is much smaller than the folder" 'python3 -c "
import json,os;d=json.load(open(\"o_pack\"))[\"data\"];assert d[\"ratio\"]<0.75 and os.path.getsize(\"p_dense.trk\")==d[\"bytes\"],d"'
ok "a pack of the same world is the same bytes" '"$B" pack w_dense --out p2_dense.trk >/dev/null && cmp -s p_dense.trk p2_dense.trk'
ok "unpack refuses a non-pack and a missing file" 'printf "nope nope nope nope" > junk.trk; [ $(code unpack junk.trk --out z) = 85 ] && [ $(code unpack missing.trk --out z) = 92 ]'
ok "cities have avenues and every block street is a real segment" 'python3 -c "
import json
L=json.load(open(\"w_dense/vectors/lots.json\"))[\"settlements\"]
c=[e for e in L if e[\"kind\"]==\"city\"]
if c: assert len(c[0][\"avenues\"])==2 and c[0][\"avenue_w\"]>c[0][\"street_w\"]
for e in L:
    if e[\"kind\"] in (\"town\",\"city\",\"village\") and e[\"lots\"]: assert len(e[\"streets\"])>0
    for s in e[\"streets\"]: assert len(s)==4"'
ok "look --settlement draws a close-up and rejects bad names" '"$B" look w_dense --settlement town --size 300 --out sc.png | grep -q "\"settlement\"" && [ -s sc.png ] && python3 -c "
import struct;b=open(\"sc.png\",\"rb\").read();w,h,bd,ct=struct.unpack(\">IIBB\",b[16:26]);assert (w,h,ct)==(300,300,2)" && [ $(code look w_dense --settlement nowhere) = 92 ] && [ $(code look w_dense --settlement town --size 50) = 85 ]'
ok "names: unique settlements, every settlement has a sector and region, streets name every segment, indexes in range" 'python3 -c "
import json,zlib
d=\"w_dense/\";n=json.load(open(d+\"vectors/names.json\"));assert n[\"format\"]==\"terroir-names-0\"
s=json.load(open(d+\"vectors/settlements.json\"))[\"settlements\"];names=[x[\"name\"] for x in s];assert len(set(names))==len(names)
L=json.load(open(d+\"vectors/lots.json\"))[\"settlements\"];R=json.load(open(d+\"vectors/rivers.json\"))[\"rivers\"];RD=json.load(open(d+\"vectors/roads.json\"))[\"roads\"];BR=json.load(open(d+\"vectors/bridges.json\"))[\"bridges\"]
assert len(n[\"settlements\"])==len(s)
for i,e in enumerate(n[\"settlements\"]):
    assert e[\"id\"]==\"s\"+str(1000+i) and len(e[\"sector\"])>=2 and e[\"region\"]>=0
    if \"streets\" in e:
        assert len(e[\"streets\"][\"of\"])==len(L[i][\"streets\"]); assert all(-1<=k<len(e[\"streets\"][\"names\"]) for k in e[\"streets\"][\"of\"])
assert all(0<=r[\"index\"]<len(R) for r in n[\"rivers\"]) and all(0<=r[\"index\"]<len(RD) for r in n[\"roads\"]) and all(0<=r[\"index\"]<len(BR) for r in n[\"bridges\"])
assert len(n[\"regions\"])>=1 and all(p[\"name\"] for p in n[\"peaks\"])
w=json.load(open(d+\"world.json\"));n4=w[\"n\"]//4;m=zlib.decompress(open(d+\"layers/regions.u8.z\",\"rb\").read());assert len(m)==n4*n4 and max(m)<=len(n[\"regions\"])"'
ok "names verb rewrites the same file gen made, and is refused on a missing world" 'cp w_dense/vectors/names.json nm_before.json && "$B" names w_dense >/dev/null && cmp -s nm_before.json w_dense/vectors/names.json && [ $(code names nowhere) = 92 ] && [ $(code names) = 80 ]'
ok "roads are smooth curves (few grid-direction runs), bridges sit on road vertices, no gap over 250 m" 'python3 -c "
import json,math
d=\"w_dense/vectors/\";R=json.load(open(d+\"roads.json\"))[\"roads\"];B=json.load(open(d+\"bridges.json\"))[\"bridges\"]
tot=art=0;gap=0
for r in R:
    P=r[\"pts\"]
    for i in range(len(P)-1):
        dx=P[i+1][0]-P[i][0];dy=P[i+1][1]-P[i][1];l=math.hypot(dx,dy);tot+=l;gap=max(gap,l)
        a=math.degrees(math.atan2(dy,dx))%45
        if l>100 and min(a,45-a)<2: art+=l
assert tot>0 and art/tot<0.35, art/tot
assert gap<=250, gap
vs=set((round(p[0],1),round(p[1],1)) for r in R for p in r[\"pts\"])
assert all((round(b[\"x\"],1),round(b[\"y\"],1)) in vs for b in B)
assert all(len(p)==3 for r in R for p in r[\"pts\"])"'
ok "tree cover is clumped: the stats report the sparse-cell share and it is small where there are trees" 'python3 -c "
import json
w=json.load(open(\"w_dense/world.json\"));c=w[\"climate_stats\"]
assert \"sparse_tree_cells_percent_of_tree_cells\" in c and \"tree_cells_percent\" in c
if c[\"tree_cells_percent\"]>3: assert c[\"sparse_tree_cells_percent_of_tree_cells\"]<30, c
w2=json.load(open(\"w_highlands/world.json\"))[\"climate_stats\"]
if w2[\"tree_cells_percent\"]>3: assert w2[\"sparse_tree_cells_percent_of_tree_cells\"]<30, w2"'
ok "dense has more settlements than sparse" 'python3 -c "
import json
def n(f):
    s=json.load(open(f))[\"data\"][\"settlements\"][\"settlements\"];return s[\"town\"]+s[\"village\"]+s[\"hamlet\"]+s[\"city\"]
assert n(\"o_dense\")>n(\"o_sparse\"),(n(\"o_dense\"),n(\"o_sparse\"))"'
ok "bad settlement density" '[ $(code gen --out x --settlements crowded) = 85 ]'
ok "archetypes lists three" '"$B" archetypes | python3 -c "import json,sys;assert len(json.load(sys.stdin)[\"data\"])==3"'
ok "unknown verb" '[ $(code frob) = 80 ]'
# gen --heights: a user-supplied ESRI ASCII elevation grid (0.17.0)
python3 -c "
import math
nc=nr=120;cs=100.0
rows=[]
for r in range(nr):
    y=(nr/2-(r+0.5))*cs
    rows.append(' '.join('%.2f'%(0.05*y+0.02*((c+0.5-nc/2)*cs)+200) for c in range(nc)))
open('tilt.asc','w').write('ncols 120\nnrows 120\nxllcorner 0\nyllcorner 0\ncellsize 100\nNODATA_value -9999\n'+'\n'.join(rows)+'\n')"
"$B" gen --heights tilt.asc --size 8 --cell 64 --out w_dem --settlements sparse >o
ok "gen --heights keeps the elevations and the orientation (north is up)" 'python3 -c "
import zlib,struct,json
w=json.load(open(\"w_dem/world.json\"));n=w[\"n\"];cell=w[\"cell_m\"];hm=w[\"h_min\"]
v=struct.unpack(\"<%dH\"%(n*n),zlib.decompress(open(\"w_dem/layers/height.u16.z\",\"rb\").read()))
side=n*cell
f=lambda x,y:0.05*y+0.02*x+200
e=max(abs(hm+v[j*n+i]*w[\"h_step\"]-f((i+0.5)*cell-side/2,(j+0.5)*cell-side/2)) for i in range(3,n,17) for j in range(3,n,17))
assert e<1.0,e
assert w[\"iterations\"]==0
"'
"$B" gen --heights tilt.asc --cell 64 --out w_dem2 --settlements sparse >o
ok "gen --heights sizes the world to the grid by default" 'python3 -c "
import json;w=json.load(open(\"w_dem2/world.json\"));assert abs(w[\"size_m\"]-12000)<=64,w[\"size_m\"]"'
"$B" gen --heights tilt.asc --size 8 --cell 64 --out w_dem3 --settlements sparse >/dev/null
ok "gen --heights is deterministic" 'cmp -s w_dem/layers/height.u16.z w_dem3/layers/height.u16.z && cmp -s w_dem/vectors/roads.json w_dem3/vectors/roads.json'
ok "gen --heights: a world bigger than the grid, a missing file, a non-grid, and degrees are input errors" '[ $(code gen --heights tilt.asc --size 20 --out x1) = 85 ] && [ $(code gen --heights nothing.asc --out x2) = 92 ] && echo hello > bad.asc && [ $(code gen --heights bad.asc --out x3) = 85 ] && sed "s/cellsize 100/cellsize 0.001/" tilt.asc > deg.asc && [ $(code gen --heights deg.asc --size 2 --out x4) = 85 ]'
ok "no building lies across a street or an avenue (0.18.0), and every town has its church" 'python3 -c "
import json,math
L=json.load(open(\"w_dense/vectors/lots.json\"))[\"settlements\"];S=json.load(open(\"w_dense/vectors/settlements.json\"))[\"settlements\"]
def seg(px,py,x0,y0,x1,y1):
    dx,dy=x1-x0,y1-y0;l2=dx*dx+dy*dy;t=0 if l2==0 else max(0,min(1,((px-x0)*dx+(py-y0)*dy)/l2))
    return math.hypot(px-(x0+t*dx),py-(y0+t*dy))
bad=0;towns=0
for e,s in zip(L,S):
    if s[\"kind\"]==\"hamlet\": continue
    st=[((a/10,b/10,c/10,d/10),e[\"street_w\"]/2) for a,b,c,d in e[\"streets\"]]+[((a/10,b/10,c/10,d/10),e[\"avenue_w\"]/2) for a,b,c,d in e[\"avenues\"]]
    for l in e[\"lots\"]:
        x,y,w,dp,rot,fl,pr=l;x/=10;y/=10;w/=10;dp/=10
        th=math.radians(rot);ux,uy=math.cos(th),math.sin(th)
        pts=[(x+a*w/2*ux-b*dp/2*uy,y+a*w/2*uy+b*dp/2*ux) for a in (-1,0,1) for b in (-1,0,1)]
        cand=[q for q in st if min(q[0][0],q[0][2])-60<x<max(q[0][0],q[0][2])+60 and min(q[0][1],q[0][3])-60<y<max(q[0][1],q[0][3])+60]
        if any(seg(p[0],p[1],*q[0])<q[1]-1.0 for p in pts for q in cand): bad+=1
assert bad==0,bad
"'
ok "gen needs --out" '[ $(code gen --size 4) = 80 ]'
ok "unknown flag" '[ $(code gen --out x --nope 1) = 80 ]'
ok "unknown archetype" '[ $(code gen --out x --archetype moon) = 85 ]'
ok "size out of range" '[ $(code gen --out x --size 500) = 85 ]'
ok "cell out of range" '[ $(code gen --out x --cell 1) = 85 ]'
ok "look of a missing world" '[ $(code look nothing) = 92 ]'
ok "stats of a missing world" '[ $(code stats nothing) = 92 ]'
ok "measure needs --n" '[ $(code measure nothing.f32) = 80 ]'
ok "measure of a missing file" '[ $(code measure nothing.f32 --n 32) = 92 ]'
ok "VERB --help prints that verb, exit 0" '"$B" gen --help | grep -q "^terroir gen " && "$B" gen --seed 3 -h | grep -q "^  --heights" && "$B" look --help | grep -q "^terroir look DIR" && ! "$B" look --help | grep -q "^terroir gen" && "$B" unpack --help | grep -q "^terroir pack" && "$B" update --help | grep -q update && ! "$B" nope --help >/dev/null'
ok "guide and help-json are JSON" '"$B" guide | python3 -m json.tool >/dev/null && "$B" help-json | python3 -m json.tool >/dev/null && "$B" guide --human | grep -q "terroir gen"'
ok "version is JSON" '"$B" version | python3 -c "import json,sys;assert json.load(sys.stdin)[\"tool\"]==\"terroir\""'
python3 "$HERE/telemetry.py" "$B" || fail=1
exit $fail
