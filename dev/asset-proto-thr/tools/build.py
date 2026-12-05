"""build Cyberfall wallrun replacement animsets (WolvenKit json) from vanilla 2.5 player animsets.

usage: python3 -I build.py <json_root> <out_dir>                 (wallrun sets, unchanged)
       python3 -I build.py <json_root> <out_dir> thr [ease_s]    (AirThrusters trap sets cf_thr_{ma,wa})
  json_root = dir holding base/animations/player/... and base/characters/entities/player/*.rig.json (WolvenKit 9.1 json)

for every Ground fpp gait clip the graph samples (walk slow/fast, jog, sprint) and every Jump/jump + Jump/land clip
(jump_sprint and its siblings, see JUMP) it copies the vanilla entry (name,
duration, frames, events, float tracks, every arm/hand/spine/camera key byte for byte) and overwrites ONLY the
lower-body channels with one held frame of fall_loop (same rig, same body type), keeping each channel's key count
and key times. two variants:
  hold  (wrapper cyberfall_wallrun):      legs + leg IK controls + hips (Hips, Torso_Hips_Offset_JNT) held still.
                                          Root-space members shifted by (gait COG - fall COG) so the held hips sit
                                          under the gait's chest/camera instead of the fall clip's.
  legs  (wrapper cyberfall_wallrun_legs): legs + leg IK controls held still RELATIVE to the gait's hips driver;
                                          hips (and their bob) stay vanilla. diagnostic split of hips vs legs.
  thr   (wrapper cyberfall_thr):          the three AirThrusters clips (THR, from player_exploration.anims), `hold`
                                          logic. optional ease_s (default 0): over the first ease_s seconds of
                                          thrusters_start only, the held channels blend smoothstep from the vanilla
                                          thrusters_start value to the held value (keys added at every frame).
"""
import sys, os, json, copy, base64, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import animbuf as AB, fk

GAIT = ([f'fpp_walk_slow_{a}' for a in ('0', '045', '090', '135', '180', '225', '270', '315')] +
        [f'fpp_walk_fast_{a}' for a in ('0', '045', '090', '135', '180', '225', '270', '315')] +
        [f'fpp_jog_{a}' for a in ('0', '045', '090', '135', '180', '225', '270', '315')] +
        ['fpp_sprint_0', 'fpp_sprint_left', 'fpp_sprint_right'])
# Jump state (SM #1650): every clip its inner `jump` and `land` states sample (player_locomotion.sm_clips.txt L61-62,
# minus landing_* and the unextracted wallrun_prepose_*). jump_sprint is the one measured on the wallrun (c1); the
# siblings are picked by the same switches (speed <=5.4 -> jump_0, strafeYaw sector -> jump_90/180/270, idle -> jump_idle,
# fall>0 -> fall_jog, spatial flag -> jump_idle_climb_fail), so leaving them out lets the graph bypass the swap.
JUMP = ['jump_sprint', 'jump_0', 'jump_90', 'jump_180', 'jump_270', 'jump_idle', 'fall_jog', 'jump_idle_climb_fail']
CLIPS = GAIT + JUMP
# AirThrusters state (SM #2891, player_locomotion.sm_clips.txt L154-156): Startup/Loop/Recovery. HoverJump (SM #3248)
# samples the same three names, so the wrapper must stay off whenever vanilla could enter HoverJump or AirThrusters.
THR = ['thrusters_start', 'thrusters_loop', 'thrusters_end']
EASE_CLIP = 'thrusters_start'
SOURCE = 'fall_loop'
SOURCE_T = 0.0  # held frame (normalized); frame 0
LEGS = ['LeftUpLeg', 'RightUpLeg', 'LeftLeg', 'RightLeg', 'LeftFoot', 'RightFoot', 'LeftHeel', 'RightHeel', 'LeftToeBase', 'RightToeBase']
LEGIK = ['Torso_LeftLeg_PoleVector_JNT', 'Torso_World_LeftLeg_PoleVector_JNT', 'Torso_LeftLeg_Foot_IK_JNT', 'Torso_World_LeftLeg_Foot_IK_JNT',
         'Torso_RightLeg_PoleVector_JNT', 'Torso_World_RightLeg_PoleVector_JNT', 'Torso_RightLeg_Foot_IK_JNT', 'Torso_World_RightLeg_Foot_IK_JNT',
         'legs_ik_A_master', 'leg_left_ik', 'leg_right_ik']
HIPS = ['Hips']  # Torso_Hips_Offset_JNT is solved separately (see rebuild) so the rig's hips driver equals the held Hips
BODIES = (('ma', 'male', 'man'), ('wa', 'female', 'woman'))

def tcompose(a, b):
    (ap, aq), (bp, bq) = a, b
    v = fk.qrot(aq, bp)
    return ((ap[0]+v[0], ap[1]+v[1], ap[2]+v[2]), fk.qnorm(fk.qmul(aq, bq)))
def tinv(a):
    p, q = a; iq = fk.qconj(q); v = fk.qrot(iq, p)
    return ((-v[0], -v[1], -v[2]), iq)

def load_set(path):
    d = json.load(open(path))
    return d, {a['Data']['animation']['Data']['name']['$value']: a for a in d['Data']['RootChunk']['animations']}

def smooth(u):
    u = max(0.0, min(1.0, u)); return u*u*(3 - 2*u)

def rebuild(entry, rig, src_ch, variant, ease=0.0):
    A = entry['Data']['animation']['Data']; buf = A['animBuffer']['Data']
    raw = AB.raw_bytes(buf); k = AB.decode(buf, raw); ch = AB.channels(k)
    dur, nfr = buf['duration'], buf['numFrames']
    ease_tn = round(min(1.0, ease / dur) * 65535) if ease > 0 else 0
    I = rig.I; root_parented = {i for i, p in enumerate(rig.parents) if p == 0}
    names = LEGS + LEGIK + (HIPS if variant == 'hold' else [])
    target = {I[n] for n in names}
    cog, drv = I['Torso_COG_Control_JNT'], I['Torso_Hips_Driver_GRP']
    src_ms = rig.model(src_ch, SOURCE_T)
    src_local = {i: rig.local(src_ch, i, SOURCE_T) for i in target}
    src_drv_inv = tinv(src_ms[drv])
    cache = {}
    def gait_ms(t):
        if t not in cache: cache[t] = rig.model(ch, t)
        return cache[t]
    def value(c, idx, tn):
        t = tn / 65535.0
        p, q = src_local[idx]
        if idx in root_parented:
            if variant == 'hold':
                g = gait_ms(t)[cog][0]; s = src_ms[cog][0]
                p = (p[0] + g[0] - s[0], p[1] + g[1] - s[1], p[2] + g[2] - s[2])
            else:  # follow the gait's hips driver rigidly
                p, q = tcompose(gait_ms(t)[drv], tcompose(src_drv_inv, (p, q)))
        return q if c == 1 else p
    touched = 0
    for srcname in ('anim', 'raw', 'const'):
        out = []
        for c, idx, tn, v, pk in k[srcname]:
            if idx in target and c in (0, 1):
                out.append((c, idx, tn, value(c, idx, tn if srcname != 'const' else 0), None)); touched += 1
            else:
                out.append((c, idx, tn, v, pk))
        k[srcname] = out
    ease_times = set()
    if ease_tn:
        # re-key every held channel: one key per frame inside the window (blend vanilla -> held), the channel's vanilla
        # key times after it (held value; root-parented members follow the COG), and the end. rot -> anim, pos -> raw
        # (float; avoids the [-1,1] quantization range of anim keys for root-space positions).
        ease_times = {round(f / (nfr - 1) * 65535) for f in range(nfr) if round(f / (nfr - 1) * 65535) <= ease_tn} | {ease_tn}
        for c in (0, 1):
            for idx in sorted(target):
                vt = {round(e[0]*65535) for e in ch.get((c, idx), [])}
                times = sorted(ease_times | {t for t in vt if t > ease_tn} | {65535})
                keys = []
                for tn in times:
                    t = tn / 65535.0; hv = value(c, idx, tn)
                    vv = AB.sample(ch[(c, idx)], t) if (c, idx) in ch else (rig.refR[idx] if c == 1 else rig.refT[idx])
                    w = smooth(tn / ease_tn)
                    v = AB.nlerp(vv, hv, w) if c == 1 else tuple(a + (b - a)*w for a, b in zip(vv, hv))
                    keys.append((c, idx, tn, v, None))
                for s in ('anim', 'raw', 'const'):
                    k[s] = [e for e in k[s] if not (e[1] == idx and e[0] == c)]
                k['anim' if c == 1 else 'raw'] += keys
        k['anim'].sort(key=lambda e: (e[1], e[2], e[0])); k['raw'].sort(key=lambda e: (e[1], e[2], e[0]))
    if variant == 'hold':
        # FPP rig path copies Torso_Hips_Driver_GRP onto Hips. Some clips animate Torso_Hips_Control_GRP instead of
        # Torso_Hips_Offset_JNT, so solve Offset's local transform per key time for driver(model) == held Hips(model).
        off, drv_i, hp0 = I['Torso_Hips_Offset_JNT'], I['Torso_Hips_Driver_GRP'], I['Hips']
        chain = []
        j = drv_i
        while j > 0:
            chain.append(j); j = rig.parents[j]
        held0 = AB.channels(k)
        otimes = sorted({round(e[0]*65535) for (c, idx), keys in ch.items() if idx in chain and c in (0, 1) for e in keys}
                        | {round(e[0]*65535) for c in (0, 1) for e in held0.get((c, hp0), [])} | {0, 65535} | ease_times)
        def off_local(tn):
            t = tn / 65535.0
            ms = gait_ms(t)
            target = rig.local(held0, hp0, t)          # Hips parent = Root (identity)
            drv_local = rig.local(ch, drv_i, t)
            want_off_model = tcompose(target, tinv(drv_local))
            return rig.to_local(ms[rig.parents[off]], *want_off_model)
        for s in ('anim', 'raw', 'const'):
            k[s] = [e for e in k[s] if e[1] != off or e[0] not in (0, 1)]
        k['anim'] += [(1, off, tn, off_local(tn)[1], None) for tn in otimes]
        k['raw'] += [(0, off, tn, off_local(tn)[0], None) for tn in otimes]
        touched += 2*len(otimes)
        # Spine is the raw-hierarchy child of Hips: re-express it under the held Hips so its model-space transform (and
        # everything above it: chest, arms, hands, head) equals vanilla. Spine translation becomes keyed at the rotation times.
        # key it at the union of the vanilla Spine and Hips key times so interpolation does not leak into the upper body.
        sp, hp = I['Spine'], I['Hips']
        held = AB.channels(k)
        def spine_local(tn):
            t = tn / 65535.0
            hips_new = rig.local(held, hp, t)  # Hips parent is Root (identity const in every gait clip, checked)
            return rig.to_local(hips_new, *gait_ms(t)[sp])
        times = sorted({tn for (c, idx), keys in ch.items() if idx in (sp, hp) and c in (0, 1) for tn in
                        (round(e[0]*65535) for e in keys)} | {0, 65535} | ease_times)
        for s in ('anim', 'raw', 'const'):
            k[s] = [e for e in k[s] if e[1] != sp or e[0] not in (0, 1)]
        k['anim'] += [(1, sp, tn, spine_local(tn)[1], None) for tn in times]
        k['raw'] += [(0, sp, tn, spine_local(tn)[0], None) for tn in times]
        k['anim'].sort(key=lambda e: (e[1], e[2], e[0]))
        k['raw'].sort(key=lambda e: (e[1], e[2], e[0]))
        touched += 2*len(times)
    new = AB.encode(k)
    counts = {f: len(k[s]) for f, s in (('numAnimKeys', 'anim'), ('numAnimKeysRaw', 'raw'), ('numConstAnimKeys', 'const'))}
    return new, touched, counts

def main():
    root, out = sys.argv[1], sys.argv[2]
    thr = len(sys.argv) > 3 and sys.argv[3] == 'thr'
    ease = float(sys.argv[4]) if thr and len(sys.argv) > 4 else 0.0
    os.makedirs(out, exist_ok=True)
    report = []
    for short, sex, rigname in BODIES:
        rig = fk.Rig(f'{root}/base/characters/entities/player/player_{rigname}_skeleton.rig.json')
        _, loco = load_set(f'{root}/base/animations/player/{sex}/body/player_locomotion.anims.json')
        expl_doc, expl = load_set(f'{root}/base/animations/player/{sex}/body/player_exploration.anims.json')
        sb = expl[SOURCE]['Data']['animation']['Data']['animBuffer']['Data']
        src_ch = AB.channels(AB.decode(sb, AB.raw_bytes(sb)))
        plan = [('thr', 'hold', THR, expl)] if thr else [(v, v, CLIPS, loco) for v in ('hold', 'legs')]
        for tag, variant, clips, pool in plan:
            entries, chunks = [], []
            hid = 0; n = len(clips)
            for ci, clip in enumerate(clips):
                e = copy.deepcopy(pool[clip])
                data, touched, counts = rebuild(e, rig, src_ch, variant, ease if clip == EASE_CLIP else 0.0)
                A = e['Data']['animation']['Data']; buf = A['animBuffer']['Data']
                buf.update(counts)
                buf['fallbackFrameIndices'] = []
                buf['dataAddress'] = {'$type': 'animAnimDataAddress', 'fsetInBytes': 0, 'unkIndex': ci, 'zeInBytes': len(data)}
                b64 = base64.b64encode(data).decode()
                buf['tempBuffer'] = {'BufferId': str(n + ci), 'Flags': 0, 'Bytes': b64}
                chunks.append({'$type': 'animAnimDataChunk', 'buffer': {'BufferId': str(ci), 'Flags': 0, 'Bytes': b64}})
                entries.append(e)
                report.append((short, tag, clip, buf['duration'], buf['numFrames'], touched))
            # renumber HandleIds (deep, in document order)
            def renum(o):
                nonlocal hid
                if isinstance(o, dict):
                    if 'HandleId' in o: o['HandleId'] = str(hid); hid += 1
                    for v in o.values(): renum(v)
                elif isinstance(o, list):
                    for v in o: renum(v)
            for e in entries: renum(e)
            rc = {'$type': 'animAnimSet', 'animationDataChunks': chunks, 'animations': entries, 'cookingPlatform': 'PLATFORM_PC',
                  'fallbackAnimDataBuffer': None, 'fallbackAnimDescIndexes': [], 'fallbackAnimFrameDescs': [], 'fallbackDataAddresses': [],
                  'fallbackDataAddressIndexes': [], 'fallbackNumFloatTrackData': 0, 'fallbackNumPositionData': 0, 'fallbackNumRotationData': 0,
                  'rig': copy.deepcopy(expl_doc['Data']['RootChunk']['rig']), 'tags': {'$type': 'redTagList', 'tags': []}, 'version': 0}
            doc = {'Header': {'WolvenKitVersion': '9.1.0', 'WKitJsonVersion': '0.0.9', 'GameVersion': 2310, 'DataType': 'CR2W',
                              'ArchiveFileName': ''},
                   'Data': {'Version': 195, 'BuildVersion': 0, 'RootChunk': rc, 'EmbeddedFiles': []}}
            fn = f'{out}/cf_thr_{short}.anims.json' if thr else f'{out}/cf_wallrun_{variant}_{short}.anims.json'
            json.dump(doc, open(fn, 'w'), indent=1)
            print('wrote', fn, len(entries), 'clips')
    with open(f'{out}/build-report.tsv', 'w') as f:
        f.write('body\tvariant\tclip\tseconds\tframes\tkeys_overwritten\n')
        for r in report: f.write('%s\t%s\t%s\t%.4f\t%d\t%d\n' % r)

main()
