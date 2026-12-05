"""Cyberfall fallback D: wrapper-gated still lower body in player_locomotion.animgraph (WolvenKit 9.1 JSON).

usage: python3 -I patch_graph.py <vanilla player_locomotion.animgraph.json> <out.json> [--var]
  --var: weights come from new graph float variables cyberfall_wallrun / cyberfall_wallrun_legs (animAnimVariableFloat,
         driven by SetAnimationParameterFloat) instead of anim wrappers; hips weight = var, legs weight = var + var_legs (set only one; AGMO_Add, the enum values seen in vanilla are Add/Subtract/Multiply/SafeDivide).

Inserts, between the graph's Root Output (vanilla HandleId 1) and the top body state machine (HandleId 2):

  Output(1) -> BO_hips -> BO_legs -> StateMachine(2)            (input chain, vanilla pose and motion pass through)
  BO_legs.override = SkFrameAnim('fall_loop', progress = const 0)  frozen frame 0, no events, no motion
  BO_legs.weight   = DampFloat(WrapperValue[cyberfall_wallrun | cyberfall_wallrun_legs])
  BO_legs.method   = BoneBranch: LeftUpLeg, RightUpLeg, legs_ik_A_master, the 8 root-parented Torso_*Leg_* IK/pole joints
  BO_hips.override = SkFrameAnim('fall_loop', progress = const 0)  (separate node: no shared pose node sampled twice)
  BO_hips.weight   = DampFloat(WrapperValue[cyberfall_wallrun])
  BO_hips.method   = BoneBranch: Torso_Hips_Offset_JNT (subtree: Offset, Driver, SpineDriver*, UpOffset; no spine/arms)

so cyberfall_wallrun = 1 holds legs + hips driver, cyberfall_wallrun_legs = 1 holds legs only (same split as
dev/asset-proto). Every added node is inserted into nodesToInit right after Output(1) (vanilla nodesToInit == the set of
animAnimNode_* reachable from Root via links, 1128 of 1128, parent-first). Root.nodes is left as vanilla ([Output(1)]). New HandleIds start at max(existing)+1. Node `id` stays 4294967295
like every vanilla node. Refuses anything but the vanilla shape."""
import copy, json, sys

WRAP_ALL = ['cyberfall_wallrun', 'cyberfall_wallrun_legs']
WRAP_HIPS = ['cyberfall_wallrun']
CLIP = 'fall_loop'
LEG_BRANCHES = ['LeftUpLeg', 'RightUpLeg', 'legs_ik_A_master',
                'Torso_LeftLeg_PoleVector_JNT', 'Torso_World_LeftLeg_PoleVector_JNT',
                'Torso_LeftLeg_Foot_IK_JNT', 'Torso_World_LeftLeg_Foot_IK_JNT',
                'Torso_RightLeg_PoleVector_JNT', 'Torso_World_RightLeg_PoleVector_JNT',
                'Torso_RightLeg_Foot_IK_JNT', 'Torso_World_RightLeg_Foot_IK_JNT']
HIP_BRANCHES = ['Torso_Hips_Offset_JNT']
RAMP_PER_S = 10.0  # 0 -> 1 in 0.1 s each way


def walk_handles(o, H):
    if isinstance(o, dict):
        if 'HandleId' in o:
            H[int(o['HandleId'])] = o['Data']
        for v in o.values():
            walk_handles(v, H)
    elif isinstance(o, list):
        for v in o:
            walk_handles(v, H)


def max_handle(o):
    m = -1
    if isinstance(o, dict):
        for k, v in o.items():
            m = max(m, int(v) if k in ('HandleId', 'HandleRefId') else max_handle(v))
    elif isinstance(o, list):
        for v in o:
            m = max(m, max_handle(v))
    return m


def cname(s):
    return {'$type': 'CName', '$storage': 'string', '$value': s}


def first_of(H, t, pred=lambda x: True):
    for h in sorted(H):
        if H[h]['$type'] == t and pred(H[h]):
            return H[h]
    raise SystemExit(f'no vanilla {t} template')


def strip_links(x):
    """template copy: keep scalar/vis fields, null every link so no vanilla handle is shared."""
    x = copy.deepcopy(x)
    for k, v in list(x.items()):
        if isinstance(v, dict) and v.get('$type') in ('animPoseLink', 'animFloatLink', 'animVectorLink', 'animIntLink',
                                                      'animBoolLink', 'animQuaternionLink'):
            x[k] = {'$type': v['$type'], 'node': None}
    return x


def main():
    src, dst = sys.argv[1], sys.argv[2]
    use_var = '--var' in sys.argv[3:]
    d = json.load(open(src, encoding='utf-8'))
    R = d['Data']['RootChunk']
    root_wrap = R['nodesToInit'][0]
    assert root_wrap['HandleId'] == '0' and root_wrap['Data']['$type'] == 'animAnimNode_Root'
    root = root_wrap['Data']
    out1 = root['nodes'][0]
    assert len(root['nodes']) == 1 and out1['HandleId'] == '1' and out1['Data']['$type'] == 'animAnimNode_Output', 'not vanilla Root'
    sm = out1['Data']['node']['node']
    assert sm['HandleId'] == '2' and sm['Data']['$type'] == 'animAnimNode_StateMachine', 'Output(1) no longer feeds SM(2)'
    H = {}
    walk_handles(d, H)
    for x in H.values():
        if x['$type'] == 'animAnimNode_WrapperValue' and any(n['$value'] in WRAP_ALL for n in x['wrapperNames']):
            raise SystemExit('graph already patched (cyberfall wrapper present)')
    n_nti = len(R['nodesToInit'])

    T_bo = first_of(H, 'animAnimNode_BlendOverride', lambda x: x['blendAllTracks'] == 1)
    T_sk = first_of(H, 'animAnimNode_SkFrameAnim')
    T_fc = first_of(H, 'animAnimNode_FloatConstant')
    T_wv = first_of(H, 'animAnimNode_WrapperValue')
    T_df = first_of(H, 'animAnimNode_DampFloat')
    T_fv = first_of(H, 'animAnimNode_FloatVariable')
    T_fm = first_of(H, 'animAnimNode_FloatMathOp')

    nid = [max_handle(d) + 1]
    added = []  # (handle, Data) of every new animAnimNode_*

    def new(data, is_node=True):
        h = nid[0]; nid[0] += 1
        if is_node:
            added.append((h, data))
        return {'HandleId': str(h), 'Data': data}

    def frozen_clip():
        sk = strip_links(T_sk)
        sk.update(animation=cname(CLIP), animLoopEventName=cname('None'), applyMotion=0, collectEvents=0,
                  isLooped=0, fireAnimLoopEvent=0, fireAnimEndOnceOnAnimEnd=0, clipFront=0, clipEnd=0,
                  clipFrontByEvent=cname('None'), clipEndByEvent=cname('None'), resume=0, convertToAdditive=0,
                  motionProvider=None, pushDataByTag=cname('None'), popDataByTag=cname('None'),
                  pushSafeCutTag=cname('None'), debugName=cname('None'))
        w = new(sk)
        fc = strip_links(T_fc); fc['value'] = 0
        sk['progressLink'] = {'$type': 'animFloatLink', 'node': new(fc)}
        return w

    def var_node(name):
        fv = strip_links(T_fv); fv['variableName'] = cname(name)
        return new(fv)

    def weight(names):
        if use_var:
            if len(names) == 1:
                wv_link = var_node(names[0])
            else:
                fm = strip_links(T_fm); fm['operationType'] = 'AGMO_Add'  # AGMO_Max not seen in vanilla; only one var is set at a time
                fm['firstInputNode'] = {'$type': 'animFloatLink', 'node': var_node(names[0])}
                fm['secondInputNode'] = {'$type': 'animFloatLink', 'node': var_node(names[1])}
                wv_link = new(fm)
            df = strip_links(T_df)
            df.update(defaultIncreaseSpeed=RAMP_PER_S, defaultDecreaseSpeed=RAMP_PER_S, defaultInitialValue=0,
                      startFromDefaultValue=1, rangeMin=0, rangeMax=1, wrapAroundRange=0)
            w = new(df)
            df['inputNode'] = {'$type': 'animFloatLink', 'node': wv_link}
            return w
        wv = strip_links(T_wv); wv.update(wrapperNames=[cname(n) for n in names], logicOp='AGLO_Or', oneMinus=0)
        df = strip_links(T_df)
        df.update(defaultIncreaseSpeed=RAMP_PER_S, defaultDecreaseSpeed=RAMP_PER_S, defaultInitialValue=0,
                  startFromDefaultValue=1, rangeMin=0, rangeMax=1, wrapAroundRange=0)
        w = new(df)
        df['inputNode'] = {'$type': 'animFloatLink', 'node': new(wv)}
        return w

    def override(bones, names, input_link):
        bo = strip_links(T_bo)
        bo.update(blendAllTracks=0, blendTrackMode='AGBT_Interpolate', bones=[], tracks=[],
                  getDeltaMotionFromOverride=0, timeWarpingEnabled=0, postProcess=None, syncMethod=None,
                  debugName=cname('None'))
        w = new(bo)
        bo['blendMethod'] = new({'$type': 'animPoseBlendMethod_BoneBranch', 'bones': [
            {'$type': 'animOverrideBlendBoneInfo',
             'transformIndex': {'$type': 'animTransformIndex', 'name': cname(b)}, 'weight': 1} for b in bones]},
            is_node=False)
        bo['inputNode'] = input_link
        bo['overrideInputNode'] = {'$type': 'animPoseLink', 'node': frozen_clip()}
        bo['weightNode'] = {'$type': 'animFloatLink', 'node': weight(names)}
        return w

    # SM(2) keeps its inline definition (Data) under the new inner override; serialization order changes, ids do not.
    bo_legs = override(LEG_BRANCHES, WRAP_ALL, {'$type': 'animPoseLink', 'node': sm})
    bo_hips = override(HIP_BRANCHES, WRAP_HIPS, {'$type': 'animPoseLink', 'node': bo_legs})
    out1['Data']['node'] = {'$type': 'animPoseLink', 'node': bo_hips}

    # nodesToInit: vanilla is preorder (0, 1, 2, ...). insert the new nodes right after Output(1), outer first.
    # parent-first like vanilla: hips group (outer) then legs group (inner), each BO, clip, const, damp, weight source.
    k = next(i for i, (_, x) in enumerate(added) if x is bo_hips['Data'])
    ordered = added[k:] + added[:k]
    refs = [{'HandleRefId': str(h)} for h, _ in ordered]
    i1 = next(i for i, x in enumerate(R['nodesToInit']) if x.get('HandleRefId') == '1')
    R['nodesToInit'][i1 + 1:i1 + 1] = refs
    # Root.nodes is NOT extended: vanilla Root.nodes = [Output(1)] only and omits SM(2), the other top-level node.

    if use_var:
        fl = R['variables']['Data']['floatVariables']
        tv = copy.deepcopy(fl[0]['Data'])
        for nm in WRAP_ALL:
            if any(v['Data']['name']['$value'] == nm for v in fl):
                raise SystemExit(f'variable {nm} exists')
            v = copy.deepcopy(tv); v.update(name=cname(nm), default=0, value=0, min=0, max=1, enableDebug=0)
            fl.append(new(v, is_node=False))
    assert len(R['nodesToInit']) == n_nti + len(added)
    json.dump(d, open(dst, 'w', encoding='utf-8'), indent=2)
    kinds = {}
    for _, x in added:
        kinds[x['$type']] = kinds.get(x['$type'], 0) + 1
    print(json.dumps({'added_nodes': len(added), 'by_type': kinds, 'handles': [h for h, _ in added],
                      'blend_methods': 2, 'nodesToInit': [n_nti, len(R['nodesToInit'])]}))


if __name__ == '__main__':
    main()
