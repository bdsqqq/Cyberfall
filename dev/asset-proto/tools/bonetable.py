"""roundtrip-check and per-bone motion table for named clips.
usage: python3 -I bonetable.py <anims.json> <rig.json> clip [clip...]"""
import sys, os, json, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import animbuf as AB

def region(n):
    if n.startswith('Torso_fppCamera'): return 'camera'
    if n in ('Root', 'Trajectory', 'reference_joint'): return 'root'
    if n.startswith('Torso_Hips') or n == 'Hips' or n == 'Torso_COG_Control_JNT': return 'hips'
    if any(s in n for s in ('UpLeg', 'LeftLeg', 'RightLeg', 'Foot', 'Heel', 'ToeBase')) and 'IK' not in n and 'PoleVector' not in n: return 'legs'
    if n.startswith('leg_') or 'Leg_' in n or n == 'legs_ik_A_master': return 'leg_ik_ctrl'
    if n.startswith('arm_') or 'Arm_' in n or n.startswith('arms_') or n.startswith('weapon_'): return 'arm_ik_ctrl'
    if 'Hand' in n or 'Weapon' in n: return 'hands'
    if any(s in n for s in ('Shoulder', 'Arm', 'ForeArm')): return 'arms'
    if n.startswith('Spine') or n.startswith('Torso_Spine') or n.startswith('Torso_Chest'): return 'spine/chest'
    if n.startswith('Neck') or n == 'Head' or 'Eye' in n: return 'neck/head'
    return 'other'

def ang(a, b):
    d = abs(sum(x*y for x, y in zip(a, b)))
    return math.degrees(2*math.acos(min(1.0, d)))

def stats(keys, N=48):
    vals = [AB.sample(keys, s/(N-1)) for s in range(N)]
    if len(vals[0]) == 4:
        return max(ang(vals[0], v) for v in vals) if len(keys) > 1 else 0.0, 'deg'
    return max(math.dist(vals[0], v) for v in vals)*1000 if len(keys) > 1 else 0.0, 'mm'

def main():
    anims = json.load(open(sys.argv[1]))['Data']['RootChunk']
    rig = json.load(open(sys.argv[2]))['Data']['RootChunk']
    names = [b['$value'] for b in rig['boneNames']]
    tracks = [t['$value'] for t in rig['trackNames']]
    by = {a['Data']['animation']['Data']['name']['$value']: a for a in anims['animations']}
    for clip in sys.argv[3:]:
        A = by[clip]['Data']['animation']['Data']; buf = A['animBuffer']['Data']
        raw = AB.raw_bytes(buf); k = AB.decode(buf, raw)
        rt = AB.encode(k)
        print(f'## {clip}: {buf["duration"]:.4f}s frames {buf["numFrames"]} roundtrip {"EXACT" if rt == raw else "DIFF %d bytes" % sum(x != y for x, y in zip(rt, raw))}')
        ch = AB.channels(k)
        reg = {}
        for (c, idx), keys in ch.items():
            if c == 2: continue
            v, u = stats(keys)
            r = region(names[idx]) if idx < len(names) else 'extra'
            e = reg.setdefault(r, {'rot': [0, 0, 0.0, ''], 'pos': [0, 0, 0.0, '']})
            slot = e['rot' if c == 1 else 'pos']
            slot[0] += 1
            if v > (0.5 if u == 'deg' else 0.5):
                slot[1] += 1
                if v > slot[2]: slot[2], slot[3] = v, names[idx]
        for r in sorted(reg):
            e = reg[r]
            print(f'  {r:12s} rot keyed {e["rot"][0]:3d} moving {e["rot"][1]:3d} max {e["rot"][2]:6.1f} deg ({e["rot"][3]}) | pos keyed {e["pos"][0]:3d} moving {e["pos"][1]:3d} max {e["pos"][2]:6.1f} mm ({e["pos"][3]})')
        tk = {}
        for idx, t, val in k['track']: tk.setdefault(idx, []).append(val)
        print('  float tracks animated:', {tracks[i] if i < len(tracks) else i: (round(min(v), 3), round(max(v), 3)) for i, v in tk.items()} or 'none (all const)')
        print('  const tracks:', {tracks[i] if i < len(tracks) else i: round(v, 3) for i, t, v in k['ctrack']})
if __name__ == '__main__':
    main()
