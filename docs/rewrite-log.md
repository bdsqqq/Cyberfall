# rewrite log

Plan: Fable's first-principles design (redscript + TweakXL, no DLL). Steps in order.

| step | commit | verified | not verified |
|---|---|---|---|
| 1 impulse flush | 4bdf491 | tests, compile | in game |
| 2 limiter out, defaults 100 | 4bdf491 | tests, compile | in game |
| 3 inert legacy cut | 6564681 | compile, canary | decision wraps kept (unverified) |
| 4 script event log | d68cbca | compile, canary, extractor; ran in game: lines land in gamelog.log | `land` over-fires |
| 5 slide port, shadow | 445f6d0 | compile, canary; slide goldens from the Rust; in game: 0 diffs over 960 frames | slide kept as a port, not a tweak group (the stat-group route is unverified) |
| 7 script authoritative (scripts) | this commit | compile (0 errors, 0 warnings), canary; no plugin native is referenced by any shipped script | not run in game as the only controller; Rust crates not yet deleted (waiting on how the golden generator survives) |
| 6 controller port, shadow | 08d7c6b | compile, canary; goldens from the Rust; in game: self-test 0 fail, 0 diffs over 6900 frames | scaled settings, sensor |

## game run 3 Dec (445f6d0 scripts, impulse-fixed DLL)

- `FTLog` lands in CET's `bin/x64/plugins/cyber_engine_tweaks/gamelog.log` (not `r6/logs`, not `scripting.log`). `tools/extract-log gamelog.log`.
- self-test: 3797 pass, 0 fail. shadow wall: 6900 frames, 0 diffs. shadow slide: 960 frames, 0 diffs.
- kicks land once: 47 of 47 within 1 m/s of commanded, 0 near the doubled value.
- wall-flight peak speed median 9.4 m/s (was 14.4); flights over 15 m/s: 2 of 102 (was 17 of 53).
- the remaining fast flights have no wall in them: a ground dash (`state=dodge`, 16 to 19 m/s) then a jump.

open:
- the `land` line fires on every ground-state enter (382 lines, 102 flights); it needs `IsTouchingGround` plus a real landing check.
- 12 of 83 `run_start` lines show `v_seen` far from `v_cmd` (runs that end within two frames); not investigated.
- the shadow ran at 100/100/100 only: the percentage scaling in `CyberfallK.Scaled` is untested in game.
- the shadow shares the plugin's wall reading, so the sensor is not compared.
