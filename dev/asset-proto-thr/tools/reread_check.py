"""compare built json against json re-serialized from the packed+unpacked cr2w. exit 1 on any mismatch.
usage: reread_check.py <built_dir> <reread_dir> [set_stem ...]   (default: the four cf_wallrun_* sets)"""
import sys, os, json, base64
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import animbuf as AB
built, reread = sys.argv[1], sys.argv[2]
stems = sys.argv[3:] or [f'cf_wallrun_{v}_{s}' for v in ('hold', 'legs') for s in ('ma', 'wa')]
bad = 0
def nev(e):
    ev = e['Data'].get('events')
    return len(ev['Data']['events']) if ev else -1
for stem in stems:
        a = json.load(open(f'{built}/{stem}.anims.json'))['Data']['RootChunk']
        b = json.load(open(f'{reread}/{stem}.anims.json'))['Data']['RootChunk']
        ok = len(a['animations']) == len(b['animations']) and a['rig'] == b['rig']
        for ea, eb in zip(a['animations'], b['animations']):
            A, B = ea['Data']['animation']['Data'], eb['Data']['animation']['Data']
            ba, bb = A['animBuffer']['Data'], B['animBuffer']['Data']
            rb = base64.b64decode(bb['tempBuffer']['Bytes'])
            AB.decode(bb, rb)
            ok &= (AB.raw_bytes(ba) == rb and A['name'] == B['name'] and ba['duration'] == bb['duration'] and
                   ba['numFrames'] == bb['numFrames'] and ba['numJoints'] == bb['numJoints'] and
                   nev(ea) == nev(eb))
        print(f'{stem}.anims: {len(b["animations"])} clips, rig {b["rig"]["DepotPath"]["$value"]}, identical after pack/unpack: {ok}')
        bad += not ok
sys.exit(1 if bad else 0)
