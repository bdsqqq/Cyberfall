"""verify the re-read cf_thr_{ma,wa} sets against vanilla player_exploration.anims, per clip.
usage: python3 -I verify_thr.py <tools_dir> <json_root> <reread_dir> [ease_s]
  untouched : every channel outside the held set + Torso_Hips_Offset_JNT + Spine (incl. float tracks): packed key bytes == vanilla
  meta      : duration, frame count, event count + event payloads, motion extraction == vanilla
  model dev : max model-space deviation new vs vanilla per region (raw-hierarchy FK, 31 samples)
  held      : max motion over the clip of legs / leg-IK controls / Hips in model space (after the ease window, if any)
  entry     : max leg-joint deviation from vanilla at t=0 (the eased clip should be ~0) and from the held pose at t=0"""
import sys, os, json, math, base64
sys.path.insert(0, sys.argv[1])
import animbuf as AB, fk
from bonetable import region
tools, root, rr = sys.argv[1:4]
ease = float(sys.argv[4]) if len(sys.argv) > 4 else 0.0
LEGS = ['LeftUpLeg', 'RightUpLeg', 'LeftLeg', 'RightLeg', 'LeftFoot', 'RightFoot', 'LeftHeel', 'RightHeel', 'LeftToeBase', 'RightToeBase']
LEGIK = ['Torso_LeftLeg_PoleVector_JNT', 'Torso_World_LeftLeg_PoleVector_JNT', 'Torso_LeftLeg_Foot_IK_JNT', 'Torso_World_LeftLeg_Foot_IK_JNT',
         'Torso_RightLeg_PoleVector_JNT', 'Torso_World_RightLeg_PoleVector_JNT', 'Torso_RightLeg_Foot_IK_JNT', 'Torso_World_RightLeg_Foot_IK_JNT',
         'legs_ik_A_master', 'leg_left_ik', 'leg_right_ik']
def clips(path):
    return {a['Data']['animation']['Data']['name']['$value']: a for a in json.load(open(path))['Data']['RootChunk']['animations']}
def dec(e):
    b = e['Data']['animation']['Data']['animBuffer']['Data']; return b, AB.decode(b, AB.raw_bytes(b))
def strip(o):
    if isinstance(o, dict): return {k: strip(v) for k, v in o.items() if k != 'HandleId'}
    if isinstance(o, list): return [strip(v) for v in o]
    return o
bad = 0
for short, sex, rn in (('ma', 'male', 'man'), ('wa', 'female', 'woman')):
    rig = fk.Rig(f'{root}/base/characters/entities/player/player_{rn}_skeleton.rig.json'); I = rig.I
    van = clips(f'{root}/base/animations/player/{sex}/body/player_exploration.anims.json')
    new = clips(f'{rr}/cf_thr_{short}.anims.json')
    held = {I[n] for n in LEGS + LEGIK + ['Hips']}
    resolved = held | {I['Torso_Hips_Offset_JNT'], I['Spine']}
    legj = [I[n] for n in ('LeftLeg', 'RightLeg', 'LeftFoot', 'RightFoot', 'LeftToeBase', 'RightToeBase')]
    print(f'\n## cf_thr_{short}: {len(new)} clips {list(new)}')
    print(f'  {"clip":16s} {"dur":>6s} {"frm":>4s} {"meta":>4s} {"untouched":>10s} | model dev vs vanilla mm/deg: arms hands arm_ik spine head camera | held motion mm/deg: legs legIK hips | entry t=0: legs vs vanilla, vs held (mm)')
    for c, e in new.items():
        b, k = dec(e); vb, vk = dec(van[c])
        pk = lambda kk, s: [x[4] for x in kk[s] if x[1] not in resolved or x[0] not in (0, 1)]
        same = all(sorted(pk(k, s)) == sorted(pk(vk, s)) for s in ('anim', 'raw', 'const')) and k['track'] == vk['track'] and k['ctrack'] == vk['ctrack']
        A, VA = e['Data']['animation']['Data'], van[c]['Data']['animation']['Data']
        meta = (b['duration'] == vb['duration'] and b['numFrames'] == vb['numFrames'] and strip(e['Data'].get('events')) == strip(van[c]['Data'].get('events'))
                and strip(A.get('motionExtraction')) == strip(VA.get('motionExtraction')) and A.get('animationType') == VA.get('animationType'))
        cn, cv = AB.channels(k), AB.channels(vk)
        t0 = (ease / b['duration']) if (c == 'thrusters_start' and ease > 0) else 0.0
        dev, hm = {}, {}
        mref = rig.model(cn, min(1.0, t0))
        for s in range(31):
            t = s / 30; a, bb = rig.model(cn, t), rig.model(cv, t)
            for i, nm in enumerate(rig.names):
                r = region(nm)
                d = (math.dist(a[i][0], bb[i][0]) * 1000, fk.qang(a[i][1], bb[i][1]))
                g = dev.setdefault(r, [0, 0]); g[0] = max(g[0], d[0]); g[1] = max(g[1], d[1])
                if i in held and t >= t0 - 1e-9:
                    h = hm.setdefault('hips' if nm == 'Hips' else ('legik' if nm in LEGIK else 'legs'), [0, 0])
                    h[0] = max(h[0], math.dist(a[i][0], mref[i][0]) * 1000); h[1] = max(h[1], fk.qang(a[i][1], mref[i][1]))
        a0, v0 = rig.model(cn, 0.0), rig.model(cv, 0.0)
        hp = lambda m, j: tuple(m[j][0][x] - m[I['Hips']][0][x] for x in range(3))
        ev = max(math.dist(hp(a0, j), hp(v0, j)) for j in legj) * 1000
        eh = max(math.dist(hp(a0, j), hp(mref, j)) for j in legj) * 1000
        f = lambda r: f'{dev.get(r, [0, 0])[0]:.2f}/{dev.get(r, [0, 0])[1]:.2f}'
        hh = lambda r: f'{hm[r][0]:.1f}/{hm[r][1]:.2f}' if r in hm else '-'
        ok = same and meta
        bad += not ok
        print(f'  {c:16s} {b["duration"]:6.3f} {b["numFrames"]:4d} {"ok" if meta else "BAD":>4s} {"bytes-eq" if same else "CHANGED":>10s} | {f("arms")} {f("hands")} {f("arm_ik_ctrl")} {f("spine/chest")} {f("neck/head")} {f("camera")} | {hh("legs")} {hh("legik")} {hh("hips")} | {ev:.0f}, {eh:.0f}'
              + (f'  (held from t={t0*b["duration"]:.3f}s)' if t0 else ''))
print('\nFAILURES', bad)
sys.exit(1 if bad else 0)
