"""offline approximation of the patched graph's output at wrapper weight 1 (python3 -I simulate.py <asset-proto tools dir>).
locals of every bone in the two BoneBranch subtrees come from fall_loop frame 0, the rest from the input clip; then, like
player_base's FPP rig path (#3736), Hips is set to the model transform of Torso_Hips_Driver_GRP. Spine distribution by the rig
(#3730-3735) and all IK are NOT simulated, so spine/arm numbers are raw-hierarchy, an upper bound on the change."""
import sys, json
sys.path.insert(0, sys.argv[1])
import animbuf as AB, fk
root = '/tmp/cyberfall-anim-data/json'
LEG = ['LeftUpLeg', 'RightUpLeg', 'legs_ik_A_master', 'Torso_LeftLeg_PoleVector_JNT', 'Torso_World_LeftLeg_PoleVector_JNT',
       'Torso_LeftLeg_Foot_IK_JNT', 'Torso_World_LeftLeg_Foot_IK_JNT', 'Torso_RightLeg_PoleVector_JNT',
       'Torso_World_RightLeg_PoleVector_JNT', 'Torso_RightLeg_Foot_IK_JNT', 'Torso_World_RightLeg_Foot_IK_JNT']
HIP = ['Torso_Hips_Offset_JNT']
def clip(sex, setn, name):
    d = json.load(open(f'{root}/base/animations/player/{sex}/body/{setn}.anims.json'))
    e = [a for a in d['Data']['RootChunk']['animations'] if a['Data']['animation']['Data']['name']['$value'] == name][0]
    b = e['Data']['animation']['Data']['animBuffer']['Data']
    return AB.channels(AB.decode(b, AB.raw_bytes(b)))
def rng(vals):
    return 1000 * max(max(v[i] for v in vals) - min(v[i] for v in vals) for i in range(3))
for sex, rn in (('male', 'man'), ('female', 'woman')):
    rig = fk.Rig(f'{root}/characters/../base/characters/entities/player/player_{rn}_skeleton.rig.json'.replace('/characters/../', '/'))
    kids = {i: [j for j, p in enumerate(rig.parents) if p == i] for i in range(len(rig.names))}
    def sub(i):
        out = [i]
        for k in kids[i]: out += sub(k)
        return out
    src = clip(sex, 'player_exploration', 'fall_loop')
    for setn, name in (('player_locomotion', 'jump_sprint'), ('player_locomotion', 'fpp_sprint_0')):
        ch = clip(sex, setn, name)
        for variant, branches in (('off', []), ('legs', LEG), ('hold', LEG + HIP)):
            over_idx = {j for b in branches for j in sub(rig.I[b])}
            rows = {k: [] for k in ('LeftFoot', 'RightFoot', 'Hips', 'Spine3', 'LeftHand', 'RightHand')}
            for k in range(53):
                t = k / 52
                ov = {i: rig.local(src, i, 0.0) for i in over_idx}
                ms = rig.model(ch, t, ov)
                ov[rig.I['Hips']] = ms[rig.I['Torso_Hips_Driver_GRP']]  # FPP rig copy Driver -> Hips (Hips parent = Root)
                ms = rig.model(ch, t, ov)
                for n in rows: rows[n].append(ms[rig.I[n]][0])
            print(f'{sex:6} {name:12} {variant:4} ' + '  '.join(f'{n} {rng(v):4.0f}' for n, v in rows.items()) + '  (mm, max-axis range)')
