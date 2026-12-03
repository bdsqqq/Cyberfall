# rewrite log

Plan: Fable's first-principles design (redscript + TweakXL, no DLL). Steps in order.

| step | commit | verified | not verified |
|---|---|---|---|
| 1 impulse flush | 4bdf491 | tests, compile | in game |
| 2 limiter out, defaults 100 | 4bdf491 | tests, compile | in game |
| 3 inert legacy cut | 6564681 | compile, canary | decision wraps kept (unverified) |
| 4 script event log | this commit | compile, canary, extractor | where FTLog lands under Proton; v_seen lines |

open: where `FTLog` output lands (`r6/logs/redscript_r*.log`, CET `scripting.log`, or nowhere). Play once, then `tools/extract-log` over those files; the `session` line shows the channel.
