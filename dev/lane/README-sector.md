# CyberfallTestLane: a native static collision wall next to the rig spawn

an ArchiveXL additive streaming sector with two `worldCollisionNode` boxes (`World Static` preset, `concrete.physmat`): a 40 × 0.5 × 6 m wall and a 44 × 10.5 × 0.5 m floor pad in front of it. built and verified **offline only**. the archive packs, extracts byte-identically and deserialises in WolvenKit 10.0.0-beta.1. it has not been loaded in game, and nothing here proves ArchiveXL streams it in on the rig or that `Static` rays see it. the probe below is the gate.

## install (test install only)

copy both files into the isolated game tree, then **restart the game** (streaming blocks are read at startup):

```
<game>/archive/pc/mod/CyberfallTestLane.archive
<game>/archive/pc/mod/CyberfallTestLane.archive.xl
```

`.archive.xl` contents:

```yaml
streaming:
  blocks:
    - 'cyberfall_test_lane\all.streamingblock'
```

this needs an ArchiveXL that handles 2.5 (version-68) sectors: the official 2.5 release, or the Open77 fork `v1.27.5-open77.N` ≥ open77.2, whose notes report a streaming block "with 127 added meshes, lights and collision" as verified in game. check which ArchiveXL build the rig actually has before interpreting a miss. to uninstall, delete both files and restart.

## geometry

frame from `dev/harness/wall.sh`: origin o = (-1115.3, 435.1), t = (0.56, 0.83) normalised = (0.5593, 0.8290), n = (-0.8290, 0.5593), pointing away from the container wall. s = metres along t from o, h = metres along n. the container's face is at h ≈ -0.64 (wall.sh puts V's centre at `o + n*(d-0.64)`). the rig spawn (-1122.24, 425.29) sits at s = -12.0, h = +0.27.

| box | centre (world) | half extents (t, n, z) | span |
|---|---|---|---|
| `lane_wall` | (-1129.884, 418.401, 7.00) | (20, 0.25, 3) | s -42 … -2, h 2.5 … **3.0 (run face)**, z 4.0 … 10.0 |
| `lane_floor` | (-1134.029, 421.197, 4.25) | (22, 5.25, 0.25) | s -44 … 0, h 2.5 … 13.0, top z 4.50 |

both boxes are yawed 55.993° about +Z (quaternion k = 0.469414, r = 0.882978): local +X runs along t, local +Y along n. the wall is sunk 0.5 m below floor level so the bottom doesn't leave a gap.

**placement choice:** of the two options in the brief, this is "in front of the container so it occludes it", not "6 m further out". the run face is at h = +3.0, 3.64 m off the container face, facing +n toward the spawn side. the wall's back face (h = 2.5) is 3.14 m clear of the container. the lane extends 30 m before the spawn along -t (s = -42) and stops at s = -2, 2 m short of the old wall origin, so the old container wall stays usable past s = 0. a ray from the player side along -n hits the new wall first anywhere in s ∈ [-42, -2].

**caveats, because I couldn't query the world offline:**

- the spawn is at h = +0.27, which is **behind** the new run face (h = 3.0). V will spawn inside the wall/floor slab region: behind the wall, under the floor pad. after install, teleport V out to the lane's run side first, e.g. `(-1125.33, 427.39, 4.6)` (s = -12, h = 4), yaw −34° (facing +t). the floor pad's top is z 4.50, so V stands on it.
- other world geometry between h 2.5 and 13 along s -44 … 0 (props, the container's neighbours, a kerb) is unknown. if the probe fails at a few s values with d < 3, something is in front of the wall there.
- `FLOOR_Z = 4.5` is assumed from the spawn z (4.51) and the old wall origin (z 4.5). if the real ground is higher than 4.5 anywhere, the pad is buried there (harmless). if it's lower, the pad floats as a 0.5 m step.

all of these are parameters at the top of `src/gen_lane.py` (`FACE_H`, `S0/S1`, `FLOOR_Z`, `PAD_W`). regenerate with the rebuild steps below.

## in-game acceptance probe

`probe.lua` (CET console or `dev/harness/lua.sh "$(cat probe.lua)"`) is read-only. for s = -41, -39, …, -3 (every 2 m) and heights 0.4 / 0.9 / 1.4 m above z 4.5, it casts from 3 m in front of the run face (h = 6) along -n to h = 2:

```lua
sq:SyncRaycastByCollisionGroup(origin, end, CName.new('Static'), false, false)  -- as specified
sq:SyncRaycastByCollisionGroup(origin, end, CName.new('Static'), true,  false)  -- as Wallrun.reds:337 / Sensor.reds:91
```

**pass:** all 120 rays (20 positions × 3 heights × 2 flag sets) hit at 3.00 ± 0.05 m with `dot(hit.normal, n) > 0.98`. it prints `lane probe P/120 pass, worst |d-3|=…` plus one line per failure. how to read it:

- all miss: the sector didn't stream in (ArchiveXL version, `.xl` not read, path mismatch) or the `World Static` preset doesn't answer `Static` queries. check ArchiveXL's log for the block first. a looser collision group doesn't count as a pass (REPORT.md "Rig acceptance gate").
- hits at d < 3 in places: something stands in front of the wall there. move the lane (`FACE_H`) or shorten it.
- `true,false` passes but `false,false` doesn't, or the reverse: report it. the rig uses `true,false`.

after the probe passes, run the existing acceptance (pose-off captures ≥ 1.5 s, etc.) with a new frame: same t and n, but the run face is the line `o + 3.0·n`. `place.sh` / `wall.sh` / `run-f1.sh` hardcode the container's frame (o and the 0.64 offset), so they need a `+3.64 m along n` shift. not done here (no repo edits).

## what was copied from where

- **node payload**: World Builder `collider:export()` (`modules/classes/spawn/collision/collider.lua`, local copy `/tmp/cf-work/collider.lua` L262–383), field for field. copied: `compiledData` CollisionBuffer (Flags 4063232, Actors → Position as FixedPoint ×131072, Shapes with ShapeType/Rotation/Size(half extents)/Preset/ProxyType `CharacterObstacle`/Materials, Scale 1), `extents` = max half extent, `lod 1`, the nine `num*` counts, `resourceVersion 2`, `staticCollisionShapeCategories` 5×6 array. preset index 33 → `"World Static"` (default in `colliderBase:new()`, list in `colliderBase.lua` L12).
- **sector / nodeData / block / xl**: World Builder's WolvenKit import script `script/import_object_spawner.wscript` v1.0.6 at CP77_entSpawner commit `b5a9d3ef29d01b769bd5b80f5b9b58ca9248bb8e` (copy in `src/`). copied: sector `version 68`, `cookingPlatform PLATFORM_PC`, `variantIndices [0]`. `worldCompiledNodeInstanceSetupInfo` per node with `instanceIndex 4294967295`, `nodeFlags "FLAG_AllowForceStreamIn, FLAG_Building"`, `streamingPriority 50`, ref points = node position, `globalNodeId` = FNV-1a64 of the nodeRef with `#` stripped, plus a `nodeRefs` entry. descriptor `numNodeRanges 1`, `streamingBox`, depot path `<name>\sectors\<name>.streamingsector`. xl `streaming: blocks: [<name>\all.streamingblock]`.
- **group defaults**: World Builder `exportUI.exportGroup()` (`modules/ui/exportUI.lua` L2258–2280): category index 1 → `Exterior` (`worldStreamingSectorCategory` enum, WolvenKit `cp77enums.cs`), level 1. primary range 1000 = World Builder's "District" preset (`spawnable.lua` L79–85), secondary 0.85× (`spawnable:export`). streaming box: ±250 m XY / ±150 m Z around the content centre, larger than World Builder's auto (range cap 250 × 1.2 margin, `streamingBox.lua`) in Z only.
- **binary layout check**: WolvenKit `CollisionWriter.cs` / `worldNodeDataWriter.cs` (`WriteV68`) / `worldCollisionNode.cs`. the Open77 notes say 2.5 retail ships no uncooked `worldCollisionNode` (only `worldCookedCollisionNode`) and that the uncooked node shrank 0x120→0xC0. Open77 reports added collision in a streaming block as working in game, but whether that was this uncooked node type is my inference, not stated. **this is the most likely failure point.**
- **YAML**: ArchiveXL `src/App/Extensions/WorldStreaming/Config.cpp` (v1.28.13 per REPORT.md section C).

## toolchain note: WolvenKit 9.1 can't do this

the brief's `wk.sh` (WolvenKit CLI 9.1.0) has no 2.5 node-setup layout. its `WolvenKit.RED4.dll` contains no `InstanceIndex`/`TodvisMask` symbols, so it can't serialise a version-68 `nodeData` the way `import_object_spawner.wscript` writes it (the script itself says "Requires WolvenKit 10"). I installed **WolvenKit CLI 10.0.0-beta.1** from NuGet (nupkg sha256 `46deb09a09eca83d6359ecb545a127a726452af89354f646d75999b3923beb6e`) next to 9.1 at `/tmp/cf-work/tools/wkcli10`, with the same kraken shim. wrapper: `/tmp/cf-work/tools/wk10.sh`. it's a beta.

## rebuild

```sh
python3 -I src/gen_lane.py /tmp/cf-work/lane/json
W=/tmp/cf-work/tools/wk10.sh
$W convert deserialize json/cyberfall_test_lane/all.streamingblock.json -o cr2w/cyberfall_test_lane
$W convert deserialize json/cyberfall_test_lane/sectors/cyberfall_test_lane.streamingsector.json -o cr2w/cyberfall_test_lane/sectors
# stage/CyberfallTestLane/cyberfall_test_lane/{all.streamingblock,sectors/...}
$W pack stage/CyberfallTestLane -o archive/pc/mod
```

verification done: `extract` → both files `cmp`-identical to the deserialised CR2W. `convert serialize` re-reads both (`src/roundtrip.*.json`). decoded actor positions, half extents, yaw 55.993°, preset hash 11199900243055890879 = fnv1a64("World Static"), material hash 6158994176895877186 = fnv1a64("concrete.physmat"), `version 68`, `instanceIndex 4294967295`. one difference: WolvenKit's writer recomputes `numScales` to 0 (World Builder's JSON says 1). that's correct for unit scale, because the writer emits scale index -1.

no witness mesh (optional, skipped): the lane is invisible. for footage, add a World Builder mesh or enable collision visualisation.
