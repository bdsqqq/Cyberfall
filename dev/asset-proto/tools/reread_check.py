"""compare built json against json re-serialized from the packed+unpacked cr2w. exit 1 on any mismatch."""
import sys, os, json, base64
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import animbuf as AB
built, reread = sys.argv[1], sys.argv[2]
bad = 0
for v in ('hold', 'legs'):
    for s in ('ma', 'wa'):
        a = json.load(open(f'{built}/cf_wallrun_{v}_{s}.anims.json'))['Data']['RootChunk']
        b = json.load(open(f'{reread}/cf_wallrun_{v}_{s}.anims.json'))['Data']['RootChunk']
        ok = len(a['animations']) == len(b['animations']) and a['rig'] == b['rig']
        for ea, eb in zip(a['animations'], b['animations']):
            A, B = ea['Data']['animation']['Data'], eb['Data']['animation']['Data']
            ba, bb = A['animBuffer']['Data'], B['animBuffer']['Data']
            rb = base64.b64decode(bb['tempBuffer']['Bytes'])
            AB.decode(bb, rb)
            ok &= (AB.raw_bytes(ba) == rb and A['name'] == B['name'] and ba['duration'] == bb['duration'] and
                   ba['numFrames'] == bb['numFrames'] and ba['numJoints'] == bb['numJoints'] and
                   len(ea['Data']['events']['Data']['events']) == len(eb['Data']['events']['Data']['events']))
        print(f'cf_wallrun_{v}_{s}.anims: {len(b["animations"])} clips, rig {b["rig"]["DepotPath"]["$value"]}, identical after pack/unpack: {ok}')
        bad += not ok
sys.exit(1 if bad else 0)
