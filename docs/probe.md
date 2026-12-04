# state probe (step 10)

Question: does the engine honour a locomotion state defined by TweakXL? Fable's design wants Cyberfall's
own states only if so; if not, the wrappers stay.

1. Copy `dev/cyberfall-probe.yaml` into `r6/tweaks/Cyberfall/`. Start the game; load a save.
2. Automatic: `Cyberfall.probeAuto: true` in the yaml arms it on the first five flights over 0.4 s (`probe_arm` lines). Manual alternative, in the CET console: `Game.GetQuestsSystem():SetFactStr("cyberfall_probe", 1)`, then jump or fall.
3. Repeat 5 times. Quit from the menu. Send `gamelog.log` and `r6/logs/redscript_rCURRENT.log`
   (`tools/extract-log` pulls the `probe_*` lines).
4. Delete `cyberfall-probe.yaml` afterwards.

Pass: no TweakXL errors in its log; `probe_enter` on the first fall after arming, 5 of 5; the player
regains control and lands normally; no `probe_*` lines while unarmed.
Fail: CET shows the appended state but no `probe_enter`. Then drop the own-state idea and keep the wrappers.

Precedent: FreeRunner (Nexus 24402, closed source, AI Assisted) adds 11 states to `Locomotion` this way, with `LocomotionSimple`, `Locomotion_Air`, a `player_locomotion_data_Frr*` stat group named after the state, and `!prepend` into `fall`. The probe copies those choices.

Unverified: the transition condition strings (`""`, `=`, a named function) are inferred from the
dump. If TweakXL rejects the appended `""`, name a condition instead.
