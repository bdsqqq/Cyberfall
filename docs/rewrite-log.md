# rewrite log

Plan: Fable's first-principles design (redscript + TweakXL, no DLL). Steps in order.

| step | commit | verified | not verified |
|---|---|---|---|
| 1 impulse flush | 4bdf491 | tests, compile | in game |
| 2 limiter out, defaults 100 | 4bdf491 | tests, compile | in game |
| 3 inert legacy cut | 6564681 | compile, canary | decision wraps kept (unverified) |
| 4 script event log | d68cbca | compile, canary, extractor | where FTLog lands under Proton; v_seen lines |
| 5 slide port, shadow | this commit | compile (0 errors, 0 warnings), canary; slide goldens from the Rust | self-test + `shadow_diff_slide` never run; slide kept as a port, not a tweak group (the stat-group route is unverified) |
| 6 controller port, shadow | 08d7c6b | compile (0 errors, 0 warnings), canary; goldens generated from the Rust | the redscript self-test and `shadow_diff` have never run; both need the game |

open: where `FTLog` output lands (`r6/logs/redscript_r*.log`, CET `scripting.log`, or nowhere). Play once, then `tools/extract-log` over those files; the `session` line shows the channel.
