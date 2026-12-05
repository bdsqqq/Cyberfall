"""validate a re-read patched player_locomotion.animgraph json against the vanilla json.

usage: python3 -I validate.py <vanilla.json> <patched_reread.json>
checks: (1) node count delta == 10 with the expected per-type delta; (2) every vanilla handle's Data is unchanged except
Output(1).node; (3) nodesToInit == set of animAnimNode_* reachable from Root (vanilla invariant) and parent-first order;
(4) the inserted chain Output(1) -> BO(hips) -> BO(legs) -> SM(2) with the expected wrappers, bones, clip and flags;
(5) no HandleRefId dangles. exits non-zero on any failure."""
import collections, json, sys

EXPECT = {'animAnimNode_BlendOverride': 2, 'animAnimNode_SkFrameAnim': 2, 'animAnimNode_FloatConstant': 2,
          'animAnimNode_DampFloat': 2, 'animAnimNode_WrapperValue': 2}


def load(p):
    d = json.load(open(p, encoding='utf-8'))
    H, refs = {}, []
    def walk(o):
        if isinstance(o, dict):
            if 'HandleId' in o:
                H[int(o['HandleId'])] = o['Data']
            if 'HandleRefId' in o:
                refs.append(int(o['HandleRefId']))
            for v in o.values():
                walk(v)
        elif isinstance(o, list):
            for v in o:
                walk(v)
    walk(d)
    return d, H, refs


def hid(link):
    n = link['node'] if 'node' in link else link
    if n is None:
        return None
    return int(n.get('HandleId', n.get('HandleRefId')))


def norm(o):
    """Data with nested handle definitions replaced by their id (so moving an inline definition does not count)."""
    if isinstance(o, dict):
        if 'HandleId' in o or 'HandleRefId' in o:
            return ('H', int(o.get('HandleId', o.get('HandleRefId'))))
        return {k: norm(v) for k, v in o.items()}
    if isinstance(o, list):
        return [norm(v) for v in o]
    return o


def reach_order(H):
    def links(o, acc):
        if isinstance(o, dict):
            if 'HandleId' in o or 'HandleRefId' in o:
                acc.append(int(o.get('HandleId', o.get('HandleRefId')))); return
            for v in o.values():
                links(v, acc)
        elif isinstance(o, list):
            for v in o:
                links(v, acc)
    seen, order, st = set(), [], [0]
    while st:
        h = st.pop()
        if h in seen:
            continue
        seen.add(h)
        if H[h]['$type'].startswith('animAnimNode_'):
            order.append(h)
        acc = []
        for k, v in H[h].items():
            if k == 'nodes':
                acc += [int(n.get('HandleId', n.get('HandleRefId'))) for n in v
                        if H[int(n.get('HandleId', n.get('HandleRefId')))]['$type'] == 'animAnimNode_Output']
            else:
                links(v, acc)
        st.extend(reversed(acc))
    return order


def main():
    vd, VH, _ = load(sys.argv[1])
    pd, PH, prefs = load(sys.argv[2])
    fails = []
    def check(ok, msg):
        print(('ok   ' if ok else 'FAIL ') + msg)
        if not ok:
            fails.append(msg)
    cv = collections.Counter(x['$type'] for x in VH.values() if x['$type'].startswith('animAnimNode_'))
    cp = collections.Counter(x['$type'] for x in PH.values() if x['$type'].startswith('animAnimNode_'))
    delta = {k: cp[k] - cv[k] for k in set(cv) | set(cp) if cp[k] != cv[k]}
    check(delta == EXPECT, f'node delta {sum(cp.values()) - sum(cv.values())} by type {delta}')
    check(len(PH) - len(VH) == 12, f'handle objects {len(VH)} -> {len(PH)} (10 nodes + 2 blend methods)')
    # WolvenKit renumbers handles on write (chunk order), so compare structurally: walk vanilla and patched RootChunk in
    # parallel, mapping vanilla handle -> patched handle; at vanilla Output(1).node descend through the two inserted
    # overrides (hips.inputNode -> legs.inputNode) and continue with the vanilla SM. nodesToInit compared as mapped sets.
    VR, PR = vd['Data']['RootChunk'], pd['Data']['RootChunk']
    vout1 = VR['nodesToInit'][0]['Data']['nodes'][0]
    m, diffs = {}, []
    def tgt(o):
        return int(o.get('HandleId', o.get('HandleRefId')))
    def par(a, b, path):
        if len(diffs) > 5:
            return
        if isinstance(a, dict) and ('HandleId' in a or 'HandleRefId' in a):
            if not (isinstance(b, dict) and ('HandleId' in b or 'HandleRefId' in b)):
                diffs.append(path); return
            va, pb = tgt(a), tgt(b)
            if va in m:
                if m[va] != pb: diffs.append(path + ['map']); 
                return
            m[va] = pb
            par(VH[va], PH[pb], path + [f'H{va}'])
            return
        if isinstance(a, dict):
            if not isinstance(b, dict) or set(a) != set(b):
                diffs.append(path); return
            for k in a:
                if k == 'nodesToInit':
                    continue
                if va_is_out1[0] is a and k == 'node':
                    bo_h = PH[tgt(b['node']['node'])]
                    bo_l = PH[tgt(bo_h['inputNode']['node'])]
                    par(a['node'], bo_l['inputNode'], path + ['node(through 2 overrides)'])
                    continue
                par(a[k], b[k], path + [k])
        elif isinstance(a, list):
            if not isinstance(b, list) or len(a) != len(b):
                diffs.append(path); return
            for i, (x, y) in enumerate(zip(a, b)):
                par(x, y, path + [i])
        elif a != b:
            diffs.append(path)
    va_is_out1 = [vout1['Data']]
    par(VR, PR, [])
    check(not diffs and len(m) == len(VH), f'vanilla graph preserved structurally under the overrides: '
          f'{len(m)}/{len(VH)} handles mapped, diffs {diffs[:3]}')
    vnti = {m[tgt(x)] for x in VR['nodesToInit']}
    pnti = {tgt(x) for x in PR['nodesToInit']}
    check(vnti <= pnti and len(pnti - vnti) == 10, f'nodesToInit = vanilla (mapped) + {len(pnti - vnti)} new')
    check(all(r in PH for r in prefs), 'no dangling HandleRefId')
    R = pd['Data']['RootChunk']
    nti = [int(x.get('HandleId', x.get('HandleRefId'))) for x in R['nodesToInit']]
    order = reach_order(PH)
    check(set(nti) == set(order) and len(nti) == len(set(nti)),
          f'nodesToInit == reachable nodes ({len(nti)} vs {len(order)})')
    pos = {h: i for i, h in enumerate(nti)}
    bad = []
    for h in order:
        for k, v in PH[h].items():
            if k.endswith('Node') or k in ('node', 'progressLink'):
                c = hid(v) if isinstance(v, dict) and 'node' in v else None
                if c is not None and pos.get(c, 1e9) < pos[h]:
                    bad.append((h, c))
    newh = pnti - vnti
    check(not [b for b in bad if b[0] in newh or b[1] in newh], f'new nodes parent-first in nodesToInit (vanilla itself has {len(bad)} child-before-parent pairs)')
    bo_h = PH[hid(PH[1]['node'])]
    bo_l = PH[hid(bo_h['inputNode'])]
    check(bo_h['$type'] == bo_l['$type'] == 'animAnimNode_BlendOverride', 'Output(1) -> BO -> BO')
    check(PH[hid(bo_l['inputNode'])]['$type'] == 'animAnimNode_StateMachine' and hid(bo_l['inputNode']) == m[2],
          'inner BO input is the vanilla top state machine')
    for nm, bo, wr, bones in (('hips', bo_h, ['cyberfall_wallrun'], ['Torso_Hips_Offset_JNT']),
                              ('legs', bo_l, ['cyberfall_wallrun', 'cyberfall_wallrun_legs'], None)):
        bm = PH[hid(bo['blendMethod'])]
        bn = [b['transformIndex']['name']['$value'] for b in bm['bones']]
        sk = PH[hid(bo['overrideInputNode'])]
        df = PH[hid(bo['weightNode'])]
        wv = PH[hid(df['inputNode'])]
        fc = PH[hid(sk['progressLink'])]
        check(bm['$type'] == 'animPoseBlendMethod_BoneBranch' and (bones is None or bn == bones), f'{nm}: BoneBranch {bn}')
        check(sk['$type'] == 'animAnimNode_SkFrameAnim' and sk['animation']['$value'] == 'fall_loop' and
              sk['applyMotion'] == 0 and sk['collectEvents'] == 0 and fc['value'] == 0,
              f'{nm}: SkFrameAnim fall_loop, progress const {fc["value"]}, applyMotion 0, collectEvents 0')
        check(wv['$type'] == 'animAnimNode_WrapperValue' and [n['$value'] for n in wv['wrapperNames']] == wr,
              f'{nm}: weight = DampFloat(rate {df["defaultIncreaseSpeed"]}/{df["defaultDecreaseSpeed"]}, '
              f'range {df["rangeMin"]}..{df["rangeMax"]}) <- WrapperValue {wr} {wv["logicOp"]}')
        check(bo['blendAllTracks'] == 0 and bo['getDeltaMotionFromOverride'] == 0, f'{nm}: blendAllTracks 0, no override motion')
    print('RESULT', 'PASS' if not fails else f'FAIL ({len(fails)})')
    sys.exit(1 if fails else 0)


if __name__ == '__main__':
    main()
