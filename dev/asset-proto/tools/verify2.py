"""per-frame model-space deviation (new vs vanilla) per region, raw hierarchy FK (no Maya rig solve).
usage: python3 -I verify2.py <json_root> <built.anims.json> <male|female>"""
import sys, os, json, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import animbuf as AB, fk
from bonetable import region
root, built, sex = sys.argv[1:4]
rig = fk.Rig(f'{root}/base/characters/entities/player/player_{"man" if sex == "male" else "woman"}_skeleton.rig.json')
van = {a['Data']['animation']['Data']['name']['$value']: a for a in json.load(open(f'{root}/base/animations/player/{sex}/body/player_locomotion.anims.json'))['Data']['RootChunk']['animations']}
new = json.load(open(built))['Data']['RootChunk']
agg = {}
for e in new['animations']:
    n = e['Data']['animation']['Data']['name']['$value']
    B = e['Data']['animation']['Data']['animBuffer']['Data']; VB = van[n]['Data']['animation']['Data']['animBuffer']['Data']
    cn = AB.channels(AB.decode(B, AB.raw_bytes(B))); cv = AB.channels(AB.decode(VB, AB.raw_bytes(VB)))
    for s in range(30):
        a, b = rig.model(cn, s/30), rig.model(cv, s/30)
        for i, nm in enumerate(rig.names):
            r = region(nm); d = math.dist(a[i][0], b[i][0])*1000; q = fk.qang(a[i][1], b[i][1])
            g = agg.setdefault(r, [0, 0, ''])
            if d > g[0]: g[0], g[2] = d, f'{nm}@{n}'
            g[1] = max(g[1], q)
print(os.path.basename(built), "max per-frame model-space deviation from vanilla, all %d clips x 30 samples:" % len(new["animations"]))
for r in sorted(agg): print(f'  {r:12s} {agg[r][0]:8.2f} mm {agg[r][1]:7.2f} deg  (worst {agg[r][2]})')
