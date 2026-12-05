#!/usr/bin/env python3 -I
"""Generate the CyberfallTestLane WolvenKit JSON (sector, block, .archive.xl) without World Builder.

Schema is copied from World Builder (CP77_entSpawner @ b5a9d3ef29d01b769bd5b80f5b9b58ca9248bb8e):
  - node payload:  modules/classes/spawn/collision/collider.lua  collider:export()   (worldCollisionNode, compiledData)
  - node envelope: modules/classes/spawn/spawnable.lua            spawnable:export()  (position/rotation/ranges)
  - sector/block/nodeData/xl: script/import_object_spawner.wscript (v1.0.6)  getNewSector/insertNode/addSectorToBlock
  - group defaults: modules/ui/exportUI.lua exportGroup() (category index 1 -> "Exterior", level 1, variantIndices [0])
  - preset 33 "World Static", material "concrete.physmat": modules/classes/spawn/collision/colliderBase.lua
Usage: python3 -I gen_lane.py OUTDIR
"""
import json, math, os, sys

OUT = sys.argv[1]
NAME = "cyberfall_test_lane"          # World Builder data.name: folder + file stem
ROOT = NAME                            # depot root folder

# ---- geometry (world frame measured by the rig, dev/harness/wall.sh) ----
O = (-1115.3, 435.1)                   # container-wall frame origin
_t = (0.56, 0.83); _l = math.hypot(*_t)
T = (_t[0] / _l, _t[1] / _l)           # run direction
N = (-T[1], T[0])                      # away from the container wall (= (-0.829, 0.559))
FLOOR_Z = 4.5                          # rig spawn z 4.51, place.sh teleports to 4.6
S0, S1 = -42.0, -2.0                   # lane span along t (spawn is at s = -12.0)
FACE_H = 3.0                           # run face of the new wall, metres along +n from the frame origin line
THICK, HEIGHT, SINK = 0.5, 6.0, 0.5    # wall is 40 x 0.5 x 6, bottom sunk 0.5 m below FLOOR_Z
PAD_W = 10.0                           # floor pad depth along +n in front of the wall
PRIMARY = 1000.0                       # streaming range ("District" preset in spawnable.lua)

def at(s, h, z):
    return (O[0] + T[0] * s + N[0] * h, O[1] + T[1] * s + N[1] * h, z)

YAW = math.atan2(T[1], T[0])           # local +X -> t, local +Y -> n
QUAT = {"i": 0.0, "j": 0.0, "k": math.sin(YAW / 2), "r": math.cos(YAW / 2)}

boxes = [
    # name, centre (s, h, z), half extents (along t, along n, up)
    ("lane_wall", ((S0 + S1) / 2, FACE_H - THICK / 2, FLOOR_Z - SINK + HEIGHT / 2),
     ((S1 - S0) / 2, THICK / 2, HEIGHT / 2)),
    ("lane_floor", ((S0 + S1) / 2, FACE_H - THICK + PAD_W / 2 + THICK / 2, FLOOR_Z - 0.25),
     ((S1 - S0) / 2 + 2.0, (PAD_W + THICK) / 2, 0.25)),
]

def fnv1a64(s):
    h = 0xcbf29ce484222325
    for ch in s.replace("#", ""):
        b = ord(ch) if ord(ch) <= 0x7f else 0x3f
        h = ((h ^ b) * 0x100000001b3) & 0xFFFFFFFFFFFFFFFF
    return h

def cname(v): return {"$type": "CName", "$storage": "string", "$value": v}
def v3(x, y, z): return {"$type": "Vector3", "X": x, "Y": y, "Z": z}

def collision_node(idx, name, pos, half):
    ext = max(half)
    return {
        "$type": "worldCollisionNode",
        "debugName": cname(f"[Collision Shape] {name}"),
        "isVisibleInGame": 1,
        "isHostOnly": 0,
        "sourcePrefabHash": "0",
        "compiledData": {
            "BufferId": str(idx + 1),
            "Flags": 4063232,
            "Type": "WolvenKit.RED4.Archive.Buffer.CollisionBuffer, WolvenKit.RED4",
            "Data": {"Actors": [{
                "Position": {"$type": "WorldPosition",
                             "x": {"$type": "FixedPoint", "Bits": math.floor(pos[0] * 131072)},
                             "y": {"$type": "FixedPoint", "Bits": math.floor(pos[1] * 131072)},
                             "z": {"$type": "FixedPoint", "Bits": math.floor(pos[2] * 131072)}},
                "Shapes": [{
                    "ShapeType": "Box",
                    "Rotation": {"$type": "Quaternion", **QUAT},
                    "Size": v3(*half),
                    "Preset": cname("World Static"),
                    "ProxyType": "CharacterObstacle",
                    "Materials": [cname("concrete.physmat")],
                }],
                "Scale": v3(1, 1, 1),
            }]},
        },
        "extents": {"$type": "Vector4", "W": 0, "X": ext, "Y": ext, "Z": ext},
        "lod": 1,
        "numActors": 1, "numMaterialIndices": 1, "numMaterials": 1, "numPresets": 1, "numScales": 1,
        "numShapeIndices": 1, "numShapeInfos": 1, "numShapePositions": 0, "numShapeRotations": 1,
        "resourceVersion": 2,
        "staticCollisionShapeCategories": {
            "$type": "worldStaticCollisionShapeCategories_CollisionNode",
            "arr": {"Elements": [{"Elements": [0, 0, 0, 0, 0, 0]}, {"Elements": [0, 1, 0, 0, 0, 0]},
                                 {"Elements": [0, 0, 0, 0, 0, 0]}, {"Elements": [0, 0, 0, 0, 0, 0]},
                                 {"Elements": [0, 1, 0, 0, 0, 0]}]},
        },
    }

def setup_info(idx, pos, gid):
    p = {"$type": "Vector3", "X": pos[0], "Y": pos[1], "Z": pos[2]}
    return {
        "$type": "worldCompiledNodeInstanceSetupInfo",
        "dataGroup": "Base",
        "externalInplaceResourceHash": {"DepotPath": {"$type": "ResourcePath", "$storage": "uint64", "$value": "0"},
                                        "Flags": "Default"},
        "globalNodeId": {"$type": "worldGlobalNodeID", "hash": str(gid)},
        "instanceIndex": 4294967295,
        "nodeFlags": "FLAG_AllowForceStreamIn, FLAG_Building",
        "nodeIdx": str(idx),
        "patchedNode": {"$type": "NodeRef", "$storage": "uint64", "$value": "0"},
        "preboostStreamingRefPoint": dict(p),
        "proxyMeshId": {"$type": "worldGlobalNodeID", "hash": "0"},
        "scale": v3(1, 1, 1),
        "secondaryRefPointDistance": PRIMARY * 0.85,
        "secondaryRefPointPosition": dict(p),
        "streamingDistance": PRIMARY,
        "streamingPriority": "50",
        "streamingRefPoint": dict(p),
        "todvisMask": "0",
        "transform": {"$type": "Transform",
                      "orientation": {"$type": "Quaternion", **QUAT},
                      "position": {"$type": "Vector4", "W": 0, "X": pos[0], "Y": pos[1], "Z": pos[2]}},
    }

HEADER = {"WolvenKitVersion": "10.0.0", "WKitJsonVersion": "0.0.9", "GameVersion": 2500, "DataType": "CR2W"}

def cr2w(root): return {"Header": HEADER, "Data": {"Version": 195, "BuildVersion": 0, "RootChunk": root, "EmbeddedFiles": []}}

nodes, infos, refs, report = [], [], [], []
pts = []
for i, (name, (s, h, z), half) in enumerate(boxes):
    pos = at(s, h, z)
    ref = f"$/{NAME}/#{name}"
    nodes.append({"HandleId": str(i), "Data": collision_node(i, name, pos, half)})
    infos.append(setup_info(i, pos, fnv1a64(ref)))
    refs.append({"$type": "NodeRef", "$storage": "string", "$value": ref})
    report.append({"name": name, "centre": pos, "half": half, "s": s, "h": h})
    pts.append(pos)

sector_path = f"{ROOT}\\sectors\\{NAME}.streamingsector"
block_path = f"{ROOT}\\all.streamingblock"

sector = {
    "$type": "worldStreamingSector",
    "category": "Exterior",
    "level": 1,
    "cookingPlatform": "PLATFORM_PC",
    "version": 68,
    "variantIndices": [0],
    "nodeRefs": refs,
    "nodes": nodes,
    "nodeData": {"BufferId": str(len(nodes) + 1), "Flags": 0,
                 "Type": "WolvenKit.RED4.Archive.Buffer.worldNodeDataBuffer, WolvenKit.RED4",
                 "Data": infos},
}

cx = sum(p[0] for p in pts) / len(pts); cy = sum(p[1] for p in pts) / len(pts)
EXT = (250.0, 250.0, 150.0)            # streamingBox: centre +- EXT (spawn and the whole lane inside)
block = {
    "$type": "worldStreamingBlock",
    "descriptors": [{
        "$type": "worldStreamingSectorDescriptor",
        "category": "Exterior",
        "level": 1,
        "numNodeRanges": 1,
        "data": {"DepotPath": {"$type": "ResourcePath", "$storage": "string", "$value": sector_path}, "Flags": "Default"},
        "streamingBox": {"$type": "Box",
                         "Min": {"$type": "Vector4", "X": cx - EXT[0], "Y": cy - EXT[1], "Z": FLOOR_Z - EXT[2], "W": 1},
                         "Max": {"$type": "Vector4", "X": cx + EXT[0], "Y": cy + EXT[1], "Z": FLOOR_Z + EXT[2], "W": 1}},
        "questPrefabNodeRef": {"$type": "NodeRef", "$storage": "uint64", "$value": "0"},
        "variants": [],
    }],
}

os.makedirs(os.path.join(OUT, ROOT, "sectors"), exist_ok=True)
with open(os.path.join(OUT, ROOT, "sectors", NAME + ".streamingsector.json"), "w") as f: json.dump(cr2w(sector), f, indent=1)
with open(os.path.join(OUT, ROOT, "all.streamingblock.json"), "w") as f: json.dump(cr2w(block), f, indent=1)
with open(os.path.join(OUT, "geometry.json"), "w") as f:
    json.dump({"t": T, "n": N, "origin": O, "floor_z": FLOOR_Z, "face_h": FACE_H, "span_s": [S0, S1],
               "yaw_deg": math.degrees(YAW), "quat": QUAT, "boxes": report,
               "streamingBox": block["descriptors"][0]["streamingBox"], "sector": sector_path, "block": block_path}, f, indent=1)
print(json.dumps(report, indent=1))
