"""verify a rebuilt set (re-read from the packed archive) against vanilla, per clip.
usage: python3 -I verify_sets.py <tools_dir> <json_root> <reread_dir> <prev_json_dir>
  untouched : every non-target channel's packed key bytes (incl. float tracks) equal vanilla's
  model dev : max model-space deviation new vs vanilla per region (raw-hierarchy FK, 30 samples)
  held      : max motion over the clip of each held region (hold: model space; legs: relative to Torso_Hips_Driver_GRP)
  prev      : Ground clips byte-identical to the previous (27-clip) build"""
import sys, os, json, math, base64
sys.path.insert(0, sys.argv[1])
import animbuf as AB, fk
from bonetable import region
tools, root, rr, prev = sys.argv[1:5]
LEGS = ['LeftUpLeg', 'RightUpLeg', 'LeftLeg', 'RightLeg', 'LeftFoot', 'RightFoot', 'LeftHeel', 'RightHeel', 'LeftToeBase', 'RightToeBase']
LEGIK = ['Torso_LeftLeg_PoleVector_JNT', 'Torso_World_LeftLeg_PoleVector_JNT', 'Torso_LeftLeg_Foot_IK_JNT', 'Torso_World_LeftLeg_Foot_IK_JNT',
         'Torso_RightLeg_PoleVector_JNT', 'Torso_World_RightLeg_PoleVector_JNT', 'Torso_RightLeg_Foot_IK_JNT', 'Torso_World_RightLeg_Foot_IK_JNT',
         'legs_ik_A_master', 'leg_left_ik', 'leg_right_ik']
def clips(path):
    return {a['Data']['animation']['Data']['name']['$value']: a for a in json.load(open(path))['Data']['RootChunk']['animations']}
def dec(e):
    b = e['Data']['animation']['Data']['animBuffer']['Data']; raw = base64.b64decode(b['tempBuffer']['Bytes']) if 'tempBuffer' in b and b['tempBuffer'] else AB.raw_bytes(b)
    return b, AB.decode(b, raw)
def rel(a, b):
    (ap, aq), (bp, bq) = a, b; iq = fk.qconj(aq); d = fk.qrot(iq, (bp[0]-ap[0], bp[1]-ap[1], bp[2]-ap[2]))
    return d, fk.qmul(iq, bq)
bad = 0
for short, sex, rn in (('ma', 'male', 'man'), ('wa', 'female', 'woman')):
    rig = fk.Rig(f'{root}/base/characters/entities/player/player_{rn}_skeleton.rig.json')
    van = clips(f'{root}/base/animations/player/{sex}/body/player_locomotion.anims.json')
    for v in ('hold', 'legs'):
        new = clips(f'{rr}/cf_wallrun_{v}_{short}.anims.json')
        old = clips(f'{prev}/cf_wallrun_{v}_{short}.anims.json')
        held = {rig.I[n] for n in LEGS + LEGIK + (['Hips'] if v == 'hold' else [])}
        resolved = held | ({rig.I['Torso_Hips_Offset_JNT'], rig.I['Spine']} if v == 'hold' else set())
        print(f'\n## cf_wallrun_{v}_{short}: {len(new)} clips')
        print(f'  {"clip":22s} {"dur":>6s} {"evts":>4s} {"untouched":>10s} | model-space dev vs vanilla mm/deg: arms hands spine head camera | held motion: legs legIK hips(mm/deg) | prev')
        for c, e in new.items():
            b, k = dec(e); vb, vk = dec(van[c])
            pk = lambda kk, s: [x[4] for x in kk[s] if x[1] not in resolved or x[0] not in (0, 1)]
            same = all(sorted(pk(k, s)) == sorted(pk(vk, s)) for s in ('anim', 'raw', 'const')) and k['track'] == vk['track'] and k['ctrack'] == vk['ctrack']
            ev = len(e['Data']['events']['Data']['events']) == len(van[c]['Data']['events']['Data']['events'])
            meta = b['duration'] == vb['duration'] and b['numFrames'] == vb['numFrames'] and ev
            cn, cv = AB.channels(k), AB.channels(vk)
            dev = {}; hm = {}
            m0 = rig.model(cn, 0.0); drv = rig.I['Torso_Hips_Driver_GRP']
            for s in range(31):
                t = s / 30; a, bb = rig.model(cn, t), rig.model(cv, t)
                for i, nm in enumerate(rig.names):
                    r = region(nm)
                    d = (math.dist(a[i][0], bb[i][0]) * 1000, fk.qang(a[i][1], bb[i][1]))
                    g = dev.setdefault(r, [0, 0]); g[0] = max(g[0], d[0]); g[1] = max(g[1], d[1])
                    if i in held or nm == 'Hips':
                        if v == 'hold' or nm == 'Hips': x, x0 = a[i], m0[i]
                        else: x, x0 = rel(a[drv], a[i]), rel(m0[drv], m0[i])
                        if nm == 'Hips' and v == 'legs': continue
                        h = hm.setdefault('hips' if nm == 'Hips' else ('legik' if nm in LEGIK else 'legs'), [0, 0])
                        h[0] = max(h[0], math.dist(x[0], x0[0]) * 1000); h[1] = max(h[1], fk.qang(x[1], x0[1]))
            p = 'n/a'
            if c in old:
                p = 'same' if base64.b64decode(old[c]['Data']['animation']['Data']['animBuffer']['Data']['tempBuffer']['Bytes']) == base64.b64decode(b['tempBuffer']['Bytes']) else 'DIFF'
            f = lambda r: f'{dev.get(r, [0, 0])[0]:.2f}/{dev.get(r, [0, 0])[1]:.2f}'
            hh = lambda r: f'{hm[r][0]:.1f}/{hm[r][1]:.2f}' if r in hm else '(vanilla bob)'
            ok = same and meta and p != 'DIFF'
            bad += not ok
            print(f'  {c:22s} {b["duration"]:6.3f} {"ok" if ev else "BAD":>4s} {"bytes-eq" if same else "CHANGED":>10s} | {f("arms")} {f("hands")} {f("spine/chest")} {f("neck/head")} {f("camera")} | {hh("legs")} {hh("legik")} {hh("hips")} | {p}')
print('\nFAILURES', bad)
sys.exit(1 if bad else 0)
